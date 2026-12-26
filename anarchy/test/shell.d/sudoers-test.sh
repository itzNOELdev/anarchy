#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

sudoers_dir="$ROOT/etc/sudoers.d"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

# --- Each shipped drop-in holds exactly its expected rule ---

# Matched whole, so a second line, or a command whose arguments were dropped
# (which sudoers reads as "any arguments"), widens a grant and fails here. A new
# drop-in needs a row: the grant it carries is reviewed here or nowhere.
declare -A expected=(
  [anarchy-bluetooth]='%wheel ALL=(root) NOPASSWD: /usr/bin/systemctl start bluetooth.service, /usr/bin/systemctl stop bluetooth.service'
  [anarchy-chromium-claude]='%wheel ALL=(root) NOPASSWD: /usr/share/anarchy/bin/anarchy-install-chromium-claude ""'
  [anarchy-dns]='%wheel ALL=(root) NOPASSWD: /usr/share/anarchy/bin/anarchy-dns Cloudflare, /usr/share/anarchy/bin/anarchy-dns Google, /usr/share/anarchy/bin/anarchy-dns AliDNS, /usr/share/anarchy/bin/anarchy-dns DHCP'
  [anarchy-network-speedtest]='%wheel ALL=(root) NOPASSWD: /usr/bin/iw ^dev [A-Za-z0-9_][A-Za-z0-9_.-]* scan abort$'
  [anarchy-passwd-tries]='Defaults passwd_tries=10'
  [anarchy-restart-trackpad]='%wheel ALL=(root) NOPASSWD: /usr/share/anarchy/bin/anarchy-restart-trackpad-driver ""'
  [anarchy-sudo-no-lecture]='Defaults lecture=never'
  [anarchy-sudo-timeout]='Defaults timestamp_timeout=10'
  [anarchy-theme-browser]='%wheel ALL=(root) NOPASSWD: /usr/share/anarchy/bin/anarchy-theme-set-browser-policy [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]'
  [anarchy-theme-edge]='%wheel ALL=(root) NOPASSWD: /usr/share/anarchy/bin/anarchy-theme-set-edge-policy [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f] [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]'
  [anarchy-theme-set-splash-scale]='%wheel ALL=(root) NOPASSWD: /usr/share/anarchy/bin/anarchy-theme-set-splash-scale ""'
  [anarchy-theme-splash]='%wheel ALL=(root) NOPASSWD: /usr/share/anarchy/bin/anarchy-theme-set-splash-colors [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f] [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f] [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f] [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]'
  [anarchy-update-image]='%wheel ALL=(root) NOPASSWD: /usr/bin/bootc upgrade, /usr/bin/bootc status --format json'
  [anarchy-update-time]='%wheel ALL=(root) NOPASSWD: /usr/bin/chronyc burst 4/4, /usr/bin/chronyc makestep'
  [anarchy-tzupdate]='%wheel ALL=(root) NOPASSWD: /usr/bin/timedatectl ^set-timezone [A-Za-z0-9_+][A-Za-z0-9_+.-]*(/[A-Za-z0-9_+][A-Za-z0-9_+.-]*)*$'
)

rules_in() {
  grep -vE '^[[:space:]]*(#|$)' "$1"
}

have_visudo=0
command -v visudo >/dev/null && have_visudo=1

for dropin in "$sudoers_dir"/*; do
  name=${dropin##*/}
  [[ -v expected[$name] ]] || fail "etc/sudoers.d/$name has an expected rule in this test"
  rules=$(rules_in "$dropin")
  [[ $rules == "${expected[$name]}" ]] ||
    fail "etc/sudoers.d/$name carries exactly its expected rule and nothing else" "got: $rules"
  if (( have_visudo )); then
    visudo -cf "$dropin" >/dev/null || fail "etc/sudoers.d/$name parses"
  fi
done
for name in "${!expected[@]}"; do
  [[ -f $sudoers_dir/$name ]] || fail "etc/sudoers.d/$name still ships"
done
pass "each sudoers drop-in carries exactly its expected rule"
if (( have_visudo )); then
  pass "each sudoers drop-in parses"
else
  skip "visudo is not installed; skipping the sudoers parse check"
fi

