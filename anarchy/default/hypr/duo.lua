-- Duo: the first window of the workspace on one side, and every other one a tab
-- on the other. The tabs all have the same box, so going from one to another
-- resizes nothing. layouts.lua keeps the line between the sides, and Collar
-- draws the tabs.

local M = {}

local BEHIND_TAG = "anarchy-tab-behind"
-- Collar keeps the pointer off windows with this one.
local PASSED_TAG = "anarchy-deck-behind"
local TAB_TAG = "anarchy-tab"
local LEAST_PIXELS = 200

-- By workspace: the windows in order, the main one first, and the tab in front.
local workspaces = {}
local ruled = false

function M.arrange(count, area, saved)
  if count < 2 then
    return { { x = area.x, y = area.y, w = area.w, h = area.h } }, {}
  end
  -- On an upright screen the tabs are below.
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

local function tell_collar(place, windows)
  if hl.plugin.hyprbars and hl.plugin.hyprbars.set_tabs then
    hl.plugin.hyprbars.set_tabs(place, windows)
  end
end

-- Hyprland draws and clicks windows in this order, and tags say which has the
-- tabs and which lie under. Changed once the layout is done, as changing it lays
-- the windows out again.
local function stack(id, state)
  local tabs = { table.unpack(state.order, 2) }
  local now = table.concat(state.order, " ") .. " " .. tostring(state.front)
  if state.stacked == now then
    return
  end
  state.stacked = now
  hl.timer(function()
    if state.stacked ~= now then
      return
    end
    -- A window under another isn't there for the pointer, nor seen through it.
    -- Made now, so that it comes after every other rule about their opacity.
    if not ruled then
      ruled = true
      hl.window_rule({ match = { tag = BEHIND_TAG }, no_follow_mouse = true, opaque = false, opacity = "0.0 override 0.0 override 0.0 override" })
    end
    tell_collar("duo-" .. id, #tabs > 1 and tabs or {})
    for index, address in ipairs(state.order) do
      local window = "address:" .. address
      for tag, on in pairs({
        [TAB_TAG] = index > 1 and #tabs > 1,
        [BEHIND_TAG] = index > 1 and address ~= state.front,
        [PASSED_TAG] = index > 1 and address ~= state.front,
      }) do
        hl.dispatch(hl.dsp.window.tag({ tag = (on and "+" or "-") .. tag, window = window }))
      end
    end
    if state.front then
      hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:" .. state.front }))
    end
  end, { type = "oneshot", timeout = 1 })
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

function M.left(id)
  if workspaces[id] then
    workspaces[id].stacked = nil
    tell_collar("duo-" .. id, {})
  end
end

function M.set_up()
  hl.on("window.active", function(window)
    local state, index = duo_of(window)
    if state and index > 1 and state.front ~= window.address then
      state.front = window.address
      stack(tostring(window.workspace.id), state)
    end
  end)
end

return M
