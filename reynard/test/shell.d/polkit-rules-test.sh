#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

# --- What the rules allow without a password ---

# polkitd reads the file with an engine that knows only ES5.
run_node_test <<'JS'
const fs = require('fs')
const vm = require('vm')
const source = fs.readFileSync(root + '/default/polkit/49-reynard.rules', 'utf8')
assert(!/\b(let|const|class)\b\s+\w+\s*[={]|=>|`/.test(source.replace(/\/\/.*$/gm, '')), 'the rules are written in ES5')

let rule
const sandbox = vm.createContext({ polkit: { addRule: f => { rule = f }, Result: { YES: 'yes', NO: 'no', AUTH_ADMIN: 'an administrator' } } })
// As polkit loads them: the list reynard-user writes, then the rules.
const load = list => {
  if (list !== undefined) vm.runInContext(`var reynardPermissions = ${list};`, sandbox)
  vm.runInContext(source, sandbox)
}
load()

const people = {
  admin: { groups: ['wheel'], active: true, local: true },
  remoteAdmin: { groups: ['wheel'], active: false, local: false },
  person: { groups: [], active: true, local: true },
  away: { groups: [], active: false, local: true },
  remote: { groups: [], active: true, local: false }
}
const ask = (who, id, details) => {
  const { groups, active, local } = people[who]
  const answer = rule({ id, lookup: key => details[key] }, { user: who, active, local, isInGroup: group => groups.includes(group) })
  return answer || 'ask'
}
const all = answers => Object.fromEntries(Object.keys(people).map((who, at) => [who, answers[at]]))
const check = (id, details, answers, what) => {
  const got = Object.fromEntries(Object.keys(people).map(who => [who, ask(who, id, details)]))
  assertDeepEqual(got, all(answers), what)
}
const run = (line, answers, user = 'root') =>
  check('org.freedesktop.policykit.exec', { command_line: line, user }, answers, `polkit answers for: ${line}`)

const anyone = ['yes', 'yes', 'yes', 'no', 'no']
const administrators = ['yes', 'yes', 'ask', 'ask', 'ask']
const nobody = ['ask', 'ask', 'ask', 'ask', 'ask']
const bin = '/usr/share/reynard/bin/reynard-'

for (const line of ['/usr/bin/iw dev wlan0 scan abort', '/usr/bin/iw dev wifi_0.1-a scan abort', '/usr/bin/chronyc burst 4/4',
  '/usr/bin/chronyc makestep', bin + 'restart-trackpad-driver', bin + 'theme-set-browser-policy 1c2027',
  bin + 'theme-set-edge-policy 1a1b26 a9b1d6', bin + 'theme-set-login-colors 1a1b26 a9b1d6 7aa2f7 f7768e theme 6',
  bin + 'theme-set-login-colors 1a1b26 a9b1d6 7aa2f7 f7768e circle 12'])
  run(line, anyone)
for (const line of [bin + 'dns Cloudflare', bin + 'dns DHCP', bin + 'theme-set-splash-scale',
  bin + 'theme-set-splash-colors 1a1b26 a9b1d6 7aa2f7 f7768e'])
  run(line, administrators)
for (const line of ['/usr/bin/iw dev wlan0 scan', '/usr/bin/iw dev wlan0 scan abort extra', '/usr/bin/iw dev -wlan0 scan abort',
  '/usr/bin/iw dev ../wlan0 scan abort', '/usr/bin/iw reg set US', '/tmp/usr/bin/iw dev wlan0 scan abort', '/usr/bin/chronyc',
  '/usr/bin/chronyc makestep; id', '/usr/bin/chronyc makestep\n/bin/sh', '/usr/bin/chronyc add server evil',
  bin + 'restart-trackpad-driver --anything', bin + 'theme-set-browser-policy', bin + 'theme-set-browser-policy 1C2027',
  bin + 'theme-set-browser-policy 1c2027 /etc/shadow', bin + 'theme-set-edge-policy 1a1b26', bin + 'dns Custom 1.1.1.1',
  bin + 'dns Quad9', bin + 'dns', bin + 'theme-set-splash-scale /etc/shadow', bin + 'theme-set-splash-colors 1a1b26',
  bin + 'theme-set-login-colors 1a1b26 a9b1d6 7aa2f7 f7768e', bin + 'theme-set-login-colors 1a1b26 a9b1d6 7aa2f7 f7768e star 6',
  bin + 'theme-set-login-colors 1a1b26 a9b1d6 7aa2f7 f7768e theme 6 1000',
  '/bin/sh', ''])
  run(line, nobody)
run('/usr/bin/chronyc makestep', nobody, 'postgres')
run(undefined, nobody)

const unit = (unit, verb) => ({ unit, verb })
const units = 'org.freedesktop.systemd1.manage-units'
for (const verb of ['start', 'stop'])
  check(units, unit('bluetooth.service', verb), ['yes', 'yes', 'yes', 'ask', 'ask'], `bluetooth.service can be told to ${verb}`)
check(units, unit('bluetooth.service', 'restart'), nobody, 'only starting and stopping Bluetooth is allowed')
for (const vt of [7, 12])
  check(units, unit(`reynard-switch-user@${vt}.service`, 'start'), ['yes', 'ask', 'yes', 'ask', 'ask'], `a login screen opens on console ${vt}`)
for (const [name, verb] of [['reynard-switch-user@1.service', 'start'], ['reynard-switch-user@13.service', 'start'],
  ['reynard-switch-user@7.service', 'stop'], ['reynard-switch-user@7.service.d', 'start']])
  check(units, unit(name, verb), nobody, `${verb} ${name} asks`)
check(units, unit('sshd.service', 'start'), nobody, 'no other unit is allowed')
check('org.freedesktop.timedate1.set-timezone', {}, administrators, 'an administrator changes the time zone')
check('org.freedesktop.timedate1.set-time', {}, nobody, 'setting the time asks')
const approved = ['ask', 'ask', 'an administrator', 'an administrator', 'an administrator']
for (const id of ['fwupd.update-internal-trusted', 'fwupd.downgrade-hotplug', 'login1.power-off-multiple-sessions', 'login1.reboot-multiple-sessions'])
  check(`org.freedesktop.${id}`, {}, approved, `${id} takes an administrator`)
for (const id of ['fwupd.refresh-remote', 'login1.power-off', 'login1.reboot'])
  check(`org.freedesktop.${id}`, {}, nobody, `${id} is left as Fedora has it`)
check('org.freedesktop.systemd1.manage-unit-files', unit('bluetooth.service', 'start'), nobody, 'enabling units asks')

// What administrators let the others do. The last two people are never at the screen.
const exec = line => ['org.freedesktop.policykit.exec', { command_line: line, user: 'root' }]
const held = new Set(['firmware', 'power'])
const covered = {
  update: [exec('/usr/bin/bootc upgrade')],
  firmware: [['org.freedesktop.fwupd.update-internal-trusted', {}]],
  power: [['org.freedesktop.login1.power-off-multiple-sessions', {}]],
  apps: [['org.freedesktop.Flatpak.app-install', {}], ['org.freedesktop.Flatpak.runtime-uninstall', {}]],
  system: [['org.freedesktop.hostname1.set-static-hostname', {}], ['org.freedesktop.timedate1.set-timezone', {}],
    exec(bin + 'region-root cn'), exec(bin + 'dns Google')],
  devices: [['org.opensuse.cupspkhelper.mechanism.printeraddremove', {}], ['org.fedoraproject.FirewallD1.all', {}],
    ['org.freedesktop.NetworkManager.settings.modify.system', {}], exec('/usr/bin/lpadmin -x Office_2'),
    exec('/usr/bin/systemctl disable --now firewalld'),
    exec('/usr/bin/firewall-offline-cmd --add-port=22/tcp --add-port=6000-6010/udp')],
  edition: [exec('/usr/bin/bootc switch ghcr.io/reynard-linux/reynard-gx-nvidia:latest')]
}
for (const key of Object.keys(covered)) {
  for (const [id, details] of covered[key]) {
    const answer = () => ['person', 'away', 'remote', 'admin'].map(who => ask(who, id, details))
    const what = `${key}: ${id} ${details.command_line || ''}`
    const asks = held.has(key) ? 'an administrator' : 'ask'
    load('{}')
    const administrator = ask('admin', id, details)
    assertDeepEqual(answer(), [asks, asks, asks, administrator], `${what} asks by default`)
    load(JSON.stringify({ default: { [key]: 'allow' } }))
    assertDeepEqual(answer(), ['yes', asks, asks, administrator], `${what} is allowed at the screen`)
    load(JSON.stringify({ default: { [key]: 'allow' }, users: { person: { [key]: 'deny' }, admin: { [key]: 'deny' } } }))
    assertDeepEqual(answer(), ['no', asks, asks, administrator], `${what} follows the person's own setting, and never holds back an administrator`)
    load(JSON.stringify({ default: { [key]: 'deny' }, users: { person: { [key]: 'ask' } } }))
    assertDeepEqual(answer(), [asks, 'no', 'no', administrator], `${what} can be refused to the others`)
  }
}

