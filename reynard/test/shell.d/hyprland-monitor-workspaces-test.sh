#!/bin/bash

# Every monitor has workspaces 1-10 of its own, in a block of ten Hyprland ids
# owned by the physical monitor. Runs default/hypr/monitor-workspaces.lua against
# a small model of Hyprland's workspace handling.

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

require_command lua

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

cat >"$tmpdir/fake.lua" <<'LUA'
-- Monitors, workspaces and windows, with the parts of Hyprland's behaviour the
-- module leans on: workspaces are created on the focused monitor, moving a
-- visible workspace away leaves its monitor on another one or a fresh number,
-- focusing a workspace visible elsewhere on the current monitor swaps the two,
-- and an empty workspace nobody shows goes away.
package.path = os.getenv("ROOT") .. "/?.lua;" .. package.path

-- Neighbours map a monitor to the one in each direction, l, r, u or d.
world = { monitors = {}, workspaces = {}, windows = {}, neighbours = {}, focused = nil, active_window = nil, swaps = 0, handlers = {}, timers = {}, calls = 0 }

o = {
  bind_expressions = {},
  shell_quote = function(value) return "'" .. value .. "'" end,
}

local monitor_object, workspace_object

function monitor_named(name)
  for _, monitor in ipairs(world.monitors) do
    if monitor.name == name then return monitor end
  end
end

local function workspace_numbered(id)
  for _, workspace in ipairs(world.workspaces) do
    if workspace.id == id then return workspace end
  end
end

