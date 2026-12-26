#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin="$test_tmp/bin"
test_home="$test_tmp/home"
mkdir -p "$mock_bin" "$test_home/.local/share/applications" "$test_tmp/system/applications"
# Keep the launcher away from the running browser's singleton socket, which it
# would otherwise hand these test URLs to, and from the host's own browsers.
export XDG_CONFIG_HOME="$test_home/.config" XDG_CONFIG_DIRS="$test_tmp/etc"
export XDG_DATA_HOME="$test_home/.local/share" XDG_DATA_DIRS="$test_tmp/system"

cat >"$test_home/.local/share/applications/chromium.desktop" <<'EOF'
[Desktop Entry]
Exec=chromium %U
EOF

# Zen's binary name is not its window class, so only StartupWMClass finds it.
# Use a test-local path: anarchy-cmd-default-browser only accepts an installed Exec.
mkdir -p "$test_tmp/opt/zen-browser-bin"
cat >"$test_tmp/opt/zen-browser-bin/zen-bin" <<'SH'
#!/bin/bash
exit 0
SH
chmod +x "$test_tmp/opt/zen-browser-bin/zen-bin"
cat >"$test_home/.local/share/applications/zen.desktop" <<EOF
[Desktop Entry]
Exec=$test_tmp/opt/zen-browser-bin/zen-bin %u
StartupWMClass=zen
EOF

cat >"$mock_bin/xdg-settings" <<'SH'
#!/bin/bash
[[ -z ${BROWSER:-} ]] || printf '%s\n' "$BROWSER" >"$ANARCHY_TEST_XDG_SETTINGS_BROWSER"
[[ ${ANARCHY_TEST_XDG_SETTINGS_EMPTY:-0} == "1" ]] || echo "${ANARCHY_TEST_DEFAULT_BROWSER:-chromium.desktop}"
SH
cat >"$mock_bin/xdg-mime" <<'SH'
#!/bin/bash
if [[ $* == "query default x-scheme-handler/https" ]]; then
  echo "${ANARCHY_TEST_DEFAULT_BROWSER:-chromium.desktop}"
