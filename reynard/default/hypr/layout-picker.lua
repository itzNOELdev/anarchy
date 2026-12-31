-- Super + L: every workspace layout in a panel the shell draws
-- (shell/plugins/layout-picker/), told what to show through Hyprland's event
-- socket. The workspace takes on each one gone to, choosing keeps it, and
-- cancelling puts back what was there. Choosing Zones asks for the areas next, and
-- Tiling and Scrolling which way they go, in the same panel. The keys are in bindings/views.lua.
local M = {}

local workspace_modes = require("default.hypr.workspace-modes")
local views = require("default.hypr.views")
local zones = require("default.hypr.zones")
local scrolling = require("default.hypr.scrolling")
local tiling = require("default.hypr.tiling")

local SUBMAP = "reynard-layouts"
-- Layouts passed on the way to another aren't worth moving every window for.
local SETTLE = 90
local COLUMNS = 5
local WAYS = {
  dwindle = { "dwindle", "master", of = tiling },
  scrolling = { "sideways", "down", of = scrolling },
}
local MODES = { "dwindle", "floating", "scrolling", "orbit", "grid", "atlas", "canvas", "deck", "duo", "zones" }

local session
local defined = false

local function tell(...)
  hl.dispatch(hl.dsp.event(table.concat({ "reynard-layouts", ... }, ",")))
end

-- The layout an arrow goes to, in rows of COLUMNS. Up and down stay in the
-- column, or take the last one when the row below is shorter.
function M.beside(index, count, direction)
  if direction == "l" or direction == "r" then
    return (index - 1 + (direction == "r" and 1 or -1)) % count + 1
  end
  if direction == "u" then
    return index > COLUMNS and index - COLUMNS or index
  end
  local row = math.ceil(index / COLUMNS)
  return row < math.ceil(count / COLUMNS) and math.min(index + COLUMNS, count) or index
end

-- The sets of areas, and after them making your own.
local function count()
  return session.sets and #session.sets + 1 or session.ways and #session.ways or #MODES
end

local function apply()
  if session.sets then
    local set = session.sets[session.index]
    if set and set ~= session.set then
      session.set = set
      zones.choose(set, session.monitor, true)
    end
    return
  end
  if session.ways then
    local way = session.ways[session.index]
    if way ~= session.ways.of.way(session.workspace) then
      session.ways.of.set(session.workspace, way)
    end
    return
  end
  local mode = MODES[session.index]
  if mode ~= session.applied then
    session.applied = mode
    o.workspace_mode({ workspace = session.workspace, mode = mode })
  end
end

local function choose(index)
  session.index = index
  tell("select", index)
  local mine = session
  mine.turn = (mine.turn or 0) + 1
  local turn = mine.turn
  hl.timer(function()
    if session == mine and mine.turn == turn then
      apply()
    end
  end, { type = "oneshot", timeout = SETTLE })
end

-- Loose windows are where someone put them, which no layout knows how to redo.
local function places(workspace)
  local kept = {}
  for _, window in ipairs(hl.get_workspace_windows(workspace)) do
    if window.floating then
      table.insert(kept, { window = "address:" .. window.address, x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y })
    end
  end
  return kept
end

local function begin()
  local workspace = hl.get_active_workspace()
  if not workspace or workspace.id < 1 then
    return
  end
  local mode = workspace_modes.mode_of(workspace)
  local monitor = hl.get_active_monitor()
  session = { index = 1, workspace = tostring(workspace.id), applied = mode, places = places(workspace),
    monitor = monitor.name, set = zones.chosen(monitor), set_before = zones.chosen(monitor),
    way_before = {} }
  for name, ways in pairs(WAYS) do
    session.way_before[name] = ways.of.own(workspace.id)
  end
  for index, name in ipairs(MODES) do
    if name == mode then
      session.index = index
    end
  end
  session.start = session.index
  if not defined then
    defined = true
    hl.define_submap(SUBMAP, function()
      views.bind("layouts")
      views.keep_the_rest()
    end)
  end
  hl.dispatch(hl.dsp.submap(SUBMAP))
  views.gestures("layouts", true)
  return true
end

function M.open()
  if session then
    return M.step(1)()
  end
  if begin() then
    tell("open", session.index, session.start, table.concat(MODES, ";"))
  end
end