// What amounts to root is never given away with the rest, but can be refused.
load(JSON.stringify({ default: Object.fromEntries(Object.keys(covered).map(key => [key, 'allow'])) }))
for (const [id, details] of [['org.freedesktop.fwupd.update-internal', {}], ['org.freedesktop.Flatpak.install-bundle', {}],
  ['org.opensuse.cupspkhelper.mechanism.all-edit', {}], ['org.fedoraproject.FirewallD1.direct', {}], exec(bin + 'dns Custom 1.1.1.1'),
  exec('/usr/bin/bootc switch ghcr.io/evil/reynard-gx:latest'), exec('/usr/bin/bootc switch ghcr.io/reynard-linux/reynard-gx:latest --apply'),
  exec('/usr/bin/bootc upgrade --apply'), exec('/tmp/usr/bin/bootc upgrade'), exec(bin + 'region-root us'), exec(bin + 'user allow person update'),
  exec('/usr/bin/lpadmin -x a -h evil'), exec('/usr/bin/systemctl disable --now sshd'), exec('/usr/bin/firewall-offline-cmd --add-port=22/tcp --panic-on'),
  ['org.freedesktop.Flatpak.configure-remote', {}], ['org.freedesktop.systemd1.manage-units', unit('sshd.service', 'start')]])
  assert(ask('person', id, details) !== 'yes', `${id} ${details.command_line || ''} is never given away`)