# --- Arguments the timezone rule admits and refuses ---

# The other rules are literal lists and a glob, pinned whole above. The
# timezone rule is a regex, so what it admits is checked here.

# Mirrors how sudoers matches one NOPASSWD command list against an invocation:
# the command path must be equal; an entry without arguments admits any; an
# argument spec wrapped in ^...$ is an extended regex and anything else an
# fnmatch glob, either one matched against the arguments joined by spaces; and
# "" admits only no arguments at all.
sudoers_permits() {
  local dropin=$1 command=$2 args="${*:3}" spec entry pattern
  local -a entries
  spec=$(grep -vE '^[[:space:]]*(#|$)' "$dropin" | sed -n 's/^%wheel ALL=(root) NOPASSWD: //p')
  [[ -n $spec ]] || return 1
  readarray -t entries <<<"${spec//, /$'\n'}"
  for entry in "${entries[@]}"; do
    if [[ $entry == "$command" ]]; then
      return 0
    elif [[ $entry == "$command "* ]]; then
      pattern=${entry#"$command "}
      if [[ $pattern == '""' ]]; then
        [[ -z $args ]] && return 0
      elif [[ $pattern == "^"*'$' ]]; then
        [[ $args =~ $pattern ]] && return 0
      else
        # shellcheck disable=SC2053 # the rule's argument is a glob
        [[ $args == $pattern ]] && return 0
      fi
    fi
  done
  return 1
}

while IFS='|' read -r name verdict command args; do
  if sudoers_permits "$sudoers_dir/$name" "$command" "$args"; then
    [[ $verdict == "permit" ]] || fail "etc/sudoers.d/$name refuses '$command $args'"
  else
    [[ $verdict == "refuse" ]] || fail "etc/sudoers.d/$name permits '$command $args'"
  fi
done <<'ROWS'
anarchy-tzupdate|permit|/usr/bin/timedatectl|set-timezone UTC
anarchy-tzupdate|permit|/usr/bin/timedatectl|set-timezone America/Argentina/Buenos_Aires
anarchy-tzupdate|permit|/usr/bin/timedatectl|set-timezone Etc/GMT+5
anarchy-tzupdate|refuse|/usr/bin/timedatectl|set-timezone
anarchy-tzupdate|refuse|/usr/bin/timedatectl|set-timezone UTC -H host
anarchy-tzupdate|refuse|/usr/bin/timedatectl|set-timezone -M machine UTC
anarchy-tzupdate|refuse|/usr/bin/timedatectl|-H host set-timezone UTC
anarchy-tzupdate|refuse|/usr/bin/timedatectl|set-timezone ../../etc/shadow
anarchy-tzupdate|refuse|/usr/bin/timedatectl|set-timezone /etc/localtime
anarchy-tzupdate|refuse|/usr/bin/timedatectl|set-timezone America//New_York
anarchy-tzupdate|refuse|/usr/bin/timedatectl|set-ntp false
anarchy-tzupdate|refuse|/usr/bin/tzupdate|
anarchy-chromium-claude|permit|/usr/share/anarchy/bin/anarchy-install-chromium-claude|
anarchy-chromium-claude|refuse|/usr/share/anarchy/bin/anarchy-install-chromium-claude|--anything
anarchy-chromium-claude|refuse|/usr/share/anarchy/bin/anarchy-install-chromium-claude|/etc/shadow
anarchy-theme-set-splash-scale|permit|/usr/share/anarchy/bin/anarchy-theme-set-splash-scale|
anarchy-theme-set-splash-scale|refuse|/usr/share/anarchy/bin/anarchy-theme-set-splash-scale|--anything
anarchy-theme-set-splash-scale|refuse|/usr/share/anarchy/bin/anarchy-theme-set-splash-scale|/etc/shadow
anarchy-bluetooth|permit|/usr/bin/systemctl|start bluetooth.service
anarchy-bluetooth|permit|/usr/bin/systemctl|stop bluetooth.service
anarchy-bluetooth|refuse|/usr/bin/systemctl|restart bluetooth.service
anarchy-bluetooth|refuse|/usr/bin/systemctl|enable bluetooth.service
anarchy-bluetooth|refuse|/usr/bin/systemctl|start sshd.service
anarchy-bluetooth|refuse|/usr/bin/systemctl|stop bluetooth.service sshd.service
anarchy-network-speedtest|permit|/usr/bin/iw|dev wlan0 scan abort
anarchy-network-speedtest|permit|/usr/bin/iw|dev wlP4p1s0 scan abort
anarchy-network-speedtest|permit|/usr/bin/iw|dev wlp0s20f3 scan abort
anarchy-network-speedtest|permit|/usr/bin/iw|dev wifi_0.1-a scan abort
anarchy-network-speedtest|refuse|/usr/bin/iw|dev wlan0 scan
anarchy-network-speedtest|refuse|/usr/bin/iw|dev wlan0 scan trigger
anarchy-network-speedtest|refuse|/usr/bin/iw|dev wlan0 scan abort extra
anarchy-network-speedtest|refuse|/usr/bin/iw|dev -wlan0 scan abort
anarchy-network-speedtest|refuse|/usr/bin/iw|dev .wlan0 scan abort
anarchy-network-speedtest|refuse|/usr/bin/iw|dev ../wlan0 scan abort
anarchy-network-speedtest|refuse|/usr/bin/iw|dev wlan0 set power_save off
anarchy-network-speedtest|refuse|/usr/bin/iw|reg set US
anarchy-network-speedtest|refuse|/usr/bin/iw|
ROWS
pass "the timezone rule admits zone names and refuses everything else"
pass "the Claude extension rule admits the helper with no arguments and nothing else"
pass "the splash scale rule admits the helper with no arguments and nothing else"
pass "the speed test rule admits only scan abort on valid interface names"

# --- Root halves resolve helpers from a trusted PATH ---

# Under sudo, a dev link (etc/sudoers.d/anarchy-dev-path) prepends a
# user-writable checkout bin/ to secure_path, so each helper must pin PATH to
# system directories once it holds root. Each runs as root inside a user and
# mount namespace, with /etc bound to a scratch copy so nothing it writes or
# reads is the host's, and a PATH whose front is poisoned with every tool they
# call by bare name. The probes need no host privileges, but a sandbox or
# hardened kernel can refuse the namespaces; then they skip.
if unshare --user --map-root-user --mount true 2>/dev/null; then
  poison_dir="$test_tmp/poison"
  poison_ran="$test_tmp/poison-ran"
  mkdir -p "$poison_dir"
  for helper in awk dirname grep install jq mktemp rm sed tee tr; do
    cat >"$poison_dir/$helper" <<SH
#!/bin/bash
printf '%s\n' "$helper" >>"$poison_ran"
exec "/usr/bin/$helper" "\$@"
SH
    chmod +x "$poison_dir/$helper"
  done

  scratch_etc() {
    local etc="$test_tmp/etc-$1"
    mkdir -p "$etc"
    printf 'root:x:0:0::/root:/bin/bash\n' >"$etc/passwd"
    printf 'root:x:0:\n' >"$etc/group"
    printf '%s\n' "$etc"
  }

  # as_root <etc> <command> [args...]
  as_root() {
    local etc=$1
    shift
    rm -f "$poison_ran"
    PATH="$poison_dir:$PATH" unshare --user --map-root-user --mount \
      /bin/bash -c '/usr/bin/mount --bind "$1" /etc && shift && exec /bin/bash "$@"' _ "$etc" "$@"
  }

  assert_trusted_path() {
    [[ ! -e $poison_ran ]] ||
      fail "root $1 resolves system helpers from a trusted PATH, not the invocation PATH" "ran: $(tr '\n' ' ' <"$poison_ran")"
  }

  # anarchy-dns with no argument only reads the DNS config.
  etc=$(scratch_etc dns)
  as_root "$etc" "$ROOT/bin/anarchy-dns" </dev/null >/dev/null 2>&1 ||
    fail "root anarchy-dns runs its read-only trusted-PATH probe"
  assert_trusted_path anarchy-dns

  # anarchy-theme-set-browser-policy writes its fixed policy directories: a
  # planted color.json directory or symlink is replaced, a planted managed
  # directory symlink and a browser that is not installed are left alone.
  etc=$(scratch_etc browser)
  mkdir -p "$etc/chromium/policies/managed/color.json/nested" "$etc/brave/policies/managed" \
    "$etc/opt/chrome/policies" "$test_tmp/attacker"
  printf 'original\n' >"$test_tmp/pwn"
  ln -s "$test_tmp/pwn" "$etc/brave/policies/managed/color.json"
  ln -s "$test_tmp/attacker" "$etc/opt/chrome/policies/managed"
  as_root "$etc" "$ROOT/bin/anarchy-theme-set-browser-policy" 1c2027 </dev/null >/dev/null 2>&1 ||
    fail "root anarchy-theme-set-browser-policy writes the policy directories"
  assert_trusted_path anarchy-theme-set-browser-policy
  for browser in chromium brave; do
    policy="$etc/$browser/policies/managed/color.json"
    [[ -f $policy && ! -L $policy ]] ||
      fail "root anarchy-theme-set-browser-policy replaces a planted $browser color.json with a file"
    [[ $(jq -r .BrowserThemeColor "$policy") == "#1c2027" ]] ||
      fail "root anarchy-theme-set-browser-policy writes the color into $browser's policy"
  done
  [[ $(<"$test_tmp/pwn") == "original" ]] ||
    fail "root anarchy-theme-set-browser-policy does not write through a planted color.json symlink"
  [[ -z $(ls -A "$test_tmp/attacker") ]] ||
    fail "root anarchy-theme-set-browser-policy skips a managed directory that is a symlink"
  etc=$(scratch_etc browser-absent)
  mkdir -p "$etc/chromium/policies"
  as_root "$etc" "$ROOT/bin/anarchy-theme-set-browser-policy" 1c2027 </dev/null >/dev/null 2>&1 || true
  [[ ! -e $etc/opt/chrome && ! -e $etc/brave ]] ||
    fail "root anarchy-theme-set-browser-policy does not create a policy root for a browser that is not installed"

  # Edge installs whatever its policy names, so the theme must be a real file in
  # /etc even where links were planted, and its id must be the key's: Edge
  # refuses a theme that isn't.
  etc=$(scratch_etc edge)
  mkdir -p "$etc/opt/edge/policies/managed" "$test_tmp/edge-attacker"
  ln -s "$test_tmp/edge-attacker" "$etc/opt/edge/theme"
  ln -s "$test_tmp/pwn" "$etc/opt/edge/policies/managed/theme.json"
  as_root "$etc" "$ROOT/bin/anarchy-theme-set-edge-policy" 1a1b26 a9b1d6 </dev/null >/dev/null 2>&1 ||
    fail "root anarchy-theme-set-edge-policy builds the theme"
  assert_trusted_path anarchy-theme-set-edge-policy
  [[ $(<"$test_tmp/pwn") == "original" && -z $(ls -A "$test_tmp/edge-attacker") ]] ||
    fail "root anarchy-theme-set-edge-policy does not write through planted links"
  python3 - "$etc/opt/edge" <<'PY' || fail "Edge's policy names the theme by its signing key, in the theme's colors"
import hashlib, io, json, struct, sys, zipfile
edge = sys.argv[1]
data = open(f"{edge}/theme/theme.crx", "rb").read()
magic, version, size = struct.unpack("<4sII", data[:12])
header, packed = data[12 : 12 + size], data[12 + size :]
start = header.index(b"\x30\x82")
public = header[start : start + 4 + struct.unpack(">H", header[start + 2 : start + 4])[0]]
theme_id = "".join(chr(97 + int(c, 16)) for c in hashlib.sha256(public).hexdigest()[:32])
policy = json.load(open(f"{edge}/policies/managed/theme.json"))["ExtensionInstallForcelist"]
colors = json.loads(zipfile.ZipFile(io.BytesIO(packed)).read("manifest.json"))["theme"]["colors"]
assert (magic, version) == (b"Cr24", 3)
assert policy == [f"{theme_id};file:///run/host/etc/opt/edge/theme/theme.xml"]
assert f"appid='{theme_id}'" in open(f"{edge}/theme/theme.xml").read()
assert colors["frame"] == [26, 27, 38] and colors["tab_text"] == [169, 177, 214]
PY
  etc=$(scratch_etc edge-absent)
  as_root "$etc" "$ROOT/bin/anarchy-theme-set-edge-policy" 1a1b26 a9b1d6 </dev/null >/dev/null 2>&1 || true
  [[ ! -e $etc/opt ]] || fail "root anarchy-theme-set-edge-policy does not create Edge's policy folder"

  pass "root helpers resolve system tools from a trusted PATH and honor no caller overrides"
else
  skip "no unprivileged user and mount namespace; skipping the root trusted-PATH probes"
fi

# --- Self-elevating helpers take the grant only where it reaches ---

# require_root returns immediately for root, so the stubs below would not stand
# between these helpers and the host's real DNS and browser policy.
if (( EUID == 0 )); then
  skip "running as root; skipping the elevation checks, which would rewrite this machine's DNS and browser policy"
  exit 0
fi

stub_bin="$test_tmp/bin"
mkdir -p "$stub_bin"

# pkexec stands in for the exec at the end of require_root, so the privileged
# half never runs.
cat >"$stub_bin/pkexec" <<'SH'
#!/bin/bash
printf 'pkexec %s\n' "$*" >"$ELEVATION_LOG"
SH
chmod +x "$stub_bin/pkexec"

# sudo answers listings the way it would with STUB_DROPIN installed beside
# Anarchy's blanket %wheel rule: every command is permitted, and only the long
# listing (-l -l) prints the tags that show the drop-in's passwordless grant.
# STUB_DROPIN empty stands for a system without it,
# or a user outside %wheel. Anything else is the elevation itself, logged.
{
  echo '#!/bin/bash'
  declare -f sudoers_permits
  cat <<'SH'
if [[ $1 == -n && $2 == -l ]]; then
  shift 2
  options=""
  if [[ $1 == -l ]]; then
    shift
    if [[ -n $STUB_DROPIN ]] && sudoers_permits "$STUB_DROPIN" "$@"; then
      options=$'    Options: !authenticate\n'
    fi
  fi
  # The caller's grep -q stops reading at its first match, so a write that
  # lands after it would kill this stub with SIGPIPE and fail the caller's
  # pipefail pipeline. Under load that happened even to one printf.
  trap '' PIPE
  printf '%s    %s\n' "$options" "$*" 2>/dev/null || true
  exit 0
fi
printf 'sudo %s\n' "$*" >"$ELEVATION_LOG"
SH
} >"$stub_bin/sudo"
chmod +x "$stub_bin/sudo"

# elevation_for <drop-in> <command> [args...]
elevation_for() {
  local dropin=$1
  shift
  : >"$test_tmp/elevation"
  STUB_DROPIN="${dropin:+$sudoers_dir/$dropin}" ELEVATION_LOG="$test_tmp/elevation" PATH="$stub_bin:$PATH" \
    bash "$ROOT/bin/$1" "${@:2}" </dev/null >/dev/null 2>&1 || true
  cat "$test_tmp/elevation"
}

while IFS='|' read -r dropin command arg want; do
  got=$(elevation_for "$dropin" "$command" "$arg")
  [[ $got == "$want" ]] || fail "$command $arg elevates as '$want' without a terminal" "got: $got"

  if [[ $want == sudo* ]]; then
    # A dev-linked checkout elevates the packaged path like everyone else,
    # rather than handing sudo a path no rule can name.
    got=$(ANARCHY_PATH="$test_tmp/checkout" elevation_for "$dropin" "$command" "$arg")
    [[ $got == "$want" ]] || fail "$command $arg elevates the system install wherever ANARCHY_PATH points" "got: $got"

    # Without the grant there is no terminal for sudo's prompt, so polkit asks.
    got=$(elevation_for "" "$command" "$arg")
    [[ $got == "pkexec ${want#sudo }" ]] ||
      fail "$command $arg falls back to polkit where the sudoers grant is not installed" "got: $got"
  fi
done <<'ROWS'
anarchy-dns|anarchy-dns|Cloudflare|sudo /usr/share/anarchy/bin/anarchy-dns Cloudflare
anarchy-dns|anarchy-dns|Google|sudo /usr/share/anarchy/bin/anarchy-dns Google
anarchy-dns|anarchy-dns|AliDNS|sudo /usr/share/anarchy/bin/anarchy-dns AliDNS
anarchy-dns|anarchy-dns|DHCP|sudo /usr/share/anarchy/bin/anarchy-dns DHCP
anarchy-dns|anarchy-dns|cloudflare|sudo /usr/share/anarchy/bin/anarchy-dns Cloudflare
anarchy-theme-browser|anarchy-theme-set-browser-policy|1c2027|sudo /usr/share/anarchy/bin/anarchy-theme-set-browser-policy 1c2027
ROWS
got=$(elevation_for anarchy-dns anarchy-dns Custom "1.1.1.1 ::1")
[[ $got == "pkexec /usr/share/anarchy/bin/anarchy-dns Custom 1.1.1.1 ::1" ]] ||
  fail "custom DNS servers ask for the password" "got: $got"
pass "helpers take the passwordless sudo grant where it reaches and polkit elsewhere"

# The Claude extension installer takes no arguments and exits before elevating
# once this machine already has the extension seeded, so it is only probed
# where it would still elevate.
claude_extension_elevation() {
  : >"$test_tmp/elevation"
  STUB_DROPIN="${1:+$sudoers_dir/$1}" ELEVATION_LOG="$test_tmp/elevation" PATH="$stub_bin:$PATH" \
    bash "$ROOT/bin/anarchy-install-chromium-claude" </dev/null >/dev/null 2>&1 || true
  cat "$test_tmp/elevation"
}
if [[ -f /usr/share/chromium/extensions/fcoeoabgfenejglbffodgkkbkcdhcgfn.json &&
  -f /usr/share/microsoft-edge/extensions/fcoeoabgfenejglbffodgkkbkcdhcgfn.json ]]; then
  skip "the Claude extension is already seeded here; skipping its elevation check"
else
  got=$(claude_extension_elevation anarchy-chromium-claude)
  [[ $got == "sudo /usr/share/anarchy/bin/anarchy-install-chromium-claude" ]] ||
    fail "the Claude extension installer takes the passwordless grant without a terminal" "got: $got"
  got=$(claude_extension_elevation "")
  [[ $got == "pkexec /usr/share/anarchy/bin/anarchy-install-chromium-claude" ]] ||
    fail "the Claude extension installer falls back to polkit without the grant" "got: $got"
  pass "the Claude extension installer takes the passwordless grant and polkit elsewhere"
fi

# expect_rejected <drop-in> <command> [args...]
expect_rejected() {
  if STUB_DROPIN="$sudoers_dir/$1" ELEVATION_LOG="$test_tmp/elevation" PATH="$stub_bin:$PATH" \
    bash "$ROOT/bin/$2" "${@:3}" </dev/null >/dev/null 2>&1; then
    fail "$2 rejects '${*:3}'"
  fi
  got=$(elevation_for "$@")
  [[ -z $got ]] || fail "$2 rejects '${*:3}' before elevating" "got: $got"
}

for bad in "" 1C2027 abc12 abc1234 1c202g ../../etc/passwd "1c2027 1c2027" '$(id)' "1c2027;id" "#1c2027"; do
  expect_rejected anarchy-theme-browser anarchy-theme-set-browser-policy "$bad"
done
expect_rejected anarchy-theme-browser anarchy-theme-set-browser-policy 1c2027 ffffff
for bad in "" 1a1b26 "1a1b26 a9b1d6" "1a1b26;id"; do
  expect_rejected anarchy-theme-edge anarchy-theme-set-edge-policy "$bad"
done
expect_rejected anarchy-theme-edge anarchy-theme-set-edge-policy 1a1b26 A9B1D6
expect_rejected anarchy-theme-edge anarchy-theme-set-edge-policy 1a1b26 a9b1d6 ffffff
for bad in Quad9 "Cloudflare;id" "Cloudflare Google"; do
  expect_rejected anarchy-dns anarchy-dns "$bad"
done
expect_rejected anarchy-dns anarchy-dns Cloudflare Google
for bad in "" 1.2.3 dns.example.com "1.1.1.1 foo" $'1.1.1.1\n[main]' '1.1.1.1;id'; do
  expect_rejected anarchy-dns anarchy-dns Custom "$bad"
done
pass "helpers reject malformed arguments before elevating"
