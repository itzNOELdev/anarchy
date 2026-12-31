-- Duo: the first window of the workspace on one side, the left one unless told
-- otherwise, and every other one a tab on the other. The tabs all have the same box, so going from one to another
-- resizes nothing. layouts.lua keeps the line between the sides, and Collar
-- draws the tabs.

local paths = require("default.hypr.paths")
local tabs = require("default.hypr.tabs")

local M = {}

local LEAST_PIXELS = 200
local SIDE_FILE = paths.state_home .. "/reynard/duo-main"
-- Whether the main window is on the right, or below on an upright screen.
local far = false

-- By workspace: the windows in order, the main one first, and the tab in front.
local workspaces = {}

-- Answers whether that is another side than before.
function M.side(side)
  local before = far
  far = side == "right"
  return far ~= before
end

function M.arrange(count, area, saved)
  if count < 2 then
    return { { x = area.x, y = area.y, w = area.w, h = area.h } }, {}
  end
  -- On an upright screen the tabs are below. The share is that of the first side,
  -- whichever window has it.
  local upright = area.h > area.w
  local length = upright and area.h or area.w
  local least = math.min(LEAST_PIXELS / length, 0.4)
  local share = math.max(least, math.min(1 - least, saved.duo or 0.5))
  local main, tabs
  if upright then
    main = { x = area.x, y = area.y, w = area.w, h = area.h * share }
    tabs = { x = area.x, y = area.y + main.h, w = area.w, h = area.h - main.h }
  else
    main = { x = area.x, y = area.y, w = area.w * share, h = area.h }
    tabs = { x = area.x + main.w, y = area.y, w = area.w - main.w, h = area.h }
  end

  if far then
    main, tabs = tabs, main
  end

  local tiles = { main }
  for index = 2, count do
    tiles[index] = tabs
  end
  local axis = upright and "y" or "x"
  return tiles, { {
    axis = axis,
    key = "duo",
    share = share,
    low = least,
    high = 1 - least,
    span = length,
    position = area[axis] + length * share,
    first = upright and area.x or area.y,
    last = upright and area.x + area.w or area.y + area.h,
  } }
end

-- The tab to show: the one in use, else the one that was, else the last used.
function M.front(order, before, active, used)
  local best
  for index = 2, #order do
    if order[index] == active then
      return active
    end
    if order[index] == before then
      best = before
    end
  end
  if best then
    return best
  end
  for index = 2, #order do
    if not best or used(order[index]) < used(best) then
      best = order[index]
    end
  end
  return best
end

local function stack(id, state)
  tabs.show("duo-main-" .. id, { state.order[1] }, state.order[1])
  tabs.show("duo-" .. id, { table.unpack(state.order, 2) }, state.front)
end

-- Told by layouts.lua what it has laid out. Answers the place of the front tab.
function M.laid_out(id, order, windows)
  local state = workspaces[id] or {}
  workspaces[id] = state
  local active
  for address, window in pairs(windows) do
    active = window.active and address or active
  end
  state.order = order
  state.front = M.front(order, state.front, active, function(address)
    local used = windows[address].focus_history_id or -1
    return used < 0 and math.huge or used
  end)
  stack(id, state)
end

local function duo_of(window)
  local workspace = window and not window.floating and (window.fullscreen or 0) == 0 and window.workspace
  local state = workspace and workspace.tiled_layout == "lua:duo" and workspaces[tostring(workspace.id)]
  if not state then
    return
  end
  for index, address in ipairs(state.order) do
    if address == window.address then
      return state, index
    end
  end
end

-- The tab in front of a workspace, for what the pointer is over.
function M.front_index(id)
  local state = workspaces[id]
  for index, address in ipairs(state and state.order or {}) do
    if address == state.front then
      return index
    end
  end
end

-- Where an arrow leads from a window: toward the main window or away from it,
-- and through the tabs. Away from the last tab is the first, unless there is
-- another screen that way.
function M.beside(index, front, count, direction, upright, other_screens)
  local back, on = upright and "u" or "l", upright and "d" or "r"
  if far then
    back, on = on, back
  end
  local previous, next_one = upright and "l" or "u", upright and "r" or "d"
  if index == 1 then
    return direction == on and front or nil
  end
  if direction == back then
    return 1
  end
  if count < 3 then
    return
  end
  if direction == previous then
    return index > 2 and index - 1 or count
  end
  if direction == next_one or index < count or not other_screens then
    return index < count and index + 1 or 2
  end
end

local function target(direction)
  local window = hl.get_active_window()
  local state, index = duo_of(window)
  if not state or #state.order < 2 then
    return
  end
  local monitor = window.monitor
  local upright = monitor and monitor.height / monitor.scale > monitor.width / monitor.scale
  local to = M.beside(index, M.front_index(tostring(window.workspace.id)), #state.order, direction, upright, #hl.get_monitors() > 1)
  return to and "address:" .. state.order[to], window
end

function M.focus(direction)
  local window = target(direction)
  if window then
    hl.dispatch(hl.dsp.focus({ window = window }))
  end
  return window ~= nil
end

function M.move(direction)
  local other, window = target(direction)
  if other then
    hl.dispatch(hl.dsp.window.swap({ window = "address:" .. window.address, target = other }))
  end
  return other ~= nil
end

-- Two workspaces trade numbers. Tabs are known by them, and are shown again.
function M.trade(a, b)
  M.left(a)
  M.left(b)
  workspaces[a], workspaces[b] = workspaces[b], workspaces[a]
end

function M.left(id)
  if workspaces[id] then
    tabs.forget("duo-main-" .. id)
    tabs.forget("duo-" .. id)
  end
end

function M.set_up()
  local file = io.open(SIDE_FILE, "r")
  if file then
    M.side(file:read("l"))
    file:close()
  end
  hl.on("window.active", function(window)
    local state, index = duo_of(window)
    if state and index > 1 and state.front ~= window.address then
      state.front = window.address
      stack(tostring(window.workspace.id), state)
    end
  end)
end

return M
