-- Super + L: every workspace layout in a panel the shell draws
-- (shell/plugins/layout-picker/), told what to show through Hyprland's event
-- socket. The workspace takes on each one gone to, choosing keeps it, and
-- cancelling puts back what was there. The keys are in bindings/views.lua.
local M = {}

local workspace_modes = require("default.hypr.workspace-modes")
local views = require("default.hypr.views")

local SUBMAP = "anarchy-layouts"
-- Layouts passed on the way to another aren't worth moving every window for.
local SETTLE = 90
local COLUMNS = 5
local MODES = { "dwindle", "floating", "scrolling", "orbit", "grid", "atlas", "canvas", "deck", "duo", "zones" }

local session
local defined = false

local function tell(...)
  hl.dispatch(hl.dsp.event(table.concat({ "anarchy-layouts", ... }, ",")))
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

local function apply()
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

function M.open()
  if session then
    return M.step(1)()
  end
  local workspace = hl.get_active_workspace()
  if not workspace or workspace.id < 1 then
    return
  end
  local mode = workspace_modes.mode_of(workspace)
  session = { index = 1, workspace = tostring(workspace.id), applied = mode, places = places(workspace) }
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
      -- Anything else typed meanwhile isn't meant for the window behind.
      hl.bind("catchall", function() end, { ignore_mods = true })
    end)
  end
  hl.dispatch(hl.dsp.submap(SUBMAP))
  tell("open", session.index, session.start, table.concat(MODES, ";"))
end

local function leave()
  session = nil
  hl.dispatch(hl.dsp.submap("reset"))
  tell("close")
end

function M.cancel()
  if session and session.applied ~= MODES[session.start] then
    local kept = session.places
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

function M.finish()
  if not session or session.index == session.start then
    return M.cancel()
  end
  apply()
  hl.dispatch(hl.dsp.exec_cmd(string.format("anarchy-hyprland-workspace-layout-toggle %s --applied %s",
    session.applied, session.workspace)))
  leave()
end

function M.step(by)
  return function()
    if session then
      choose((session.index - 1 + by) % #MODES + 1)
    end
  end
end

function M.move(direction)
  if session then
    choose(M.beside(session.index, #MODES, direction))
  end
end

-- What the shell calls for the mouse.
function M.pick(index, done)
  if session and MODES[index] then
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
  views.held(function() return session end, M.finish)
end

return M
