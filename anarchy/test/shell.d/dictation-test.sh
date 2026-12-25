#!/bin/bash

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT
export HOME="$test_tmp/home" XDG_CONFIG_HOME="$test_tmp/config" ANARCHY_PATH="$ROOT"
export DICTATION_LOG="$test_tmp/calls" DICTATION_INSTALLED="voxtype"
mkdir -p "$test_tmp/bin" "$XDG_CONFIG_HOME/anarchy/defaults"
export PATH="$test_tmp/bin:$ROOT/bin:$PATH"
config="$XDG_CONFIG_HOME/anarchy/defaults/dictation"

cat > "$test_tmp/bin/anarchy-cmd-present" <<'SH'
#!/bin/bash
case "$1" in
  anarchy-dictation-*|anarchy-install-dictation-*) command -v "$1" >/dev/null ;;
  *) [[ " $DICTATION_INSTALLED " == *" $1 "* ]] ;;
esac
SH
cat > "$test_tmp/bin/anarchy-cmd-missing" <<'SH'
#!/bin/bash
! anarchy-cmd-present "$1"
SH
cat > "$test_tmp/bin/anarchy-launch-floating-terminal-with-presentation" <<'SH'
#!/bin/bash
printf '%s\n' "$*" > "$DICTATION_INSTALL_LOG"
SH
export DICTATION_INSTALL_LOG="$test_tmp/install"
for backend in voxtype; do
  cat > "$test_tmp/bin/$backend" <<'SH'
#!/bin/bash
printf '%s %s\n' "${0##*/}" "$*" >> "$DICTATION_LOG"
if [[ $1 == "status" ]]; then
  if [[ -e $DICTATION_LOG.started ]]; then echo idle;
  elif [[ -n ${VOXTYPE_STATUS:-} ]]; then echo "$VOXTYPE_STATUS";
  else echo idle; fi
  exit 0
fi
if [[ -n ${FAIL_SETUP_STEP:-} && $* == "$FAIL_SETUP_STEP" ]]; then exit 7; fi
exit "${DICTATION_EXIT:-0}"
SH
done
for command in anarchy-pkg-add anarchy-notification-send hyprctl anarchy-restart-hyprctl anarchy-restart-shell; do
  cat > "$test_tmp/bin/$command" <<'SH'
#!/bin/bash
printf '%s %s\n' "${0##*/}" "$*" >> "$DICTATION_LOG"
exit "${SETUP_EXIT:-0}"
SH
done
cat > "$test_tmp/bin/systemctl" <<'SH'
#!/bin/bash
printf '%s %s\n' "${0##*/}" "$*" >> "$DICTATION_LOG"
if [[ $* == *"voxtype.service"* ]]; then : > "$DICTATION_LOG.started"; fi
exit "${SERVICE_EXIT:-0}"
SH
cat > "$test_tmp/bin/gum" <<'SH'
#!/bin/bash
exit "${CONFIRM_EXIT:-0}"
SH
cat > "$test_tmp/bin/bash" <<'SH'
#!/bin/bash
if [[ $1 == "/usr/share/superwhisper/setup-user" ]]; then
  printf '%s\n' setup-user >> "$DICTATION_LOG"
  exit "${SETUP_EXIT:-0}"
else
  exec /bin/bash "$@"
fi
SH
chmod +x "$test_tmp/bin/"*

anarchy-dictation start ||
  fail "an unconfigured backend falls back to the preinstalled voxtype" "$(cat "$test_tmp/error" 2>/dev/null)"
[[ $(cat "$DICTATION_LOG") == $'voxtype status\nvoxtype record start' ]] ||
  fail "the fallback backend dispatches recording" "$(cat "$DICTATION_LOG")"
pass "dictation falls back to voxtype when nothing is selected"
anarchy-default-dictation voxtype
[[ ! -e $DICTATION_INSTALL_LOG ]] || fail "Voxtype is selected without a catalog installer" "$(cat "$DICTATION_INSTALL_LOG")"
[[ $(cat "$config") == "voxtype" ]] || fail "Voxtype ships in the base image and is selected directly"
rm -f "$config"
if anarchy-default-dictation future-backend > "$test_tmp/output" 2>&1; then fail "a backend with no installer must fail"; fi
[[ ! -e $config ]] || fail "Defaults does not select before setup succeeds"
if anarchy-default-dictation unknown > "$test_tmp/output" 2>&1; then fail "missing installer must fail"; fi
if anarchy-default-dictation '../invalid' > "$test_tmp/output" 2>&1; then fail "invalid backend must fail"; fi
pass "Defaults delegates setup without prematurely selecting a backend"