fi
SH
cat >"$mock_bin/chromium" <<'SH'
#!/bin/bash
exit 0
SH
cat >"$mock_bin/systemd-run" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >"$ANARCHY_TEST_BROWSER_LAUNCH"
SH
cp "$mock_bin/systemd-run" "$mock_bin/uwsm-app"
cat >"$mock_bin/anarchy-hyprland-focus-app" <<'SH'
#!/bin/bash
printf '%s\n' "$1" >"$ANARCHY_TEST_BROWSER_FOCUS"
SH
chmod +x "$mock_bin"/*

launch_log="$test_tmp/launch"
focus_log="$test_tmp/focus"
xdg_settings_browser="$test_tmp/xdg-settings-browser"
HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" HYPRLAND_INSTANCE_SIGNATURE=test \
  ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" ANARCHY_TEST_BROWSER_FOCUS="$focus_log" \
  bash "$ROOT/bin/anarchy-launch-browser"

[[ ! -e $focus_log ]] || fail "browser launcher leaves a new window on the current workspace"

HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" HYPRLAND_INSTANCE_SIGNATURE=test \
  ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" ANARCHY_TEST_BROWSER_FOCUS="$focus_log" \
  bash "$ROOT/bin/anarchy-launch-browser" --private

[[ ! -e $focus_log ]] || fail "private browser launcher leaves a new window on the current workspace"

HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" HYPRLAND_INSTANCE_SIGNATURE=test \
  ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" ANARCHY_TEST_BROWSER_FOCUS="$focus_log" \
  bash "$ROOT/bin/anarchy-launch-browser" "https://example.test/authorize"

grep -F 'https://example.test/authorize' "$launch_log" >/dev/null || fail "browser launcher passes through the URL"
grep -Fx '^chromium.*$' "$focus_log" >/dev/null || fail "browser launcher focuses the default browser window"

rm -f "$focus_log" "$xdg_settings_browser"

HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" HYPRLAND_INSTANCE_SIGNATURE=test \
  BROWSER=anarchy-launch-browser ANARCHY_TEST_XDG_SETTINGS_EMPTY=1 \
  ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" ANARCHY_TEST_BROWSER_FOCUS="$focus_log" \
  ANARCHY_TEST_XDG_SETTINGS_BROWSER="$xdg_settings_browser" \
  bash "$ROOT/bin/anarchy-launch-browser" "https://example.test/fallback"

grep -F 'https://example.test/fallback' "$launch_log" >/dev/null ||
  fail "browser launcher falls back to the HTTPS handler when xdg-settings is empty"
[[ ! -e $xdg_settings_browser ]] ||
  fail "browser launcher unsets BROWSER before reading xdg-settings"
grep -Fx '^chromium.*$' "$focus_log" >/dev/null ||
  fail "browser launcher focuses the browser resolved from the HTTPS handler"

rm -f "$focus_log" "$launch_log"

HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" HYPRLAND_INSTANCE_SIGNATURE=test \
  ANARCHY_TEST_DEFAULT_BROWSER=zen.desktop \
  ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" ANARCHY_TEST_BROWSER_FOCUS="$focus_log" \
  bash "$ROOT/bin/anarchy-launch-browser" "https://example.test/zen"

grep -Fx '^zen$' "$focus_log" >/dev/null ||
  fail "browser launcher focuses the window class the desktop entry declares"

pass "browser launcher follows opened links to the browser workspace"

rm -f "$launch_log"
cat >"$mock_bin/anarchy-cmd-browser-handoff" <<'SH'
#!/bin/bash
[[ $1 == "chromium" && $2 == "https://example.test/running" ]]
SH
chmod +x "$mock_bin/anarchy-cmd-browser-handoff"

HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" \
  ANARCHY_TEST_BROWSER_FOCUS="$focus_log" bash "$ROOT/bin/anarchy-launch-browser" "https://example.test/running"

[[ ! -e $launch_log ]] || fail "browser launcher starts no browser when the running one takes the URL"
pass "browser launcher hands a URL to the running browser"

rm -f "$mock_bin/anarchy-cmd-browser-handoff" "$launch_log"
help_log="$test_tmp/help"
cat >"$mock_bin/chromium" <<'SH'
#!/bin/bash
[[ $1 != "--help" ]] || printf 'probed\n' >>"$ANARCHY_TEST_BROWSER_HELP"
SH
chmod +x "$mock_bin/chromium"
launch() {
  HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" \
    ANARCHY_TEST_BROWSER_FOCUS="$focus_log" ANARCHY_TEST_BROWSER_HELP="$help_log" \
    bash "$ROOT/bin/anarchy-launch-browser" "$@"
}

launch "https://example.test/a--private-b"
[[ ! -e $help_log ]] || fail "an ordinary launch doesn't probe the browser's flags"
grep -F 'https://example.test/a--private-b' "$launch_log" >/dev/null || fail "an ordinary launch leaves its arguments alone"
pass "an ordinary launch doesn't probe the browser's flags"

launch --private
[[ -s $help_log ]] || fail "a private launch probes the browser's private flag"
grep -F -- 'chromium --incognito' "$launch_log" >/dev/null || fail "a private launch passes the browser's private flag"
pass "a private launch passes the browser's private flag"

rm -f "$launch_log"
launch --private "https://example.test/path/--private-doc"
grep -F -- 'chromium --incognito https://example.test/path/--private-doc' "$launch_log" >/dev/null ||
  fail "a private launch only replaces exact --private tokens and preserves URLs containing --private" "$(cat "$launch_log")"
pass "a private launch preserves URLs containing --private"

# Ladybird exits on a flag it doesn't know, so --incognito would open nothing.
mkdir -p "$test_tmp/opt/ladybird/bin"
cp "$test_tmp/opt/zen-browser-bin/zen-bin" "$test_tmp/opt/ladybird/bin/Ladybird"
cat >"$test_home/.local/share/applications/org.ladybird.Ladybird.desktop" <<EOF
[Desktop Entry]
Exec=$test_tmp/opt/ladybird/bin/Ladybird %U
EOF
rm -f "$launch_log"
ANARCHY_TEST_DEFAULT_BROWSER=org.ladybird.Ladybird.desktop launch --private
grep -F -- '/Ladybird --temporary-profile' "$launch_log" >/dev/null ||
  fail "a private Ladybird launch uses a temporary profile" "$(cat "$launch_log")"
pass "a private Ladybird launch uses a temporary profile"

# The resolver reads every XDG data dir, so the launcher has to read Exec=
# from the same ones; a browser outside ~/.local and /usr used to resolve and
# then launch an empty command.
cat >"$XDG_DATA_DIRS/applications/vivaldi-stable.desktop" <<'EOF'
[Desktop Entry]
Exec=vivaldi %U
EOF
cat >"$mock_bin/vivaldi" <<'SH'
#!/bin/bash
exit 0
SH
chmod +x "$mock_bin/vivaldi"
mkdir -p "$XDG_CONFIG_HOME"
cat >"$XDG_CONFIG_HOME/mimeapps.list" <<'EOF'
[Default Applications]
x-scheme-handler/http=vivaldi-stable.desktop
EOF

rm -f "$launch_log"
launch "https://example.test/vivaldi"
grep -F -- ' -- vivaldi https://example.test/vivaldi' "$launch_log" >/dev/null ||
  fail "a browser in XDG_DATA_DIRS launches from its desktop entry" "$(cat "$launch_log")"
pass "browser launcher reads Exec= from the data dirs the resolver searched"

# With nothing to launch, the failure has to be visible from a keybinding,
# where stderr goes nowhere, and must never reach uwsm-app as an empty command.
rm -f "$XDG_CONFIG_HOME/mimeapps.list" "$test_home/.local/share/applications/chromium.desktop" "$launch_log"
cat >"$mock_bin/xdg-settings" <<'SH'
#!/bin/bash
echo anarchy-browser.desktop
SH
cat >"$mock_bin/xdg-mime" <<'SH'
#!/bin/bash
echo anarchy-browser.desktop
SH
cat >"$mock_bin/anarchy-notification-send" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >"$ANARCHY_TEST_BROWSER_NOTIFY"
SH
chmod +x "$mock_bin/xdg-settings" "$mock_bin/xdg-mime" "$mock_bin/anarchy-notification-send"
notify_log="$test_tmp/notify"
rm -f "$notify_log"

status=0
HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" \
  ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" ANARCHY_TEST_BROWSER_NOTIFY="$notify_log" \
  bash "$ROOT/bin/anarchy-launch-browser" "https://example.test/none" 2>/dev/null || status=$?

(( status == 1 )) || fail "browser launcher exits 1 when no browser is found" "status: $status"
[[ ! -e $launch_log ]] || fail "browser launcher starts nothing when no browser is found" "$(cat "$launch_log")"
grep -F "No default browser found" "$notify_log" >/dev/null ||
  fail "browser launcher says no default browser was found" "$(cat "$notify_log" 2>/dev/null)"
pass "browser launcher fails visibly instead of handing uwsm-app an empty command"

# A web app reaches the same empty command through its Chrome or Chromium
# fallback when the default is not Chromium-based, so it needs its own guard
# and message.
cat >"$XDG_DATA_DIRS/applications/firefox.desktop" <<'EOF'
[Desktop Entry]
Exec=firefox %u
EOF
cat >"$mock_bin/firefox" <<'SH'
#!/bin/bash
exit 0
SH
chmod +x "$mock_bin/firefox"
cat >"$XDG_CONFIG_HOME/mimeapps.list" <<'EOF'
[Default Applications]
x-scheme-handler/http=firefox.desktop
EOF
rm -f "$notify_log" "$launch_log"
status=0
HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" \
  ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" ANARCHY_TEST_BROWSER_NOTIFY="$notify_log" \
  bash "$ROOT/bin/anarchy-launch-webapp" "https://example.test/app" 2>/dev/null || status=$?

(( status == 1 )) || fail "web app launcher exits 1 when no browser is found" "status: $status"
[[ ! -e $launch_log ]] || fail "web app launcher starts nothing when no browser is found" "$(cat "$launch_log")"
grep -F "Web apps need a Chromium-based browser" "$notify_log" >/dev/null ||
  fail "web app launcher asks for a Chromium-based browser" "$(cat "$notify_log" 2>/dev/null)"
pass "web app launcher fails visibly instead of handing uwsm-app an empty command"

# A default browser that is not Chromium-based still opens web apps in Chromium.
launch_webapp() {
  rm -f "$launch_log"
  HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" \
    ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" ANARCHY_TEST_BROWSER_NOTIFY="$notify_log" \
    bash "$ROOT/bin/anarchy-launch-webapp" "https://example.test/app" 2>/dev/null || true
}
cat >"$XDG_DATA_DIRS/applications/chromium.desktop" <<'EOF'
[Desktop Entry]
Exec=chromium --enable-features=Some,Other %U
EOF
launch_webapp
grep -F -- '-- chromium --enable-features=Some,Other --app=https://example.test/app' "$launch_log" >/dev/null ||
  fail "a web app falls back to Chromium, started with its entry's options" "$(cat "$launch_log" 2>/dev/null)"
pass "web app launcher falls back to Chromium when the default is not Chromium-based"

# An update closes a running browser only while none of its windows, web apps
# included, are open, and leaves it alone when they can't be listed.
cat >"$mock_bin/hyprctl" <<'SH'
#!/bin/bash
[[ -n $ANARCHY_TEST_CLIENTS ]] && echo "$ANARCHY_TEST_CLIENTS"
SH
cat >"$mock_bin/pgrep" <<'SH'
#!/bin/bash
[[ -z $ANARCHY_TEST_STUCK ]] && grep -q '^pkill' "$ANARCHY_TEST_CLOSED" 2>/dev/null && exit 1
[[ ${ANARCHY_TEST_MAINPID:-4242} != 0 ]] && echo "${ANARCHY_TEST_MAINPID:-4242}"
SH
cat >"$mock_bin/pkill" <<'SH'
#!/bin/bash
[[ ${ANARCHY_TEST_MAINPID:-4242} == 0 ]] && exit 1
printf 'pkill %s\n' "$*" >>"$ANARCHY_TEST_CLOSED"
SH
cat >"$mock_bin/sleep" <<'SH'
#!/bin/bash
[[ -n $ANARCHY_TEST_STUCK ]] || exec /usr/bin/sleep "$@"
SH
chmod +x "$mock_bin/hyprctl" "$mock_bin/pgrep" "$mock_bin/pkill" "$mock_bin/sleep"
closed_log="$test_tmp/closed"
notify_restart_log="$test_tmp/notify-restart"
cat >"$mock_bin/anarchy-notification-send" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$ANARCHY_TEST_NOTIFY"
SH
chmod +x "$mock_bin/anarchy-notification-send"
restart_browser() { # <clients-json> [main-pid] [flag, --quiet as an update passes it]
  rm -f "$closed_log" "$notify_restart_log"
  local flag=${3---quiet}
  PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" ANARCHY_TEST_CLOSED="$closed_log" ANARCHY_TEST_CLIENTS="$1" \
    ANARCHY_TEST_MAINPID="${2:-4242}" ANARCHY_TEST_NOTIFY="$notify_restart_log" bash "$ROOT/bin/anarchy-restart-browser" ${flag:+"$flag"}
}
restart_browser '[{"pid": 1, "class": "Alacritty"}]'
grep -q '^pkill.*helium' "$closed_log" || fail "a browser with no windows is closed after an update"
ANARCHY_TEST_STUCK=1 restart_browser '[{"pid": 1, "class": "Alacritty"}]' && fail "a browser that won't close fails the restart"
restart_browser '[{"pid": 4242, "class": "chrome-mail.google.com__-Default"}]'
[[ ! -e $closed_log ]] || fail "a browser showing a web app is not closed under it"
[[ ! -e $notify_restart_log ]] || fail "an update says nothing about the browser it leaves running"
restart_browser ''
[[ ! -e $closed_log ]] || fail "a browser whose windows can't be listed is left alone"
pass "an update closes a running browser only while it has no windows open"

# Restarting from the menu under open windows would lose their tabs, so it asks
# for them to be closed instead.
restart_browser '[{"pid": 4242, "class": "chromium"}]' 4242 ""
[[ ! -e $closed_log ]] || fail "a browser restart asked for under open windows leaves them alone"
grep -F "Close the browser's windows to restart it" "$notify_restart_log" >/dev/null ||
  fail "a browser restart asked for under open windows says why it waits" "$(cat "$notify_restart_log" 2>/dev/null)"
restart_browser '' 4242 ""
[[ ! -e $closed_log && -s $notify_restart_log ]] || fail "a browser restart asked for when windows can't be listed says why it waits"
pass "a browser restart from the menu asks for its windows to be closed first"

runs_browser() { # <clients-json> <browser-pids>
  PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_TEST_CLIENTS="$1" ANARCHY_TEST_MAINPID="$2" bash "$ROOT/bin/anarchy-runs-browser"
}
runs_browser '[{"pid": 777, "class": "firefox"}]' 777 || fail "a browser window counts as open"
runs_browser '[{"pid": 1, "class": "Alacritty"}]' 777 && fail "a running browser with no windows doesn't count as open"
runs_browser '[{"pid": 1, "class": "Alacritty"}]' 0 && fail "no browser running doesn't count as open"
pass "any browser's windows count as open"

# Forced, it restarts under open windows and opens a window again.
cat >"$mock_bin/anarchy-launch-browser" <<'SH'
#!/bin/bash
SH
chmod +x "$mock_bin/anarchy-launch-browser"
restart_browser '[{"pid": 4242, "class": "chromium"}]' 4242 --force
grep -q '^pkill' "$closed_log" || fail "a forced browser restart closes open browsers"
[[ ! -e $notify_restart_log ]] || fail "a forced browser restart doesn't ask for windows to be closed"
pass "a forced browser restart restarts under open windows"

cat >"$mock_bin/flatpak" <<'SH'
#!/bin/bash
exit 0
SH
chmod +x "$mock_bin/flatpak"
cat >"$test_home/.local/share/applications/org.chromium.Chromium.desktop" <<EOF
[Desktop Entry]
Exec=$mock_bin/flatpak run --branch=stable --arch=x86_64 --command=chromium --file-forwarding org.chromium.Chromium @@u %U @@
StartupWMClass=org.chromium.Chromium
EOF
: >"$launch_log"
: >"$focus_log"
cat >"$XDG_CONFIG_HOME/mimeapps.list" <<'EOF'
[Default Applications]
x-scheme-handler/http=org.chromium.Chromium.desktop
EOF
HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" HYPRLAND_INSTANCE_SIGNATURE=test \
  ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" ANARCHY_TEST_BROWSER_FOCUS="$focus_log" \
  ANARCHY_TEST_BROWSER_NOTIFY="$notify_log" \
  bash "$ROOT/bin/anarchy-launch-browser" --private "https://example.test/flatpak"
grep -F 'run org.chromium.Chromium --incognito https://example.test/flatpak' "$launch_log" >/dev/null ||
  fail "browser launcher runs Flatpak desktop entries with the browser private flag"
grep -Fx '^org.chromium.Chromium$' "$focus_log" >/dev/null ||
  fail "browser launcher focuses the Flatpak browser window"
pass "browser launcher runs Flatpak desktop entries with private flags"

# Web apps use the same Flatpak desktop entry: the launcher must run the app
# id, not hand --app= to the bare `flatpak` command.
: >"$launch_log"
HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" \
  ANARCHY_TEST_BROWSER_LAUNCH="$launch_log" \
  bash "$ROOT/bin/anarchy-launch-webapp" "https://example.test/app"
grep -F 'flatpak run org.chromium.Chromium --app=https://example.test/app' "$launch_log" >/dev/null ||
  fail "webapp launcher runs Flatpak browsers through their app id" "$(cat "$launch_log")"
pass "webapp launcher runs Flatpak desktop entries"