load(JSON.stringify({ default: { system: 'deny', apps: 'deny', firmware: 'deny' } }))
for (const [id, details] of [['org.freedesktop.fwupd.update-internal', {}], ['org.freedesktop.Flatpak.install-bundle', {}], exec(bin + 'dns Custom 1.1.1.1')])
  assertEqual(ask('person', id, details), 'no', `${id} ${details.command_line || ''} is refused with the rest`)

const runtime = 'org.freedesktop.Flatpak.runtime-install'
load(JSON.stringify({ default: { update: 'allow', apps: 'deny' } }))
assertEqual(ask('person', runtime, {}), 'yes', 'an update brings the runtime its apps need')

// The list is gone or broken at the next load, and polkit still has the old one.
load()
assertEqual(ask('person', ...covered.update[0]), 'ask', 'without a list everything is as it was')
for (const list of ['null', '[]', '"x"', '{"users":{"person":null},"default":7}', '{"default":{"update":"yes"},"users":{"__proto__":{"person":{"update":"allow"}}}}']) {
  load(list)
  assertEqual(ask('person', ...covered.update[0]), 'ask', `a list like ${list} gives nothing away`)
}
JS
pass "the polkit rules allow exactly what the desktop runs by itself, and what administrators let others do"

# --- Root halves resolve helpers from a trusted PATH ---