printf '%s\n' voxtype > "$config"
[[ $(anarchy-default-dictation) == "voxtype" ]] || fail "configured backend is readable"
: > "$DICTATION_LOG"
for action in start stop toggle; do anarchy dictation "$action"; done
expected=$'voxtype status\nvoxtype record start\nvoxtype status\nvoxtype record stop\nvoxtype status\nvoxtype record toggle'
[[ $(cat "$DICTATION_LOG") == "$expected" ]] || fail "the Voxtype adapter dispatches recording"
[[ ! -e $XDG_CONFIG_HOME/voxtype/config.toml ]] ||
  fail "the Voxtype adapter installs no per-user config" "$XDG_CONFIG_HOME/voxtype/config.toml"
pass "the built-in adapter implements start stop and toggle"

rm -f "$DICTATION_LOG.started"
: > "$DICTATION_LOG"
VOXTYPE_STATUS=stopped anarchy-dictation toggle ||
  fail "a stopped daemon is started before toggling" "$(cat "$DICTATION_LOG")"
expected=$'voxtype status\nsystemctl --user start voxtype.service\nvoxtype status\nvoxtype record toggle'
[[ $(cat "$DICTATION_LOG") == "$expected" ]] ||
  fail "toggle lazy-starts a stopped daemon" "$(cat "$DICTATION_LOG")"
rm -f "$DICTATION_LOG.started"
: > "$DICTATION_LOG"
if SERVICE_EXIT=1 VOXTYPE_STATUS=stopped anarchy-dictation toggle 2>/dev/null; then
  fail "a daemon that will not start must fail the toggle"
fi
grep -q "anarchy-notification-send Dictation unavailable" "$DICTATION_LOG" ||
  fail "a failed daemon start is notified, not silent" "$(cat "$DICTATION_LOG")"
pass "toggle lazy-starts a stopped daemon and reports failure honestly"


cat > "$test_tmp/bin/anarchy-dictation-future-backend" <<'SH'
#!/bin/bash
[[ ! -e /proc/$$/fd/9 ]] || exit 90
printf '%s\n' "$1" >> "$DICTATION_LOG"
exit "${DICTATION_EXIT:-0}"
SH
chmod +x "$test_tmp/bin/anarchy-dictation-future-backend"
cat > "$test_tmp/bin/anarchy-install-dictation-future-backend" <<'SH'
#!/bin/bash
exit 0
SH
chmod +x "$test_tmp/bin/anarchy-install-dictation-future-backend"
anarchy-default-dictation future-backend
[[ $(cat "$DICTATION_INSTALL_LOG") == "anarchy-install-dictation-future-backend" ]] || fail "third backend installer requires no selector changes"
printf '%s\n' future-backend > "$config"
: > "$DICTATION_LOG"
for action in start stop toggle; do anarchy-dictation "$action"; done
[[ $(cat "$DICTATION_LOG") == $'start\nstop\ntoggle' ]] || fail "third backend requires no dispatcher changes"
result=0
DICTATION_EXIT=7 anarchy-dictation start || result=$?
(( result == 7 )) || fail "backend failures propagate"
printf '%s\n' removed-backend > "$config"
if anarchy-dictation start 2> "$test_tmp/error"; then fail "missing adapter must fail"; fi
printf '%s\n' '../invalid' > "$config"
if anarchy-dictation start 2> "$test_tmp/error"; then fail "invalid backend must fail"; fi
pass "external adapters follow the same protocol and errors propagate"

