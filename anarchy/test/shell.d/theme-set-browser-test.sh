#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

TMPDIR=$(mktemp -d)
TMP_BIN="$TMPDIR/bin"
CALL_LOG="$TMPDIR/calls.txt"
trap 'rm -rf "$TMPDIR"' EXIT

mkdir -p "$TMP_BIN"

# No browser is running unless a case says so, so the policy cases never
# refresh a real browser on the host.
cat > "$TMP_BIN/ps" <<'FAKE'
#!/bin/bash
exit 0
FAKE
chmod +x "$TMP_BIN/ps"

# Stub the privileged writer so we can observe whether the setter calls it.
cat > "$TMP_BIN/anarchy-theme-set-browser-policy" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" >> "${CALL_LOG:?}"
exit 0
FAKE
chmod +x "$TMP_BIN/anarchy-theme-set-browser-policy"

# A policy directory that already carries the target color, so the setter can
# skip everything.
policy_tmp="$TMPDIR/policies"
mkdir -p "$policy_tmp"
printf '{"BrowserThemeColor": "#1c2027", "BrowserColorScheme": "device"}\n' > "$policy_tmp/color.json"

# A test cannot make a root-owned file, so stat reports the owner the writer
# leaves behind, or a user-owned one.
stat_bin="$TMPDIR/stat-bin"
mkdir -p "$stat_bin"
cat >"$stat_bin/stat" <<'FAKE'
#!/bin/bash
printf '%s\n' "${STAT_OWNER:?}"
FAKE
chmod +x "$stat_bin/stat"

# No theme file -> fallback color #1c2027, which matches the fixture.
HOME="$TMPDIR" PATH="$stat_bin:$TMP_BIN:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" STAT_OWNER="root:root 644" \
  ANARCHY_BROWSER_POLICY_DIRS="$policy_tmp" CALL_LOG="$CALL_LOG" \
  bash "$ROOT/bin/anarchy-theme-set-browser" >/dev/null

if [[ -e $CALL_LOG ]]; then
  fail "setter skipped the privileged write when color.json already matches"
fi
pass "setter skips the privileged write when color.json already matches"

# The same color in a file the writer did not leave behind is not trusted.
HOME="$TMPDIR" PATH="$stat_bin:$TMP_BIN:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" STAT_OWNER="user:user 666" \
  ANARCHY_BROWSER_POLICY_DIRS="$policy_tmp" CALL_LOG="$CALL_LOG" \
  bash "$ROOT/bin/anarchy-theme-set-browser" >/dev/null

if [[ ! -e $CALL_LOG ]]; then
  fail "setter rewrites a matching color.json that is not root-owned 0644"
fi
pass "setter rewrites a matching color.json that is not root-owned 0644"

# Now point it at a policy dir whose color.json does not match.
rm -f "$CALL_LOG"
printf '{"BrowserThemeColor": "#ff0000"}\n' > "$policy_tmp/color.json"

HOME="$TMPDIR" PATH="$TMP_BIN:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" \
  ANARCHY_BROWSER_POLICY_DIRS="$policy_tmp" CALL_LOG="$CALL_LOG" \
  bash "$ROOT/bin/anarchy-theme-set-browser" >/dev/null

if [[ ! -e $CALL_LOG ]]; then
  fail "setter invoked the privileged writer when color.json mismatched"
fi
pass "setter invokes the privileged writer when color.json mismatches"

# etc/sudoers.d/anarchy-theme-browser admits six bare hex digits and nothing
# else, so a leading # would send every write to a password prompt.
[[ $(<"$CALL_LOG") == "1c2027" ]] ||
  fail "setter hands the writer the bare hex its sudoers rule admits" "got: $(<"$CALL_LOG")"
pass "setter hands the writer the bare hex its sudoers rule admits"

# No managed policy dirs at all must not vacuously skip the writer.
rm -f "$CALL_LOG"

HOME="$TMPDIR" PATH="$TMP_BIN:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" \
  ANARCHY_BROWSER_POLICY_DIRS="$TMPDIR/nonexistent" CALL_LOG="$CALL_LOG" \
  bash "$ROOT/bin/anarchy-theme-set-browser" >/dev/null

if [[ ! -e $CALL_LOG ]]; then
  fail "setter invoked the privileged writer when no managed dirs exist"
fi
pass "setter invokes the privileged writer when no managed dirs exist"

# Refreshes go to exactly the running browsers. ps is stubbed with a process
# table; each browser command logs its refresh.
browser_bin="$TMPDIR/browser-bin"
mkdir -p "$browser_bin"
cat >"$browser_bin/ps" <<'FAKE'
#!/bin/bash
printf '%s\n' \
  'chromium /usr/lib/chromium/chromium --type=renderer' \
  'brave /opt/brave-origin-bin/brave --profile' \
  'chrome /app/extra/chrome' \
  'bash bash -c pgrep -f brave'