# A dev link puts a user-writable checkout bin/ on PATH and on sudo's
# secure_path, so each helper must pin PATH to system directories once it holds
# root. Each runs as root inside a user and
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

  # reynard-dns with no argument only reads the DNS config.
  etc=$(scratch_etc dns)
  as_root "$etc" "$ROOT/bin/reynard-dns" </dev/null >/dev/null 2>&1 ||
    fail "root reynard-dns runs its read-only trusted-PATH probe"
  assert_trusted_path reynard-dns

  # reynard-theme-set-browser-policy writes its fixed policy directories: a
  # planted color.json directory or symlink is replaced, a planted managed
  # directory symlink and a browser that is not installed are left alone.
  etc=$(scratch_etc browser)
  mkdir -p "$etc/chromium/policies/managed/color.json/nested" "$etc/brave/policies/managed" \
    "$etc/opt/chrome/policies" "$test_tmp/attacker"
  printf 'original\n' >"$test_tmp/pwn"
  ln -s "$test_tmp/pwn" "$etc/brave/policies/managed/color.json"
  ln -s "$test_tmp/attacker" "$etc/opt/chrome/policies/managed"
  as_root "$etc" "$ROOT/bin/reynard-theme-set-browser-policy" 1c2027 </dev/null >/dev/null 2>&1 ||
    fail "root reynard-theme-set-browser-policy writes the policy directories"
  assert_trusted_path reynard-theme-set-browser-policy
  for browser in chromium brave; do
    policy="$etc/$browser/policies/managed/color.json"
    [[ -f $policy && ! -L $policy ]] ||
      fail "root reynard-theme-set-browser-policy replaces a planted $browser color.json with a file"
    [[ $(jq -r .BrowserThemeColor "$policy") == "#1c2027" ]] ||
      fail "root reynard-theme-set-browser-policy writes the color into $browser's policy"
  done
  [[ $(<"$test_tmp/pwn") == "original" ]] ||
    fail "root reynard-theme-set-browser-policy does not write through a planted color.json symlink"
  [[ -z $(ls -A "$test_tmp/attacker") ]] ||
    fail "root reynard-theme-set-browser-policy skips a managed directory that is a symlink"
  etc=$(scratch_etc browser-absent)
  mkdir -p "$etc/chromium/policies"
  as_root "$etc" "$ROOT/bin/reynard-theme-set-browser-policy" 1c2027 </dev/null >/dev/null 2>&1 || true
  [[ ! -e $etc/opt/chrome && ! -e $etc/brave ]] ||
    fail "root reynard-theme-set-browser-policy does not create a policy root for a browser that is not installed"

  # Edge installs whatever its policy names, so the theme must be a real file in
  # /etc even where links were planted, and its id must be the key's: Edge
  # refuses a theme that isn't.
  etc=$(scratch_etc edge)
  mkdir -p "$etc/opt/edge/policies/managed" "$test_tmp/edge-attacker"
  ln -s "$test_tmp/edge-attacker" "$etc/opt/edge/theme"
  ln -s "$test_tmp/pwn" "$etc/opt/edge/policies/managed/theme.json"
  as_root "$etc" "$ROOT/bin/reynard-theme-set-edge-policy" 1a1b26 a9b1d6 </dev/null >/dev/null 2>&1 ||
    fail "root reynard-theme-set-edge-policy builds the theme"
  assert_trusted_path reynard-theme-set-edge-policy
  [[ $(<"$test_tmp/pwn") == "original" && -z $(ls -A "$test_tmp/edge-attacker") ]] ||
    fail "root reynard-theme-set-edge-policy does not write through planted links"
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
  as_root "$etc" "$ROOT/bin/reynard-theme-set-edge-policy" 1a1b26 a9b1d6 </dev/null >/dev/null 2>&1 || true
  [[ ! -e $etc/opt ]] || fail "root reynard-theme-set-edge-policy does not create Edge's policy folder"

  pass "root helpers resolve system tools from a trusted PATH and honor no caller overrides"