printf '%s\n' voxtype > "$config"
: > "$DICTATION_LOG"
if DICTATION_EXIT=7 anarchy-dictation-use future-backend > "$test_tmp/output" 2>&1; then fail "failed stop must prevent switching"; fi
[[ $(cat "$config") == "voxtype" ]] || fail "failed stop preserves selection"
anarchy-dictation-use future-backend
[[ $(cat "$DICTATION_LOG") == $'voxtype status\nvoxtype record stop\nvoxtype status\nvoxtype record stop\nensure\nsystemctl --user mask --now voxtype.service\nanarchy-restart-hyprctl ' ]] || fail "switch stops the previous backend, ensures both sides and reloads Hyprland" "$(cat "$DICTATION_LOG")"
[[ $(cat "$config") == "future-backend" ]] || fail "successful stop permits switching"
: > "$DICTATION_LOG"
anarchy-dictation-use future-backend
[[ ! -s $DICTATION_LOG ]] || fail "reselecting does not interrupt recording"
printf '%s\n' voxtype > "$config"
VOXTYPE_STATUS=stopped anarchy-dictation-use future-backend
[[ $(cat "$config") == "future-backend" ]] || fail "a stopped Voxtype daemon permits switching"
anarchy-dictation-use voxtype
[[ $(cat "$config") == "voxtype" ]] || fail "a stopped adapter permits switching"
printf '%s\n' removed-backend > "$config"
anarchy-dictation-use voxtype
[[ $(cat "$config") == "voxtype" ]] || fail "a removed adapter permits recovery"
pass "switching stops recordings, preserves failed stops, and recovers unavailable providers"

# Readers may run throughout a switch, but must never observe a truncated file.
(
  for ((i = 0; i < 200; i++)); do
    selection=$(cat "$config")
    [[ $selection == "voxtype" || $selection == "future-backend" ]] || exit 1
  done
) &
reader=$!
for ((i = 0; i < 20; i++)); do
  anarchy-dictation-use voxtype
  anarchy-dictation-use future-backend
done
wait "$reader" || fail "concurrent readers always see a complete selection"
printf '%s\n' voxtype > "$config"
pass "selection updates are atomic for concurrent readers"

mkdir -p "$XDG_CONFIG_HOME/anarchy/defaults"
printf 'XKBLAYOUT=us\n' > "$XDG_CONFIG_HOME/anarchy/keyboard-layouts"
rm -f "$config"
lua - <<'LUA' || fail "dictation shortcuts require a selection without limiting backend names"
local root = os.getenv("ROOT")
local cfg = os.getenv("XDG_CONFIG_HOME") .. "/anarchy/defaults/dictation"
package.path = root .. "/?.lua;" .. package.path
local selected, installed, bindings = nil, true, {}
local function set_selected(value)
  selected = value
  if value then
    local f = assert(io.open(cfg, "w"))
    f:write(value .. "\n")
    f:close()
  else
    os.remove(cfg)
  end