FAKE
for command in chromium microsoft-edge-stable brave brave-origin; do
  printf '#!/bin/bash\nprintf "%%s\\n" "%s" >>"$REFRESH_LOG"\n' "$command" >"$browser_bin/$command"
done
cat >"$browser_bin/flatpak" <<'FAKE'
#!/bin/bash
case $1 in
ps) printf '%s\n' com.google.Chrome com.brave.Browser com.brave.Browser org.chromium.Chromium org.gnome.clocks ;;
run) echo "flatpak:$2" >>"$REFRESH_LOG" ;;
esac
FAKE
# Only the stubs count as installed, so a real browser on the host, such as
# brave, is neither preferred nor launched.
cat >"$browser_bin/anarchy-cmd-present" <<'FAKE'
#!/bin/bash
[[ -x ${BROWSER_BIN:?}/$1 ]]
FAKE
chmod +x "$browser_bin"/*

printf '{"BrowserThemeColor": "#ff0000"}\n' >"$policy_tmp/color.json"
refresh_log="$TMPDIR/refreshes"
HOME="$TMPDIR" PATH="$browser_bin:$TMP_BIN:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" \
  ANARCHY_BROWSER_POLICY_DIRS="$policy_tmp" CALL_LOG="$CALL_LOG" REFRESH_LOG="$refresh_log" BROWSER_BIN="$browser_bin" \
  bash "$ROOT/bin/anarchy-theme-set-browser" >/dev/null

refreshed=$(sort "$refresh_log" | tr '\n' ' ')
# Edge is installed but not running; brave-origin matches on its binary path,
# and the running "brave" process refreshes plain brave too.
[[ $refreshed == "brave brave-origin chromium flatpak:com.brave.Browser flatpak:com.google.Chrome flatpak:org.chromium.Chromium " ]] ||
  fail "setter refreshes exactly the running browsers (got: $refreshed)"
pass "setter refreshes exactly the running browsers"

# Flathub's Edge takes its colour from a flags file the user may have edited.
edge_flags="$TMPDIR/.var/app/com.microsoft.Edge/config/edge-flags.conf"
mkdir -p "$TMPDIR/.local/share/flatpak/app/com.microsoft.Edge" "${edge_flags%/*}"
printf '%s\n' '--install-autogenerated-theme=1,2,3' '# mine' '--disable-gpu' >"$edge_flags"
HOME="$TMPDIR" PATH="$TMP_BIN:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" \
  ANARCHY_BROWSER_POLICY_DIRS="$policy_tmp" CALL_LOG="$CALL_LOG" \
  bash "$ROOT/bin/anarchy-theme-set-browser" >/dev/null
[[ $(<"$edge_flags") == $'# mine\n--disable-gpu\n--install-autogenerated-theme=28,32,39' ]] ||
  fail "setter replaces Edge's colour and keeps the user's flags" "got: $(<"$edge_flags")"
pass "setter replaces Edge's colour and keeps the user's flags"

# A Firefox opened before it had our configuration would answer the reload with
# a new window. $$ stands in for one: its mounts name no extension.
mkdir -p "$TMPDIR/.local/share/flatpak/app/org.mozilla.firefox" "$TMPDIR/.local/state/anarchy/current/theme"
echo ':root {}' >"$TMPDIR/.local/state/anarchy/current/theme/firefox.css"
printf '#!/bin/bash\necho %s\n' "$$" >"$browser_bin/pgrep"
chmod +x "$browser_bin/pgrep"
firefox_config="$TMPDIR/.local/share/flatpak/extension/org.mozilla.firefox.systemconfig/x86_64/stable"
: >"$refresh_log"
set_firefox() {
  HOME="$TMPDIR" PATH="$browser_bin:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" REFRESH_LOG="$refresh_log" \
    bash "$ROOT/bin/anarchy-theme-set-firefox"
}
set_firefox
[[ -f $firefox_config/anarchy.css && -f $firefox_config/anarchy.cfg && ! -s $refresh_log ]] ||
  fail "Firefox gets the theme without a window being opened" "got: $(<"$refresh_log")"
pass "Firefox gets the theme without a window being opened"

mkdir -p "$TMPDIR/.local/state/anarchy/toggles"
touch "$TMPDIR/.local/state/anarchy/toggles/skip-firefox-theme-changes"
set_firefox
[[ ! -e $firefox_config/anarchy.css ]] || fail "skipping Firefox's theme takes ours away"
pass "skipping Firefox's theme takes ours away"
