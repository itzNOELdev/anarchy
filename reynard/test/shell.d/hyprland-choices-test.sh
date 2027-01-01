#!/bin/bash

# What reynard option, shortcut, login-item and window-rule keep, and how
# default/hypr/choices.lua applies it, against a pretend Hyprland.

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

require_command lua
require_command jq

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

export HOME="$tmpdir/home" XDG_RUNTIME_DIR="$tmpdir" FAKE="$tmpdir/fake"
unset XDG_CONFIG_HOME
mkdir -p "$HOME/.config/hypr" "$tmpdir/bin" "$FAKE"
export PATH="$tmpdir/bin:$ROOT/bin:$PATH"
saved="$HOME/.config/reynard/hyprland.json"

cat >"$tmpdir/bin/hyprctl" <<'SH'
#!/bin/bash
case "$*" in
  "-j getoption general:gaps_in") echo '{"css": "5 5 5 5"}' ;;
  "-j getoption input:natural_scroll") echo '{"bool": false}' ;;
  "-j getoption input:kb_options") echo '{"str": ""}' ;;
  "-j getoption "*) echo "no such option" ;;
  "-j binds") cat "$FAKE/binds" 2>/dev/null || echo '[]' ;;
  configerrors) cat "$FAKE/errors" 2>/dev/null || true ;;
  reload) [[ ! -e $FAKE/reject ]] || echo "bad value" >"$FAKE/errors" ;;
esac
SH
chmod +x "$tmpdir/bin/hyprctl"

expect() {
  [[ $1 == "$2" ]] || fail "$3" "expected: $2"$'\n'"got: $1"
  pass "$3"
}

# Kinds follow what the option holds, a false one included.
reynard-option set general:gaps_in 4 input:natural_scroll on input:kb_options "compose:ralt,caps:none" >/dev/null
expect "$(jq -c .options "$saved")" '{"general:gaps_in":4,"input:natural_scroll":true,"input:kb_options":"compose:ralt,caps:none"}' "options keep their kinds"
if reynard-option set general:gaps_in many 2>/dev/null || reynard-option set no:such 1 2>/dev/null || reynard-option set input:kb_layout de 2>/dev/null; then
  fail "a wrong value or name is refused"
fi
expect "$(jq -c '.options | length' "$saved")" 3 "a wrong value or name changes nothing"

# The user's own file wins, and is named; a mention in a comment isn't one.
echo '-- gaps_in = 9' >"$HOME/.config/hypr/input.lua"
reynard-option set general:gaps_in 4 2>"$tmpdir/said" || fail "a comment doesn't count as the user's own setting" "$(<"$tmpdir/said")"
echo 'hl.config({ general = { gaps_in = 5 } })' >"$HOME/.config/hypr/looknfeel.lua"
if reynard-option set general:gaps_in 6 2>"$tmpdir/said"; then
  fail "a file of the user's own that wins is told of"
fi
[[ $(<"$tmpdir/said") == *"~/.config/hypr/looknfeel.lua"* ]] || fail "the file that wins is named" "$(<"$tmpdir/said")"
expect "$(reynard-option list --json | jq -r '.[] | select(.name == "general:gaps_in").decidedBy')" "$HOME/.config/hypr/looknfeel.lua" "the list names the file that wins"

# What Hyprland rejects isn't kept.
before=$(<"$saved")
touch "$FAKE/reject"
if reynard-login-item add bad 2>/dev/null; then
  fail "a change Hyprland rejects fails"
fi
rm "$FAKE/reject" "$FAKE/errors"
expect "$(<"$saved")" "$before" "a change Hyprland rejects is taken back"

# One entry for each set of keys, however they are typed.
reynard-shortcut off "super shift + e"
reynard-shortcut add "shift + super + e" launch foot.desktop Terminal
reynard-shortcut add "SUPER + SHIFT + E" command 'say "hi"'
expect "$(reynard-shortcut list --json | jq -c '[(.own | length), .own[0].keys, .own[0].value, .off]')" '[1,"SUPER + SHIFT + E","say \"hi\"",[]]' "keys have one shortcut each"
if reynard-shortcut add E command x 2>/dev/null || reynard-shortcut add "SHIFT + code:20" command x 2>/dev/null; then
  fail "a key that types is refused on its own"
fi
echo '[{"modmask": 64, "key": "k", "keycode": 0, "submap": "", "description": "Mine"}]' >"$FAKE/binds"
if reynard-shortcut off "SUPER + K" 2>/dev/null; then
  fail "keys a file of the user's own still has are told of"
fi
pass "keys a file of the user's own still has are told of"
reynard-shortcut on "SUPER + K"