else
  skip "no unprivileged user and mount namespace; skipping the root trusted-PATH probes"
fi

# --- Helpers ask polkit for the packaged copy ---

# Root needs no elevation, so nothing would stand between these helpers and
# the machine's real DNS and browser policy.
if (( EUID == 0 )); then
  skip "running as root; skipping the elevation checks, which would rewrite this machine's DNS and browser policy"
  exit 0
fi

stub_bin="$test_tmp/bin"
mkdir -p "$stub_bin"
for command in pkexec sudo; do
  printf '#!/bin/bash\nprintf "%%s %%s\\n" %s "$*" >"$ELEVATION_LOG"\n' "$command" >"$stub_bin/$command"
done
chmod +x "$stub_bin"/*

# elevation_for <command> [args...]
elevation_for() {
  : >"$test_tmp/elevation"
  ELEVATION_LOG="$test_tmp/elevation" REYNARD_PATH="$test_tmp/checkout" PATH="$stub_bin:$PATH" \
    bash "$ROOT/bin/$1" "${@:2}" </dev/null >/dev/null 2>&1 || true
  cat "$test_tmp/elevation"
}

while IFS='|' read -r command args want; do
  read -ra argv <<<"$args"
  got=$(elevation_for "$command" "${argv[@]}")
  [[ $got == "pkexec /usr/share/reynard/bin/$command${want:+ $want}" ]] ||
    fail "$command $args asks polkit for the packaged copy" "got: $got"
done <<'ROWS'
reynard-dns|Cloudflare|Cloudflare
reynard-dns|cloudflare|Cloudflare
reynard-dns|DHCP|DHCP
reynard-dns|Custom 1.1.1.1|Custom 1.1.1.1
reynard-restart-trackpad-driver||
reynard-theme-set-browser-policy|1c2027|1c2027
reynard-theme-set-edge-policy|1a1b26 a9b1d6|1a1b26 a9b1d6
reynard-theme-set-splash-colors|1a1b26 a9b1d6 7aa2f7 f7768e|1a1b26 a9b1d6 7aa2f7 f7768e
reynard-theme-set-splash-scale||
ROWS
pass "helpers ask polkit for the packaged copy, wherever they are run from"

# expect_rejected <command> [args...]
expect_rejected() {
  if ELEVATION_LOG="$test_tmp/elevation" PATH="$stub_bin:$PATH" bash "$ROOT/bin/$1" "${@:2}" </dev/null >/dev/null 2>&1; then
    fail "$1 rejects '${*:2}'"
  fi
  got=$(elevation_for "$@")
  [[ -z $got ]] || fail "$1 rejects '${*:2}' before elevating" "got: $got"
}

for bad in "" 1C2027 abc12 abc1234 1c202g ../../etc/passwd "1c2027 1c2027" '$(id)' "1c2027;id" "#1c2027"; do
  expect_rejected reynard-theme-set-browser-policy "$bad"
done
expect_rejected reynard-theme-set-browser-policy 1c2027 ffffff
for bad in "" 1a1b26 "1a1b26 a9b1d6" "1a1b26;id"; do
  expect_rejected reynard-theme-set-edge-policy "$bad"
done
expect_rejected reynard-theme-set-edge-policy 1a1b26 A9B1D6
expect_rejected reynard-theme-set-edge-policy 1a1b26 a9b1d6 ffffff
for bad in Quad9 "Cloudflare;id" "Cloudflare Google"; do
  expect_rejected reynard-dns "$bad"
done
expect_rejected reynard-dns Cloudflare Google
for bad in "" 1.2.3 dns.example.com "1.1.1.1 foo" $'1.1.1.1\n[main]' '1.1.1.1;id'; do
  expect_rejected reynard-dns Custom "$bad"
done
pass "helpers reject malformed arguments before elevating"
