#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_command lua

HOME="$(mktemp -d)" ANARCHY_PATH="$ROOT" lua - <<'LUA' || fail "hold bindings pair each release with its press"
package.path = os.getenv("ANARCHY_PATH") .. "/?.lua;" .. package.path

local binds, ran = {}, {}
local key_listener
hl = setmetatable({
  on = function(event, fn)
    if event == "input.keyboard.key" then key_listener = fn end
  end,
  dsp = setmetatable({}, {
    __index = function(_, name)
      return function(arg) return { dsp = name, arg = arg } end
    end,
  }),
  bind = function(keys, dispatcher, opts)
    table.insert(binds, { keys = keys, dispatcher = dispatcher, opts = opts })
  end,
  exec_cmd = function(command) table.insert(ran, command) end,
  dispatch = function(dispatcher) table.insert(ran, dispatcher.dsp .. " " .. dispatcher.arg) end,
}, {
  __index = function()
    return function() return {} end
  end,
})

require("default.hypr.helpers")

local function ran_since(fn)
  local before = #ran
  fn()
  return table.concat({ table.unpack(ran, before + 1) }, "\n")
end

local options = { locked = true }
o.bind_hold("SUPER + X", "Start", "start-cmd", "Stop", "stop-cmd", options)
local press, release = binds[1], binds[2]
assert(press.keys == "SUPER + X" and release.keys == "SUPER + X", "both halves bind the same keys")
assert(press.opts.description == "Start" and release.opts.description == "Stop", "each half keeps its description")
assert(not press.opts.release and not press.opts.transparent, "the press half is an ordinary bind")
assert(release.opts.release and release.opts.transparent and release.opts.ignore_mods,
  "the release half survives keys typed and modifiers changed during the hold")
assert(release.opts.non_consuming, "the release half leaves the key to apps when its press did not run")
assert(press.opts.locked and release.opts.locked, "caller options apply to both halves")
assert(options.release == nil and options.description == nil, "caller options are not modified")
assert(o.bind_commands[press.dispatcher] == "start-cmd" and o.bind_commands[release.dispatcher] == "stop-cmd",
  "the keybindings menu can run each half")

assert(ran_since(release.dispatcher) == "", "a release without its press does nothing")
assert(ran_since(press.dispatcher) == "start-cmd", "the press runs its command")
assert(ran_since(release.dispatcher) == "stop-cmd", "the release ends what the press started")
assert(ran_since(release.dispatcher) == "", "a release runs once per press")

o.bind_hold("SUPER + R", "Start", "start-cmd", "Stop", "stop-cmd",
  { repeating = true, long_press = true, click = true, drag = true, locked = true })
local repeat_release, repeat_press = table.remove(binds), table.remove(binds)
assert(repeat_press.opts.repeating, "the press half keeps its options")
for _, key in ipairs({ "repeating", "long_press", "click", "drag" }) do
  assert(repeat_release.opts[key] == nil, "the release half drops " .. key)
end
assert(repeat_release.opts.locked, "the release half keeps other options")

o.bind_hold("SUPER + Z", "Start", hl.dsp.exec_cmd("start-dsp"), "Stop", function() table.insert(ran, "stop-fn") end)
assert(ran_since(binds[3].dispatcher) == "exec_cmd start-dsp", "dispatchers are dispatched")
assert(ran_since(binds[4].dispatcher) == "stop-fn", "functions are called")
assert(ran_since(binds[2].dispatcher) == "", "each hold binding tracks its own press")

o.bind_coalesced("XF86PowerOff", "Power menu", { menu = "system" })
local power = binds[#binds]
assert(key_listener, "the coalescing bind listens for key events")
key_listener(124, 1000, 1)
assert(ran_since(power.dispatcher) == "global anarchy:menu.system", "the first power press toggles the menu")
key_listener(124, 1010, 1)
assert(ran_since(power.dispatcher) == "", "a second power button in the same press does not toggle again")
key_listener(124, 1200, 1)
assert(ran_since(power.dispatcher) == "global anarchy:menu.system", "a later power press toggles again")

local timers = {}
hl.timer = function(fn) table.insert(timers, fn) end
local function settle()
  local due = timers
  timers = {}
  for _, fn in ipairs(due) do fn() end
end
o.bind_taps("F9", "Taps", "once-cmd", "twice-cmd")
local tap_press, tap_release = binds[#binds - 1], binds[#binds]
local function tap() tap_press.dispatcher() tap_release.dispatcher() end
assert(ran_since(tap) == "" and ran_since(settle) == "once-cmd", "a single tap runs once no second follows")
assert(ran_since(function() tap() tap() settle() end) == "twice-cmd", "two quick taps run only the second action")
assert(ran_since(function() tap() settle() tap() settle() end) == "once-cmd\nonce-cmd", "two slow taps are two single ones")
assert(ran_since(function() tap() tap_press.dispatcher() settle() end) == "", "a second press already ends the wait")
LUA
pass "hold bindings pair each release with its press"

# Hyprland runs the config in a fresh Lua state on every reload, so a press from
# before the reload is forgotten. Each lua run below stands in for one config load.
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/home" "$scratch/runtime/hypr/test-instance"
hold_load() {
  HOME="$scratch/home" ANARCHY_PATH="$ROOT" XDG_RUNTIME_DIR="$scratch/runtime" HYPRLAND_INSTANCE_SIGNATURE=test-instance \
    PRESS="${1:-}" lua - <<'LUA'
package.path = os.getenv("ANARCHY_PATH") .. "/?.lua;" .. package.path
local binds = {}
hl = setmetatable({
  bind = function(keys, dispatcher, opts) table.insert(binds, dispatcher) end,
  exec_cmd = function(command) print(command) end,
}, { __index = function() return function() return {} end end })
require("default.hypr.helpers")
o.bind_hold("ALT + Alt_R", "Start", "start-cmd", "Stop", "stop-cmd")
if os.getenv("PRESS") == "press" then binds[1]() end
LUA
}

[[ $(hold_load press) == "start-cmd" ]] || fail "a hold starts on its press"
[[ $(hold_load) == "stop-cmd" ]] || fail "a reload during a hold ends it, since the new config never saw the press"
[[ -z $(hold_load) ]] || fail "a hold cut off by a reload ends only once"
pass "a reload during a hold ends the hold"