local function create(id, monitor)
  local workspace = { id = id, monitor = monitor }
  world.workspaces[#world.workspaces + 1] = workspace
  return workspace
end

local function activate(workspace)
  local monitor = monitor_named(workspace.monitor)
  assert(monitor, "Workspace has no monitor")
  monitor.active = workspace.id
end

local function windows_on(id)
  local count = 0
  for _, window in pairs(world.windows) do
    if window.workspace == id then count = count + 1 end
  end
  return count
end

local function cleanup()
  local kept = {}
  for _, workspace in ipairs(world.workspaces) do
    local monitor = monitor_named(workspace.monitor)
    if windows_on(workspace.id) > 0 or (monitor and monitor.active == workspace.id) then
      kept[#kept + 1] = workspace
    end
  end
  local gone = #kept < #world.workspaces
  world.workspaces = kept
  if gone and world.handlers["workspace.removed"] then world.handlers["workspace.removed"]() end
end

local function lowest_free()
  local id = 1
  while workspace_numbered(id) do id = id + 1 end
  return id
end

local function move_workspace(workspace, target)
  local old = monitor_named(workspace.monitor)
  if old and old.active == workspace.id then
    local fallback
    for _, other in ipairs(world.workspaces) do
      if other.monitor == old.name and other.id ~= workspace.id then fallback = other break end
    end
    fallback = fallback or create(lowest_free(), old.name)
    old.active = fallback.id
    if world.focused == old.name then
      target.active = workspace.id
      world.focused = target.name
    end
  end
  workspace.monitor = target.name
  if world.handlers["workspace.move_to_monitor"] then world.handlers["workspace.move_to_monitor"]() end
end

function workspace_object(workspace)
  if not workspace then return nil end
  return setmetatable({}, { __index = function(_, key)
    if key == "id" then return workspace.id end
    if key == "name" then return tostring(workspace.id) end
    if key == "special" then return false end
    if key == "windows" then return windows_on(workspace.id) end
    if key == "monitor" then return monitor_object(monitor_named(workspace.monitor)) end
  end })
end

function monitor_object(monitor)
  if not monitor then return nil end
  return setmetatable({
    set_workspace = function(_, given)
      world.calls = world.calls + 1
      -- As Hyprland has it: a workspace or a number, and no table that names one.
      local id = type(given) == "table" and given.id or tonumber(given)
      local workspace = workspace_numbered(assert(id, "expected a workspace object or selector"))
      if workspace and workspace.monitor == monitor.name then
        monitor.active = workspace.id
        world.focused = monitor.name
      end
    end,
  }, { __index = function(_, key)
    if key == "focused" then return world.focused == monitor.name end
    if key == "active_workspace" then return workspace_object(workspace_numbered(monitor.active)) end
    if key == "is_mirror" then return false end
    return monitor[key]
  end })
end

local function resolve(id)
  local workspace = workspace_numbered(id)
  return workspace or create(id, world.focused)
end

hl = {
  on = function(name, handler)
    local before = world.handlers[name]
    world.handlers[name] = before and function(...) before(...) handler(...) end or handler
  end,
  dispatch = function(dispatcher)
    world.calls = world.calls + 1
    return dispatcher()
  end,
  timer = function(callback) world.timers[#world.timers + 1] = callback end,
  get_monitors = function()
    local list = {}
    for _, monitor in ipairs(world.monitors) do list[#list + 1] = monitor_object(monitor) end
    table.sort(list, function(left, right) return left.id < right.id end)
    return list
  end,
  get_monitor = function(selector)
    local neighbours = world.neighbours[world.focused] or {}
    if selector:match("^[lrud]$") then return monitor_object(monitor_named(neighbours[selector])) end
    return monitor_object(monitor_named(selector))
  end,
  get_active_monitor = function() return monitor_object(monitor_named(world.focused)) end,
  get_active_workspace = function() return workspace_object(workspace_numbered(monitor_named(world.focused).active)) end,
  get_workspace = function(id) return workspace_object(workspace_numbered(tonumber(id))) end,
  get_workspaces = function()
    local list = {}
    for _, workspace in ipairs(world.workspaces) do list[#list + 1] = workspace_object(workspace) end
    return list
  end,
  get_active_window = function()
    return world.active_window and { address = world.active_window } or nil
  end,
  get_window = function(selector)
    local address = selector:match("^address:(.+)$")
    return world.windows[address] and { address = address } or nil
  end,
  dsp = {
    focus = function(spec)
      return function()
        if spec.monitor then
          world.focused = spec.monitor
        elseif spec.window then
          local window = world.windows[spec.window:match("^address:(.+)$")]
          world.active_window = spec.window:match("^address:(.+)$")
          world.focused = workspace_numbered(window.workspace).monitor
        elseif spec.workspace then
          local workspace = resolve(tonumber(spec.workspace))
          if spec.on_current_monitor and workspace.monitor ~= world.focused then
            local away = monitor_named(workspace.monitor)
            if away.active == workspace.id then
              world.swaps = world.swaps + 1
              away.active, monitor_named(world.focused).active = monitor_named(world.focused).active, away.active
              workspace_numbered(away.active).monitor = away.name
            end
            workspace.monitor = world.focused
          end
          activate(workspace)
          world.focused = workspace.monitor
        end
        cleanup()
      end
    end,
    workspace = {
      move = function(spec)
        return function()
          local target = monitor_named(spec.monitor)
          if not target then error("Monitor not found") end
          local id = spec.workspace and tonumber(spec.workspace) or monitor_named(world.focused).active
          move_workspace(workspace_numbered(id), target)
          cleanup()
        end
      end,
      change_id = function(spec)
        return function()
          local workspace = workspace_numbered(tonumber(spec.workspace))
          local old = workspace.id
          workspace.id = spec.id
          for _, monitor in ipairs(world.monitors) do
            if monitor.active == old then monitor.active = spec.id end
          end
          for _, window in pairs(world.windows) do
            if window.workspace == old then window.workspace = spec.id end
          end
        end
      end,
    },
    window = {
      move = function(spec)
        return function()
          if spec.monitor then
            local target = monitor_named(spec.monitor)
            if not target then error("Invalid monitor / monitor doesn't exist") end
            world.windows[world.active_window].workspace = target.active
            world.focused = target.name
            cleanup()
            return
          end
          local workspace = resolve(tonumber(spec.workspace))
          world.windows[spec.window:match("^address:(.+)$")].workspace = workspace.id
          if spec.follow then
            activate(workspace)
            world.focused = workspace.monitor
          end
          cleanup()
        end
      end,
    },
  },
}

-- Run the callbacks hl.timer queued, as Hyprland's event loop does once the
-- handler that queued them has returned.
function fire_timers()
  local timers = world.timers
  world.timers = {}
  for _, callback in ipairs(timers) do callback() end
end

-- A fresh config load, as a reload or the next session gives.
function load_module()
  package.loaded["default.hypr.monitor-workspaces"] = nil
  world.handlers = {}
  return require("default.hypr.monitor-workspaces")
end

function plug(name, id, description, active)
  world.monitors[#world.monitors + 1] = { name = name, id = id, description = description, active = active }
  if not workspace_numbered(active) then create(active, name) end
end

function unplug(name)
  local kept = {}
  for _, monitor in ipairs(world.monitors) do
    if monitor.name ~= name then kept[#kept + 1] = monitor end
  end
  world.monitors = kept
  -- Hyprland moves the workspaces to a monitor that is still there.
  for _, workspace in ipairs(world.workspaces) do
    if workspace.monitor == name then workspace.monitor = world.monitors[1].name end
  end
  if world.focused == name then world.focused = world.monitors[1].name end
end

function window(address, id)
  if not workspace_numbered(id) then create(id, world.focused) end
  world.windows[address] = { workspace = id }
end

function on(id)
  local workspace = workspace_numbered(id)
  return workspace and workspace.monitor
end

function shows(name)
  return monitor_named(name).active
end

function state_file()
  local file = io.open(os.getenv("XDG_STATE_HOME") .. "/reynard/monitors/workspaces")
  local content = file and file:read("a") or ""
  if file then file:close() end
  return content
end

function check(condition, message)
  if not condition then error(message, 2) end
end
LUA

run_lua() {
  local state="$tmpdir/state-$1"
  mkdir -p "$state/reynard"
  ROOT="$ROOT" XDG_STATE_HOME="$state" lua -e "dofile('$tmpdir/fake.lua')" -e "$2"
}

# --- Which monitor owns which block -------------------------------------------

run_lua blocks '
plug("DP-1", 0, "LG ULTRAGEAR 111", 1)
plug("DP-2", 1, "XENEON EDGE 222", 2)
plug("eDP-1", 2, "Samsung Panel", 3)
world.focused = "DP-1"
local m = load_module()
world.handlers["hyprland.start"]()
check(m.workspace_id(hl.get_monitor("eDP-1"), 1) == 1, "the laptop panel owns the first block")
check(m.workspace_id(hl.get_monitor("DP-1"), 1) == 11, "the next monitor owns the second")
check(m.workspace_id(hl.get_monitor("DP-2"), 10) == 30, "the third monitor owns the third")
check(state_file():find("1\tDP-1\tLG ULTRAGEAR 111\n", 1, true), "the blocks are saved for the bar: " .. state_file())
' || fail "the laptop panel gets 1-10 and each other monitor the next free block"
pass "the laptop panel gets 1-10 and each other monitor the next free block"

run_lua blocks '
plug("DP-7", 0, "XENEON EDGE 222", 1)
world.focused = "DP-7"
local m = load_module()
world.handlers["hyprland.start"]()
check(m.workspace_id(hl.get_monitor("DP-7"), 1) == 1, "a lone monitor got " .. m.workspace_id(hl.get_monitor("DP-7"), 1))
check(shows("DP-7") == 1, "a monitor starts on its own first workspace, not on " .. shows("DP-7"))
check(state_file():find("2\t~eDP-1\tSamsung Panel\n", 1, true), "one that is away keeps a block of its own: " .. state_file())
' || fail "a lone monitor has 1-10 as a session starts, whatever was there before it"
pass "a lone monitor has 1-10 as a session starts, whatever was there before it"

run_lua ranks '
plug("DP-1", 0, "LG", 1)
plug("DP-2", 1, "XENEON", 2)
world.focused = "DP-1"
load_module()
world.handlers["hyprland.start"]()
-- The next time only the second is there, and the first comes late.
unplug("DP-1")
local traded = {}
o.workspace_sets_trade = function(left, right) table.insert(traded, left .. ">" .. right) end
local m = load_module()
world.handlers["hyprland.start"]()
check(m.workspace_id(hl.get_monitor("DP-2"), 3) == 3, "the one that is there has 1-10")
check(table.concat(traded, " ") == "0>10", "its layouts went along: " .. table.concat(traded, " "))
plug("DP-5", 2, "LG", 4)
world.handlers["monitor.added"]({ name = "DP-5" })
check(m.workspace_id(hl.get_monitor("DP-2"), 3) == 3, "one that stays plugged in kept its block")
check(m.workspace_id(hl.get_monitor("DP-5"), 3) == 13, "the late one got the next")
-- And none at all, until the second wakes up.
world.monitors, world.workspaces = {}, {}
m = load_module()
world.handlers["hyprland.start"]()
plug("DP-5", 0, "LG", 1)
world.focused = "DP-5"
world.handlers["monitor.added"]({ name = "DP-5" })
check(m.workspace_id(hl.get_monitor("DP-5"), 3) == 3, "the first to wake up has 1-10")
' || fail "the monitors that are there as a session starts get the first blocks, with their layouts"
pass "the monitors that are there as a session starts get the first blocks, with their layouts"

# --- The keys ------------------------------------------------------------------

run_lua keys '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
world.focused = "DP-1"
local m = load_module()
world.handlers["hyprland.start"]()

hl.dispatch(m.focus(3))
check(shows("DP-1") == 13 and on(13) == "DP-1" and shows("eDP-1") == 1, "Super + 3 opens the focused monitor'"'"'s third workspace")

window("0xa", 13)
world.active_window = "0xa"
hl.dispatch(m.move_window(4, false))
check(world.windows["0xa"].workspace == 14 and on(14) == "DP-1" and shows("DP-1") == 13, "a silent move stays behind")
hl.dispatch(m.move_window(5))
check(world.windows["0xa"].workspace == 15 and shows("DP-1") == 15, "a move follows the window")

hl.dispatch(m.focus(2, "eDP-1"))
check(shows("eDP-1") == 2 and world.focused == "eDP-1", "a named monitor goes to its own workspace")

check(o.bind_expressions[m.focus(3)] == "o.workspaces.focus(3)", "the menu can replay Super + 3")
check(o.bind_expressions[m.move_window(3, false)] == "o.workspaces.move_window(3, false)", "the menu can replay a silent move")
check(o.bind_expressions[m.focus(2, "DP-1")] == "o.workspaces.focus(2, \"DP-1\")", "the bar names its monitor")
' || fail "Super + N acts on the focused monitor's own workspaces"
pass "Super + N acts on the focused monitor's own workspaces"

run_lua reclaim '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
world.focused = "DP-1"
local m = load_module()
world.handlers["hyprland.start"]()
-- An unplug left the LG'"'"'s third workspace showing on the laptop.
window("0xa", 13)
world.workspaces[#world.workspaces].monitor = "eDP-1"
monitor_named("eDP-1").active = 13

hl.dispatch(m.focus(3))
check(world.swaps == 0, "the workspaces were swapped instead of the stray one brought back")
check(shows("DP-1") == 13 and on(13) == "DP-1", "Super + 3 brings the workspace home")
check(shows("eDP-1") >= 1 and shows("eDP-1") <= 10, "the laptop falls back to one of its own, not " .. shows("eDP-1"))
' || fail "a workspace an unplug left elsewhere comes home on its key"
pass "a workspace an unplug left elsewhere comes home on its key"

run_lua reclaim_monitorless '
plug("DP-1", 0, "Dell", 1)
world.focused = "DP-1"
local m = load_module()
world.handlers["hyprland.start"]()
window("0xa", 2)
world.workspaces[#world.workspaces].monitor = nil

hl.dispatch(m.focus(2))
check(shows("DP-1") == 2 and on(2) == "DP-1", "Super + 2 brings a monitorless workspace home")
check(world.windows["0xa"].workspace == 2, "the orphaned window keeps its workspace")

window("0xb", 3)
world.workspaces[#world.workspaces].monitor = nil
world.active_window = "0xa"
hl.dispatch(m.move_window(3))
check(shows("DP-1") == 3 and on(3) == "DP-1", "moving a window reclaims a monitorless destination")
check(world.windows["0xa"].workspace == 3 and world.windows["0xb"].workspace == 3, "both windows stay reachable")
' || fail "workspace actions reclaim a workspace left without a monitor"
pass "workspace actions reclaim a workspace left without a monitor"

# --- Monitors coming and going -------------------------------------------------

run_lua hotplug '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
world.focused = "eDP-1"
local m = load_module()
world.handlers["hyprland.start"]()
window("0xa", 1)
world.focused = "DP-1"
window("0xb", 12)
monitor_named("DP-1").active = 12
world.focused = "eDP-1"
world.active_window = "0xa"

unplug("DP-1")
world.handlers["monitor.removed"]({ name = "DP-1" })
fire_timers()
check(world.windows["0xb"].workspace == 2 and on(2) == "eDP-1", "an unplugged monitor'"'"'s workspace joins another'"'"'s after its own, not " .. world.windows["0xb"].workspace)
check(shows("eDP-1") == 1, "the other monitor stays where it was")

hl.dispatch(hl.dsp.focus({ workspace = "2" }))
load_module()
world.handlers["config.reloaded"]()
check(shows("eDP-1") == 2 and world.windows["0xb"].workspace == 2, "a reload leaves it be")

-- The monitor comes back on another connector, and Hyprland puts it on the next free number.
plug("DP-3", 3, "LG", 3)
world.handlers["monitor.added"]({ name = "DP-3" })
check(world.windows["0xb"].workspace == 12 and on(12) == "DP-3", "the workspace goes home under its old number, not " .. world.windows["0xb"].workspace)
check(shows("DP-3") >= 11 and shows("DP-3") <= 20, "the returning monitor shows its own, not " .. shows("DP-3"))
check(on(3) == nil, "the number Hyprland gave it is left to go away")
check(shows("eDP-1") >= 1 and shows("eDP-1") <= 10, "the laptop is back on its own, not " .. shows("eDP-1"))
' || fail "an unplugged monitor's workspaces come back with it, whatever the connector"
pass "an unplugged monitor's workspaces come back with it, whatever the connector"

run_lua removed-deferred '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
world.focused = "DP-1"
local m = load_module()
world.handlers["hyprland.start"]()
window("0xb", 11)
world.active_window = "0xb"

-- Hyprland crashes when the handler moves workspaces or focus while the
-- monitor it reports is still being torn down.
unplug("DP-1")
world.calls = 0
world.handlers["monitor.removed"]({ name = "DP-1" })
world.handlers["workspace.removed"] = nil
check(world.calls == 0, "the handler changed workspaces or focus during the teardown")
check(#world.timers == 1, "the handler left the reconcile for later")

fire_timers()
check(world.calls > 0 and world.windows["0xb"].workspace == 2 and on(2) == "eDP-1", "the reconcile ran once the teardown returned")
' || fail "a removed monitor is reconciled after its teardown, not during it"
pass "a removed monitor is reconciled after its teardown, not during it"

run_lua return-visible '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
plug("DP-2", 2, "XENEON", 21)
world.focused = "DP-1"
local m = load_module()
world.handlers["hyprland.start"]()
window("0xb", 11)
world.active_window = "0xb"
unplug("DP-1")
world.handlers["monitor.removed"]({ name = "DP-1" })
fire_timers()
hl.dispatch(hl.dsp.focus({ workspace = "2" }))
check(world.windows["0xb"].workspace == 2 and shows("eDP-1") == 2, "the workspace joined the laptop'"'"'s and is in view")

plug("DP-5", 1, "LG", 3)
world.handlers["monitor.added"]({ name = "DP-5" })
check(world.swaps == 0, "the other monitor was handed the new one'"'"'s number in a swap")
check(on(11) == "DP-5" and shows("DP-5") == 11, "the returning monitor shows its first workspace again")
check(shows("eDP-1") >= 1 and shows("eDP-1") <= 10, "the other monitor is back on its own, not " .. shows("eDP-1"))
' || fail "a returning monitor takes back the workspace in view elsewhere without a swap"
pass "a returning monitor takes back the workspace in view elsewhere without a swap"

run_lua merge '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
plug("DP-2", 2, "XENEON", 21)
world.focused = "eDP-1"
local m = load_module()
world.handlers["hyprland.start"]()
window("0xa", 1)
window("0xb", 5)
world.focused = "DP-1"
window("0xc", 11)
window("0xd", 12)
window("0xe", 13)
world.focused = "eDP-1"

unplug("DP-1")
world.handlers["monitor.removed"]({ name = "DP-1" })
fire_timers()
check(world.windows["0xc"].workspace == 6 and world.windows["0xd"].workspace == 7 and world.windows["0xe"].workspace == 8,
  "the workspaces follow the laptop'"'"'s own, in order")
check(m.workspace_id(hl.get_monitor("eDP-1"), 7) == 7, "Super + 7 reaches them")

-- Moved by hand, a workspace stays where it was put.
hl.dispatch(hl.dsp.focus({ workspace = "8" }))
world.neighbours = { ["eDP-1"] = { u = "DP-2" } }
local trades = {}
o.workspace_trades = function(old, new)
  table.insert(trades, old .. ">" .. new)
  return function() table.insert(trades, "in") end
end
hl.dispatch(m.move_to_monitor("u"))
check(table.concat(trades, " ") == "8>28 in", "its layout went along: " .. table.concat(trades, " "))
check(world.windows["0xe"].workspace == 28 and on(28) == "DP-2", "the workspace joined the block above under its own slot")
local moved = world.windows["0xe"].workspace

-- A new workspace under a remembered number is not the one that went away.
world.windows["0xd"] = nil
hl.dispatch(hl.dsp.focus({ workspace = "1" }))
check(on(7) == nil, "the emptied workspace went away")
window("0xf", 7)
world.handlers["workspace.created"]({ id = 7 })

plug("DP-3", 3, "LG", 3)
world.handlers["monitor.added"]({ name = "DP-3" })
check(world.windows["0xc"].workspace == 11 and on(11) == "DP-3", "the remembered workspace went home")
check(world.windows["0xe"].workspace == moved and on(moved) == "DP-2", "the one moved by hand stayed")
check(world.windows["0xf"].workspace == 7 and on(7) == "eDP-1", "the new workspace stayed")
' || fail "an unplugged monitor's workspaces join another's after its own until it returns"
pass "an unplugged monitor's workspaces join another's after its own until it returns"

run_lua twins '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
plug("DP-2", 2, "LG", 21)
world.focused = "DP-2"
local m = load_module()
world.handlers["hyprland.start"]()
window("0xa", 11)
window("0xb", 22)
monitor_named("DP-2").active = 22
world.focused = "eDP-1"

unplug("DP-1")
world.handlers["monitor.removed"]({ name = "DP-1" })
fire_timers()
check(m.workspace_id(hl.get_monitor("DP-2"), 1) == 21, "the remaining twin took the unplugged one'"'"'s block")
check(world.windows["0xb"].workspace == 22 and on(22) == "DP-2", "the remaining twin'"'"'s workspace moved to " .. world.windows["0xb"].workspace)
check(world.windows["0xa"].workspace == 2 and on(2) == "eDP-1", "the unplugged twin'"'"'s workspace joined the laptop'"'"'s")

m = load_module()
world.handlers["config.reloaded"]()
check(m.workspace_id(hl.get_monitor("DP-2"), 1) == 21, "a reload handed the remaining twin the other'"'"'s block")

plug("DP-3", 3, "LG", 3)
world.handlers["monitor.added"]({ name = "DP-3" })
check(world.windows["0xa"].workspace == 11 and on(11) == "DP-3", "the workspace went home to its own twin")
check(world.windows["0xb"].workspace == 22 and on(22) == "DP-2", "the other twin kept its workspace")
' || fail "a monitor keeps its block when its identical twin is unplugged"
pass "a monitor keeps its block when its identical twin is unplugged"

run_lua reused '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
plug("DP-2", 2, "XENEON", 21)
world.focused = "eDP-1"
local m = load_module()
world.handlers["hyprland.start"]()
window("0xa", 1)
world.focused = "DP-1"
window("0xb", 12)
world.focused = "DP-2"
window("0xc", 21)
window("0xd", 22)
monitor_named("DP-2").active = 22
world.focused = "eDP-1"

unplug("DP-1")
world.handlers["monitor.removed"]({ name = "DP-1" })
fire_timers()
check(world.windows["0xb"].workspace == 2, "the workspace joined the laptop'"'"'s")
world.windows["0xb"] = nil
hl.dispatch(hl.dsp.focus({ workspace = "1" }))
check(on(2) == nil, "the emptied workspace went away")

-- Another workspace takes the number over without Hyprland creating it.
world.focused = "DP-2"
world.neighbours = { ["DP-2"] = { d = "eDP-1" } }
hl.dispatch(m.move_to_monitor("d"))
check(world.windows["0xd"].workspace == 2 and on(2) == "eDP-1", "the moved workspace took the free number")

plug("DP-3", 3, "LG", 3)
world.handlers["monitor.added"]({ name = "DP-3" })
check(world.windows["0xd"].workspace == 2 and on(2) == "eDP-1", "a stranger was sent to the returning monitor as " .. world.windows["0xd"].workspace)
' || fail "a number taken over by another workspace forgets where the old one came from"
pass "a number taken over by another workspace forgets where the old one came from"

run_lua full '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
world.focused = "eDP-1"
local m = load_module()
world.handlers["hyprland.start"]()
for slot = 1, 10 do window("0x" .. slot, slot) end
world.focused = "DP-1"
window("0xb", 12)
world.focused = "eDP-1"

unplug("DP-1")
world.handlers["monitor.removed"]({ name = "DP-1" })
fire_timers()
check(world.windows["0xb"].workspace == 12 and on(12) == "eDP-1", "with all ten taken it waits as a guest")

plug("DP-3", 3, "LG", 13)
world.handlers["monitor.added"]({ name = "DP-3" })
check(on(12) == "DP-3", "and goes home all the same")

-- A new session starts with nothing to bring back.
unplug("DP-3")
world.handlers["monitor.removed"]({ name = "DP-3" })
fire_timers()
world.windows = {}
load_module()
world.handlers["hyprland.start"]()
local file = io.open(os.getenv("XDG_STATE_HOME") .. "/reynard/monitors/workspaces-merged")
check(file:read("a") == "", "a new session forgot where workspaces came from")
file:close()
' || fail "a workspace with no room to join waits as a guest"
pass "a workspace with no room to join waits as a guest"

run_lua legacy '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 2)
world.focused = "DP-1"
window("0xa", 2)
world.focused = "eDP-1"
local m = load_module()
-- A session from before workspaces were per monitor reloads its config.
world.handlers["config.reloaded"]()
check(world.windows["0xa"].workspace == 12 and on(12) == "DP-1", "the window kept its screen under its new number: " .. world.windows["0xa"].workspace)
check(shows("DP-1") == 12, "the monitor still shows it")
' || fail "a workspace on the wrong block joins its monitor's instead of jumping screens"
pass "a workspace on the wrong block joins its monitor's instead of jumping screens"

run_lua parked '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 6)
local m = load_module()
-- A reload finds the monitor still on the empty workspace Hyprland started it on.
world.handlers["config.reloaded"]()
check(shows("DP-1") == 11, "the monitor shows its first workspace: " .. tostring(shows("DP-1")))
check(on(16) == nil, "the empty workspace was not renumbered into the block")
' || fail "a monitor parked on an empty workspace shows its own first one"
pass "a monitor parked on an empty workspace shows its own first one"

run_lua move '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
world.focused = "eDP-1"
local m = load_module()
world.handlers["hyprland.start"]()
window("0xa", 1)
window("0xb", 2)
hl.dispatch(hl.dsp.focus({ workspace = "2" }))

hl.dispatch(m.move_to_monitor("DP-1"))
check(world.windows["0xb"].workspace == 12 and on(12) == "DP-1", "a moved workspace joins the block of its new monitor")
check(world.focused == "DP-1" and shows("DP-1") == 12, "focus goes with the workspace")
check(shows("eDP-1") == 1, "the monitor it left shows one of its own")
' || fail "moving a workspace to a monitor makes it that monitor's"
pass "moving a workspace to a monitor makes it that monitor's"

run_lua window_to_monitor '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
world.neighbours = { ["eDP-1"] = { u = "DP-1" }, ["DP-1"] = { d = "eDP-1" } }
world.focused = "eDP-1"
local m = load_module()
world.handlers["hyprland.start"]()
window("0xa", 1)
world.active_window = "0xa"

hl.dispatch(m.move_window_to_monitor("u"))
check(world.windows["0xa"].workspace == 11, "the window lands on the workspace the monitor above shows")
check(world.focused == "DP-1", "focus goes with the window")
check(o.bind_expressions[m.move_window_to_monitor("d")] == "o.workspaces.move_window_to_monitor(\"d\")", "the menu can replay it")

-- Nothing is above the top monitor: no error, and nothing moves.
hl.dispatch(m.move_window_to_monitor("u"))
hl.dispatch(m.move_to_monitor("u"))
check(world.windows["0xa"].workspace == 11 and world.focused == "DP-1", "a move toward no monitor did something")
' || fail "a window moves to the monitor in a direction, and nowhere when there is none"
pass "a window moves to the monitor in a direction, and nowhere when there is none"

# --- One monitor in place of another --------------------------------------------

run_lua lent '
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
world.focused = "eDP-1"
load_module()
world.handlers["hyprland.start"]()
window("0xa", 1)
world.focused = "DP-1"
window("0xb", 11)
window("0xc", 13)
world.focused = "eDP-1"
unplug("DP-1")
world.handlers["monitor.removed"]({ name = "DP-1" })
fire_timers()
check(world.windows["0xb"].workspace == 2 and world.windows["0xc"].workspace == 3, "they wait on the laptop")

-- A projector, with the first of them being looked at.
hl.dispatch(hl.dsp.focus({ workspace = "2" }))
plug("DP-2", 1, "EPSON", 4)
world.handlers["monitor.added"]({ name = "DP-2" })
check(world.windows["0xb"].workspace == 2 and shows("eDP-1") == 2, "what is being looked at stays")
check(world.windows["0xc"].workspace == 13 and on(13) == "DP-2", "the other one is lent under its old number, not " .. world.windows["0xc"].workspace)
check(shows("DP-2") == 11, "and nobody at the projector sees it: " .. shows("DP-2"))

-- The monitor itself is back, beside the projector and then without it.
plug("DP-1", 2, "LG", 4)
world.handlers["monitor.added"]({ name = "DP-1" })
check(on(world.windows["0xb"].workspace) == "DP-1" and on(world.windows["0xc"].workspace) == "DP-1", "both go back to their own monitor")
check((world.windows["0xb"].workspace - 1) % 10 == 0 and (world.windows["0xc"].workspace - 1) % 10 == 2, "under their old numbers")
' || fail "a monitor in place of another is lent its workspaces, out of sight, until it returns"
pass "a monitor in place of another is lent its workspaces, out of sight, until it returns"

run_lua stray '
plug("eDP-1", 0, "Panel", 1)
world.focused = "eDP-1"
load_module()
world.handlers["hyprland.start"]()
-- A window rule that names a number no monitor has.
window("0xa", 23)
world.handlers["window.open"]({ workspace = hl.get_workspace(23) })
fire_timers()
check(world.windows["0xa"].workspace == 3 and on(3) == "eDP-1", "it is out of reach on " .. world.windows["0xa"].workspace)
' || fail "a window sent to a number no monitor has joins the monitor it is on"
pass "a window sent to a number no monitor has joins the monitor it is on"

run_lua translate '
plug("DP-4", 0, "XENEON", 1)
world.focused = "DP-4"
local m = load_module()
world.handlers["hyprland.start"]()
-- Saved with three monitors, one of which was away and had a workspace on the laptop.
local lines = {
  monitor = {
    { name = "eDP-1", display = "Panel", workspace = "1" },
    { name = "DP-4", display = "LG", workspace = "12", focused = "1" },
    { name = "DP-5", display = "XENEON", workspace = "23" },
  },
  visit = { { workspace = "4", display = "SONY", slot = "7" } },
  window = {
    { workspace = "4", monitor = "eDP-1" },
    { workspace = "12", monitor = "DP-4" },
    { workspace = "23", monitor = "DP-5" },
  },
}
m.translate(lines)
check(lines.window[3].workspace == "3" and lines.window[3].monitor == "DP-4", "the monitor that is there has its own, whatever its connector and numbers were")
check(lines.window[1].workspace == "4" and lines.window[2].workspace == "5", "the others follow: " .. lines.window[1].workspace .. " " .. lines.window[2].workspace)
check(lines.monitor[3].name == "DP-4" and lines.monitor[3].workspace == "3", "it shows what it showed")
check(not lines.monitor[2].name and lines.monitor[2].workspace == "5", "one that is away shows nothing")
for index, line in ipairs(lines.window) do
  window("0x" .. index, tonumber(line.workspace))
  world.handlers["workspace.created"]({ id = tonumber(line.workspace) })
end
plug("DP-9", 1, "SONY", 17)
world.handlers["monitor.added"]({ name = "DP-9" })
check(on(world.windows["0x1"].workspace) == "DP-9" and (world.windows["0x1"].workspace - 1) % 10 == 6, "what was visiting goes home as its monitor returns")
plug("DP-8", 2, "LG", 9)
world.handlers["monitor.added"]({ name = "DP-8" })
check(on(world.windows["0x2"].workspace) == "DP-8" and (world.windows["0x2"].workspace - 1) % 10 == 1, "and so does what was on one that was away")
' || fail "a saved session finds its monitors, and waits for those that are away"
pass "a saved session finds its monitors, and waits for those that are away"

# --- One set for all, and numbers that count on --------------------------------

run_lua styles '
local function write(name, text)
  local file = io.open(os.getenv("XDG_STATE_HOME") .. "/reynard/monitors/" .. name, "w")
  file:write(text)
  file:close()
end
os.execute("mkdir -p " .. os.getenv("XDG_STATE_HOME") .. "/reynard/monitors")
-- The laptop is on the right, and still comes first.
plug("eDP-1", 0, "Panel", 1)
plug("DP-1", 1, "LG", 11)
monitor_named("eDP-1").x, monitor_named("DP-1").x = 2000, 0
world.focused = "eDP-1"
local m = load_module()
world.handlers["hyprland.start"]()
window("0xa", 2)
world.focused = "DP-1"
window("0xb", 12)
check(m.label(12) == 2, "each has its own numbers: " .. m.label(12))

write("numbering", "counted\n")
m.choose()
check(m.label(2) == 2 and m.label(12) == 12, "they count on from the laptop: " .. m.label(2) .. " " .. m.label(12))
world.focused = "eDP-1"
m.go(12)
check(world.focused == "DP-1" and shows("DP-1") == 12, "the twelfth is the second of the second")
m.go(25)
check(shows("DP-1") == 12 and shows("eDP-1") == 1, "a number nobody has goes nowhere")

write("numbering", "shared\n")
m.choose()
check(world.windows["0xa"].workspace == 2 and on(2) == "eDP-1", "the one that had the number keeps it")
check(world.windows["0xb"].workspace <= 10 and world.windows["0xb"].workspace ~= 2 and on(world.windows["0xb"].workspace) == "DP-1", "the other one gets a free one: " .. world.windows["0xb"].workspace)
world.focused = "DP-1"
hl.dispatch(m.focus(2))
check(world.focused == "eDP-1" and world.swaps == 0, "a number goes to wherever it is")

write("tied", "6\tLG\n")
m.choose()
hl.dispatch(m.focus(6))
check(on(6) == "DP-1" and world.focused == "DP-1", "a tied one opens on its monitor")
check(not m.may_open(6, hl.get_monitor("eDP-1")) and m.may_open(9, hl.get_monitor("eDP-1")), "and isn'"'"'t offered on another")
window("0xc", 6)
unplug("DP-1")
world.handlers["monitor.removed"]({ name = "DP-1" })
fire_timers()
check(world.windows["0xc"].workspace == 6 and on(6) == "eDP-1", "it keeps its number on the laptop")
plug("DP-4", 2, "LG", 4)
world.handlers["monitor.added"]({ name = "DP-4" })
check(on(6) == "DP-4" and world.windows["0xa"].workspace == 2 and on(2) == "eDP-1", "and goes back to its monitor")
' || fail "monitors can count on from one to the next, or share one set of numbers"
pass "monitors can count on from one to the next, or share one set of numbers"

# --- Whatever happens --------------------------------------------------------

# Monitors that come and go in any order, some together as they sleep, with sessions
# saved and opened again in between: no window is lost or out of reach, no monitor that
# stays changes, and all of them have their own back once they are there.
cat >"$tmpdir/any.lua" <<'LUA'
local SEED = tonumber(os.getenv("SEED"))
math.randomseed(SEED)
local KINDS = { { "eDP-1", "Panel" }, { nil, "LG" }, { nil, "XENEON" }, { nil, "LG" }, { nil, "EPSON" } }
local m, count, homes, log = nil, 0, {}, {}
local STYLES = { "own", "counted", "shared" }
local style = STYLES[SEED % 3 + 1]

local function choose(to)
  style = to
  local file = io.open(os.getenv("XDG_STATE_HOME") .. "/reynard/monitors/numbering", "w")
  file:write(to, "\n")
  file:close()
end

local function bad(what)
  error("seed " .. SEED .. ": " .. what .. "\n  " .. table.concat(log, "\n  "), 0)
end

local function note(what)
  log[#log + 1] = what
end

local function plugged(description)
  for _, monitor in ipairs(world.monitors) do
    if monitor.description == description then return monitor end
  end
end

local function real()
  local list = {}
  for _, monitor in ipairs(world.monitors) do
    if monitor.name ~= "FALLBACK" then list[#list + 1] = monitor end
  end
  return list
end

local function free_number()
  local id = 1
  while on(id) or hl.get_workspace(id) do id = id + 1 end
  return id
end

local function add(name, description)
  note("plug " .. name .. " " .. description)
  plug(name, #world.monitors, description, free_number())
  -- Hyprland gives a connector what was on it by itself, and shows one of them.
  for _, workspace in ipairs(world.workspaces) do
    if workspace.last == name then
      workspace.last = nil
      local from = monitor_named(workspace.monitor)
      if not from or from.active ~= workspace.id then
        workspace.monitor = name
        monitor_named(name).active = workspace.id
      end
    end
  end
  world.focused = world.focused or name
end

local function remove(name)
  note("unplug " .. name)
  if #world.monitors == 1 then
    plug("FALLBACK", 9, "", free_number())
    if math.random(2) == 1 then world.handlers["monitor.added"]({ name = "FALLBACK" }) end
  end
  for _, workspace in ipairs(world.workspaces) do
    if workspace.monitor == name then workspace.last = name end
  end
  unplug(name)
  -- Each goes to one that is there, whichever that is.
  for _, workspace in ipairs(world.workspaces) do
    if not workspace.monitor then workspace.monitor = world.monitors[1].name end
  end
end

local function connector()
  while true do
    local name = "DP-" .. math.random(9)
    if not monitor_named(name) then return name end
  end
end

local function blocks()
  local held = {}
  for _, monitor in ipairs(real()) do
    held[monitor.name] = (m.workspace_id(hl.get_monitor(monitor.name), 1) - 1) // 10
  end
  return held
end

-- With all ten there, the rest wait beside them.
local function full(block)
  for id = block * 10 + 1, block * 10 + 10 do
    if not on(id) then return false end
  end
  return true
end

local function look(before)
  local held, taken = blocks(), {}
  if style == "shared" then held, before = {}, nil end
  for name, block in pairs(held) do
    if taken[block] then bad(name .. " shares a block") end
    taken[block] = true
    if before and before[name] and before[name] ~= block then bad(name .. " changed block") end
  end
  local seen = {}
  for _, workspace in ipairs(world.workspaces) do
    if seen[workspace.id] then bad("two workspaces are " .. workspace.id) end
    seen[workspace.id] = true
  end
  for address, at in pairs(world.windows) do
    local name = on(at.workspace)
    if not name then bad(address .. " is on no monitor") end
    if name == "FALLBACK" and #real() > 0 then bad(address .. " is on no real monitor") end
    if style == "shared" and at.workspace > 10 and not full(0) then bad(address .. " is out of reach on " .. at.workspace) end
    if style ~= "shared" and #real() > 0 and not held[name] then bad(address .. " is on " .. name) end
    if held[name] and (at.workspace - 1) // 10 ~= held[name] and not full(held[name]) then bad(address .. " is out of reach on " .. at.workspace .. " of " .. name) end
    -- With its monitor there, it is on it.
    local own = homes[address]
    local there = own and plugged(own)
    if there and there.name ~= name then bad(address .. " of " .. own .. " is on " .. name) end
  end
  for _, monitor in ipairs(real()) do
    if style == "shared" and monitor.active > 10 and not full(0) then bad(monitor.name .. " shows " .. monitor.active) end
    if style ~= "shared" and (monitor.active - 1) // 10 ~= held[monitor.name] and not full(held[monitor.name]) then bad(monitor.name .. " shows " .. monitor.active) end
  end
  if #real() > 0 then
    local state = {}
    for address, at in pairs(world.windows) do state[address] = at.workspace end
    m.reconcile()
    for address, at in pairs(world.windows) do
      if state[address] ~= at.workspace then bad(address .. " moved for nothing") end
    end
  end
end

local function open()
  local list = real()
  local monitor = list[math.random(#list)]
  world.focused = monitor.name
  count = count + 1
  -- Two of a pair aren't told apart here, so nothing is asked of theirs.
  local id = m.workspace_id(hl.get_monitor(monitor.name), math.random(style == "shared" and 10 or 6))
  local visiting = false
  for _, visitor in ipairs(m.visitors()) do visiting = visiting or visitor.workspace == id end
  if visiting or on(id) and on(id) ~= monitor.name then return end
  local address = "0x" .. count
  window(address, id)
  note("open " .. address .. " on " .. id .. " of " .. monitor.name)
  homes[address] = monitor.description ~= "LG" and monitor.description or nil
  if math.random(3) == 1 then hl.dispatch(hl.dsp.focus({ workspace = tostring(id) })) end
end

local function again()
  note("new session")
  local lines = { monitor = {}, visit = {}, window = {} }
  local names = m.identities()
  for _, monitor in ipairs(real()) do
    table.insert(lines.monitor, { name = monitor.name, display = names[monitor.name], workspace = tostring(monitor.active), focused = monitor.name == world.focused and "1" or nil })
  end
  for _, visitor in ipairs(m.visitors()) do
    table.insert(lines.visit, { workspace = tostring(visitor.workspace), display = visitor.display, slot = tostring(visitor.slot), lent = visitor.lent and "1" or nil })
  end
  for address, at in pairs(world.windows) do
    table.insert(lines.window, { address = address, workspace = tostring(at.workspace), monitor = on(at.workspace) })
  end
  table.sort(lines.window, function(a, b) return a.address < b.address end)
  world.monitors, world.workspaces, world.windows, world.focused = {}, {}, {}, nil
  local any = false
  for _, kind in ipairs(KINDS) do
    if math.random(2) == 1 then
      any = true
      add(kind[1] or connector(), kind[2])
    end
  end
  if not any then add("DP-1", "EPSON") end
  m = load_module()
  world.handlers["hyprland.start"]()
  local held = blocks()
  local most = 0
  for _, block in pairs(held) do most = math.max(most, block + 1) end
  if style ~= "shared" and most ~= #real() then bad("the first blocks aren't the ones in use") end
  m.translate(lines)
  for _, line in ipairs(lines.window) do
    local id = tonumber(line.workspace)
    if not hl.get_workspace(id) then
      window(line.address, id)
      world.handlers["workspace.created"]({ id = id })
      for _, workspace in ipairs(world.workspaces) do
        if workspace.id == id then workspace.monitor = line.monitor end
      end
    else
      window(line.address, id)
      -- As the session puts it where it belongs (reopen.lua).
      if on(id) ~= line.monitor then hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = line.monitor })) end
    end
  end
  m.arrived()
  m.reconcile()
end

local function run()
  add("eDP-1", "Panel")
  add("DP-1", "LG")
  add("DP-2", "XENEON")
  os.execute("mkdir -p " .. os.getenv("XDG_STATE_HOME") .. "/reynard/monitors")
  choose(style)
  note("style " .. style)
  m = load_module()
  world.handlers["hyprland.start"]()
  for _ = 1, 40 do
    local before = #real() > 0 and blocks() or nil
    local what = math.random(11)
    local list = real()
    if what <= 4 and #list > 0 then
      open()
    elseif what <= 6 and #list > 0 then
      local monitor = list[math.random(#list)]
      if before then before[monitor.name] = nil end
      remove(monitor.name)
      world.handlers["monitor.removed"]({ name = monitor.name })
      fire_timers()
    elseif what <= 8 then
      local twins = 0
      for _, monitor in ipairs(list) do twins = twins + (monitor.description == "LG" and 1 or 0) end
      local kind = KINDS[math.random(#KINDS)]
      if not plugged(kind[2]) or kind[2] == "LG" and twins < 2 then
        local name = kind[1] or connector()
        -- What is used where it was lent to stays there.
        for _, visitor in ipairs(m.visitors()) do
          local at = visitor.lent and visitor.display == kind[2] and on(visitor.workspace)
          for address, window in pairs(at and shows(at) == visitor.workspace and world.windows or {}) do
            homes[address] = window.workspace ~= visitor.workspace and homes[address] or nil
          end
        end
        add(name, kind[2])
        world.handlers["monitor.added"]({ name = name })
        if monitor_named("FALLBACK") then
          unplug("FALLBACK")
          world.handlers["monitor.removed"]({ name = "FALLBACK" })
          fire_timers()
        end
      end
    elseif what == 9 and #list > 0 then
      note("reload")
      m = load_module()
      world.handlers["config.reloaded"]()
    elseif what == 10 and #list > 0 then
      again()
      before = nil
    elseif what == 11 and #list > 0 and math.random(3) == 1 then
      choose(STYLES[math.random(3)])
      note("style " .. style)
      m.choose()
      before = nil
    end
    while #world.timers > 0 do fire_timers() end
    if #real() > 0 then look(before) end
  end
end

local done, problem = pcall(run)
if not done then bad(tostring(problem)) end
LUA

any() {
  local seed state="$tmpdir/any"
  for (( seed = 1; seed <= ${SEEDS:-150}; seed++ )); do
    rm -rf "$state"
    mkdir -p "$state/reynard"
    SEED=$seed ROOT="$ROOT" XDG_STATE_HOME="$state" lua -e "dofile('$tmpdir/fake.lua')" "$tmpdir/any.lua" || return 1
  done
}
any || fail "no window is lost or out of reach, whatever monitors come and go"
pass "no window is lost or out of reach, whatever monitors come and go"