-- Which areas once Zones is the layout, or which way once Tiling or Scrolling is. It stays
-- until one is chosen, as the key that opened the panel was let go to get here.
local function ask(asked)
  for index, mode in ipairs(MODES) do
    session.index = mode == asked and index or session.index
  end
  apply()
  session.stays = true
  session.turn = (session.turn or 0) + 1
  if WAYS[asked] then
    session.ways, session.asked = WAYS[asked], asked
    session.index = session.ways.of.way(session.workspace) == session.ways[1] and 1 or 2
    return tell("ways", session.index, asked)
  end
  session.sets = { table.unpack(zones.ORDER) }
  for index, set in ipairs(session.sets) do
    session.index = set == session.set and index or session.index
  end
  tell("sets", session.index)
end

-- Straight to that question, for something else that lists the layouts. The
-- layout becomes that of every other workspace too when asked for all.
function M.ask(asked, for_all)
  if not session and begin() then
    session.for_all = for_all
    ask(asked)
  end
end

local function leave()
  session = nil
  views.gestures("layouts", false)
  hl.dispatch(hl.dsp.submap("reset"))
  tell("close")
end

function M.cancel()
  if not session then
    return
  end
  if session.set ~= session.set_before then
    zones.choose(session.set_before, session.monitor, true)
  end
  for name, ways in pairs(WAYS) do
    if ways.of.own(session.workspace) ~= session.way_before[name] then
      ways.of.set(session.workspace, session.way_before[name])
    end
  end
  if session.applied ~= MODES[session.start] then
    local kept = session.places
    session.sets, session.ways = nil, nil
    session.index = session.start
    apply()
    hl.timer(function()
      for _, place in ipairs(kept) do
        hl.dispatch(hl.dsp.window.resize({ window = place.window, x = place.w, y = place.h, relative = false }))
        hl.dispatch(hl.dsp.window.move({ window = place.window, x = place.x, y = place.y, relative = false }))
      end
    end, { type = "oneshot", timeout = 1 })
  end
  leave()
end

-- Keeps the layout that was asked about.
local function keep(mode)
  local command = "reynard-hyprland-workspace-layout-toggle " .. mode .. " --applied " .. session.workspace
  if session.for_all then
    hl.dispatch(hl.dsp.exec_cmd(command .. "; reynard-hyprland-workspace-layout-default " .. mode))
  elseif MODES[session.start] ~= mode then
    hl.dispatch(hl.dsp.exec_cmd(command))
  end
  leave()
end

local function choose_way()
  local way, of = session.ways[session.index], session.ways.of
  if session.for_all then
    of.set(session.workspace, nil)
    of.choose("default", way)
  else
    of.choose(session.workspace, way)
  end
  keep(session.asked)
end

local function choose_set()
  if not session.sets[session.index] then
    M.cancel()
    zones.edit()
    return
  end
  apply()
  zones.choose(session.set, session.monitor)
  keep("zones")
end

function M.finish()
  if not session then
    return
  end
  if session.sets then
    return choose_set()
  end
  if session.ways then
    return choose_way()
  end
  if MODES[session.index] == "zones" or WAYS[MODES[session.index]] then
    return ask(MODES[session.index])
  end
  if session.index == session.start then
    return M.cancel()
  end
  apply()
  hl.dispatch(hl.dsp.exec_cmd(string.format("reynard-hyprland-workspace-layout-toggle %s --applied %s",
    session.applied, session.workspace)))
  leave()
end

function M.step(by)
  return function()
    if session then
      choose((session.index - 1 + by) % count() + 1)
    end
  end
end

function M.move(direction)
  if session then
    choose(M.beside(session.index, count(), direction))
  end
end

-- What the shell calls for the mouse.
function M.pick(index, done)
  if session and index <= count() then
    choose(index)
    if done then
      M.finish()
    end
  end
end

function M.set_up()
  o.layout_picker = M
  o.bind_expressions[M.open] = "o.layout_picker.open()"
  -- Pressed again it goes on to the next, whichever keys it is bound to.
  o.bind_universal[M.open] = true
  views.free_keys(SUBMAP, function() return session end)
  -- Letting go where it began changes nothing, not even the areas.
  views.held(function() return session end, function()
    if session.index == session.start then
      M.cancel()
    else
      M.finish()
    end
  end)
end

return M