reynard-window-rule add class='^(mpv)$' float width=800 height=600
reynard-window-rule add title='A "quoted" é' workspace=3
if reynard-window-rule add float 2>/dev/null || reynard-window-rule add class=x workspace=11 2>/dev/null || reynard-window-rule remove 3 2>/dev/null; then
  fail "a rule for no window, a workspace there isn't and a rule there isn't are refused"
fi
reynard-login-item add "syncthing serve" Syncthing
pass "rules are checked before they are kept"

cat >"$tmpdir/fake.lua" <<'LUA'
package.path = os.getenv("ROOT") .. "/?.lua;" .. package.path
calls, rules, handlers, focused, connected = {}, {}, {}, "DP-1", { ["DP-1"] = "Dell", ["DP-2"] = "LG" }
local function note(name) return function(...) calls[#calls + 1] = { name, ... } end end
hl = {
  config = note("config"), unbind = note("unbind"), gesture = note("gesture"),
  on = function(event, handler) handlers[event] = handler end,
  get_active_monitor = function() return focused and { name = focused } end,
  get_monitor = function(name) return connected[name] and { name = name } end,
  window_rule = function(rule)
    local known = rules[rule.name] or {}
    for key, value in pairs(rule) do known[key] = value end
    rules[rule.name] = known
  end,
}
o = {
  rebind = note("rebind"), launch_on_start = note("start"), window = note("window"),
  workspaces = {
    identities = function() return connected end,
    workspace_id = function(monitor, slot) return (monitor.name == "DP-2" and 10 or 0) + slot end,
  },
}
function called(name)
  local out = {}
  for _, call in ipairs(calls) do if call[1] == name then out[#out + 1] = call end end
  return out
end
function check(ok, message) if not ok then error(message, 2) end end
function on(title)
  local found = {}
  for _, rule in pairs(rules) do if rule.enabled and rule.match.title == title then found[#found + 1] = rule.workspace end end
  return table.concat(found, " ")
end
choices = require("default.hypr.choices")
choices.apply()
LUA

run_lua() {
  ROOT="$ROOT" REYNARD_PATH="$ROOT" lua -e "dofile('$tmpdir/fake.lua')" - <<<"$1" || fail "$2"
  pass "$2"
}

run_lua '
local config = called("config")[1][2]
check(config.general.gaps_in == 6 and config.input.natural_scroll == true and config.input.kb_options == "compose:ralt,caps:none", "options")
check(called("rebind")[1][2] == "SUPER + SHIFT + E" and called("rebind")[1][4] == "say \"hi\"", "shortcut")
check(called("start")[1][2] == "syncthing serve", "login item")
check(#called("window") == 1 and called("window")[1][3].size[1] == 800 and called("window")[1][3].float, "rule")
choices.report()
' "every kind of choice reaches Hyprland"

# The number the user sees: on the display in use, or the one the rule names,
# and every rule exists before the user's own files load.
run_lua '
local made = 0
for _ in pairs(rules) do made = made + 1 end
handlers["config.reloaded"]()
check(on("A \"quoted\" é") == "3", "first display: " .. on("A \"quoted\" é"))
handlers["monitor.focused"]({ name = "DP-2" })
check(on("A \"quoted\" é") == "13", "second display: " .. on("A \"quoted\" é"))
for _ in pairs(rules) do made = made - 1 end
check(made == 0, "a rule was made late")
' "a rule's workspace is the number seen on the display in use"

jq '.windowRules[1].display = "LG"' "$saved" >"$tmpdir/new" && cp "$tmpdir/new" "$saved"
run_lua '
handlers["config.reloaded"]()
check(on("A \"quoted\" é") == "13", "named display: " .. on("A \"quoted\" é"))
check(rules["reynard-choice-2-13"].monitor == "DP-2", "opens there when the workspace is new")
connected["DP-2"] = nil
handlers["monitor.removed"]()
check(on("A \"quoted\" é") == "3", "without it: " .. on("A \"quoted\" é"))
' "a rule's workspace is on the display it names while that is connected"

# A mistake made by hand costs only itself, and is told of.
jq '.shortcuts += [{"keys": "SUPER + X", "kind": "lua", "value": "x"}]' "$saved" >"$tmpdir/new" && cp "$tmpdir/new" "$saved"
run_lua '
check(#called("rebind") == 1 and #called("start") == 1, "the others apply")
check(not pcall(choices.report), "told of")
' "one mistake leaves the other choices alone"

echo '{"options": {' >"$saved"
run_lua 'check(#calls == 0 and not pcall(choices.report), "told of")' "a file that isn't JSON is told of"
if reynard-login-item add x 2>/dev/null; then
  fail "a file that isn't JSON is left alone"
fi
expect "$(<"$saved")" '{"options": {' "a file that isn't JSON is left alone"