end
o = {
  tiny = function() return false end,
  cmd_missing = function(command)
    if selected == nil and command == "voxtype" then
      return not installed
    end
    assert(command == selected)
    return not installed
  end,
  bind = function(...) table.insert(bindings, {...}) end,
  bind_hold = function(keys, _, press, _, release)
    table.insert(bindings, { keys, false, press })
    table.insert(bindings, { keys, false, release })
  end,
}
installed = false
dofile(root .. "/default/hypr/bindings/dictation.lua")
assert(#bindings == 0, "unconfigured dictation without voxtype leaves application keys available")
installed = true
dofile(root .. "/default/hypr/bindings/dictation.lua")
assert(#bindings == 3, "the voxtype fallback binds the dictation keys when nothing is selected")
assert(o.dictation_installed(), "the voxtype fallback counts as installed")
bindings = {}
set_selected("some-backend")
dofile(root .. "/default/hypr/bindings/dictation.lua")
local function binds(keys, command)
  for _, binding in ipairs(bindings) do
    if binding[1] == keys and binding[3] == command then return true end
  end
end
assert(#bindings == 3, "any installed backend receives Alt + Space and Right Alt, and nothing else")
assert(binds("ALT + SPACE", "anarchy-dictation toggle"), "Alt + Space toggles dictation")
assert(binds("ALT + Alt_R", "anarchy-dictation start") and binds("ALT + Alt_R", "anarchy-dictation stop"),
  "Right Alt starts dictation on press and stops it on release")
assert(o.dictation_installed(), "personal dictation keys see the installed backend")
bindings, installed = {}, false
dofile(root .. "/default/hypr/bindings/dictation.lua")
assert(#bindings == 0, "a selected backend that is not installed leaves application keys available")
assert(not o.dictation_installed(), "personal dictation keys release their keys once the backend is gone")
LUA
pass "Alt + Space toggles dictation and Right Alt records while held, once a backend is installed"

# Hyprland resolves binds against the first layout, so Right Alt is Alt_R when
# US leads and ISO_Level3_Shift when an AltGr layout does. Where any layout
# types with AltGr, Right Alt records only once held alone, so AltGr + 2 still
# types @. Prints each push-to-talk key, and "hold" when it waits like that.
printf 'some-backend\n' > "$config"
push_to_talk() {
  printf 'XKBLAYOUT=%s\nXKBVARIANT=%s\n' "$1" "${2:-}" > "$XDG_CONFIG_HOME/anarchy/keyboard-layouts"
  lua - <<'LUA'
local root = os.getenv("ROOT")
package.path = root .. "/?.lua;" .. package.path
o = {
  tiny = function() return false end,
  cmd_missing = function() return false end,
  bind = function() end,
  bind_hold = function(keys, _, _, _, _, options)
    local alone = options.long_press and options.non_consuming
    print(keys .. (alone and " hold" or ""))
  end,
}
dofile(root .. "/default/hypr/bindings/dictation.lua")
LUA
}
[[ $(push_to_talk us) == "ALT + Alt_R" ]] || fail "US keeps the instant Right Alt hold" "$(push_to_talk us)"
[[ $(push_to_talk dk) == $'ALT + Alt_R hold\nISO_Level3_Shift hold' ]] || fail "a leading AltGr layout holds AltGr alone to dictate" "$(push_to_talk dk)"
[[ $(push_to_talk us,se) == $'ALT + Alt_R hold\nISO_Level3_Shift hold' ]] || fail "AltGr behind US keeps typing @" "$(push_to_talk us,se)"
[[ $(push_to_talk us intl) == $'ALT + Alt_R hold\nISO_Level3_Shift hold' ]] || fail "US International keeps AltGr for typing" "$(push_to_talk us intl)"
mkdir -p "$XDG_CONFIG_HOME/fcitx5"
printf '[Groups/0/Items/0]\nName=keyboard-us\n[Groups/0/Items/1]\nName=keyboard-se\n' > "$XDG_CONFIG_HOME/fcitx5/profile"
[[ $(push_to_talk us) == $'ALT + Alt_R hold\nISO_Level3_Shift hold' ]] || fail "Fcitx Swedish keeps AltGr for typing" "$(push_to_talk us)"
rm -r "$XDG_CONFIG_HOME/fcitx5" "$XDG_CONFIG_HOME/anarchy/keyboard-layouts"
pass "Right Alt records at once on US and once held alone where it is AltGr"

# Fresh installs preselect voxtype so the dictation keys work out of the box.
[[ $(<"$ROOT/config/anarchy/defaults/dictation") == "voxtype" ]] || fail "fresh installs preselect voxtype dictation"
pass "fresh users start with voxtype selected as the dictation backend"

lua - <<'LUA' || fail "desktop integration follows the selected backend without personal Hyprland config"
local root = os.getenv("ROOT")
package.path = root .. "/?.lua;" .. package.path
package.loaded["default.hypr.paths"] = { config_home = "/config" }
local selected, available, loaded = "voxtype", true, {}
local missing = false
o = { tiny = function() return false end, cmd_missing = function() return missing end }
local real_open, real_dofile = io.open, dofile
io.open = function(path)
  if path == "/config/anarchy/defaults/dictation" then
    if selected then return { read = function() return selected end, close = function() end } end
    return nil
  end
  assert(path == "/config/" .. (selected or "voxtype") .. "/shortcuts.lua")
  if available then return { close = function() end } end
end
dofile = function(path) table.insert(loaded, path) end
local function load_backend()
  package.loaded["default.hypr.dictation-backend"] = nil
  require("default.hypr.dictation-backend")
end
load_backend()
assert(loaded[1] == "/config/voxtype/shortcuts.lua")
selected, available = "no-bridge-backend", false
load_backend()
assert(#loaded == 1, "a backend with no integration should need no config")
selected, available = "future-backend", true
load_backend()
assert(loaded[2] == "/config/future-backend/shortcuts.lua", "integration must not be limited to named providers")
missing = true
load_backend()
assert(#loaded == 2, "an uninstalled backend must not load a stale bridge")
missing = false
dofile = function() error("broken generated bridge") end
load_backend()
assert(#loaded == 2, "a broken bridge must not abort the desktop configuration")
dofile = function(path) table.insert(loaded, path) end
selected = "../../outside"
load_backend()
assert(#loaded == 2, "a backend must not escape the config directory")
selected = nil
load_backend()
assert(loaded[3] == "/config/voxtype/shortcuts.lua", "an unselected backend falls back to the voxtype integration")
io.open, dofile = real_open, real_dofile
LUA
pass "desktop integration follows the selected backend without personal Hyprland config"
