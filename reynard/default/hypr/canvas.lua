-- Canvas: an endless desk with floating windows on it, after driftwm.
--
-- The windows float as they do in the floating mode (workspace-modes.lua), and
-- may lie beyond the edges of the screen. At full size the camera is always at
-- rest: once a hand lets go of it the windows are moved over instead, so menus
-- open where they should and nothing has to be drawn twice.

local camera = require("default.hypr.camera")
local session = require("default.hypr.session")

local M = {}

local GAP = 24
local TITLEBAR = 30
local STEP = 80
local FLOATED_TAG = "reynard-mode-floated"

-- Whether a workspace is a canvas: workspace-modes.lua knows.
local is_canvas = function() return false end
local ready = false
-- Where each window is, for while it is fullscreen.
local known = {}

function M.is(id)
  return is_canvas(id)
end

-- The part of a screen that windows have, inside the bar.
local function area_of(monitor)
  local width, height = monitor.width / monitor.scale, monitor.height / monitor.scale
  if (monitor.transform or 0) % 2 == 1 then
    width, height = height, width
  end
  local reserved = type(monitor.reserved) == "table" and monitor.reserved or {}
  return {
    x = monitor.x + (reserved.left or 0), y = monitor.y + (reserved.top or 0),
    w = width - (reserved.left or 0) - (reserved.right or 0), h = height - (reserved.top or 0) - (reserved.bottom or 0),
  }
end

M.area_of = area_of

local function lies_on(window)
  return window and window.mapped and window.floating and not window.pinned and (window.fullscreen or 0) == 0
    and window.workspace and is_canvas(window.workspace.id)
end

local function box_of(window)
  return { x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y }
end

local function middle(box)
  return box.x + box.w / 2, box.y + box.h / 2
end

local function within(box, area)
  return box.x >= area.x and box.y >= area.y and box.x + box.w <= area.x + area.w and box.y + box.h <= area.y + area.h
end

-- What is nearest one way: what is more to the side than ahead is another way.
-- Looking any wider leaves windows that no arrow ever gets to.
function M.neighbour(boxes, id, direction)
  local x, y = middle(boxes[id])
  local best, best_distance
  for other, box in pairs(boxes) do
    local to_x, to_y = middle(box)
    local ahead, aside = to_x - x, math.abs(to_y - y)
    if direction == "u" or direction == "d" then
      ahead, aside = to_y - y, math.abs(to_x - x)
    end
    if direction == "l" or direction == "u" then
      ahead = -ahead
    end
    local distance = ahead ^ 2 + aside ^ 2
    if other ~= id and ahead > 0 and aside <= ahead and (not best or distance < best_distance) then
      best, best_distance = other, distance
    end
  end
  return best
end

-- A place for a window of a size that covers no other: near a point, but near the
-- middle of the others as well, or they would end up in one long row. Near is in
-- screens rather than pixels, so the desk grows in the shape of the screen.
function M.free_spot(boxes, w, h, x, y, area)
  local function covers(spot)
    for _, box in pairs(boxes) do
      if spot.x < box.x + box.w + GAP and box.x < spot.x + w + GAP
        and spot.y - TITLEBAR < box.y + box.h + GAP and box.y - TITLEBAR < spot.y + h + GAP then
        return true
      end
    end
  end

  local count, desk_x, desk_y = 0, 0, 0
  for _, box in pairs(boxes) do
    local box_x, box_y = middle(box)
    count, desk_x, desk_y = count + 1, desk_x + box_x, desk_y + box_y
  end
  desk_x, desk_y = count > 0 and desk_x / count or x, count > 0 and desk_y / count or y

  local best, best_distance
  local function try(spot_x, spot_y)
    local spot = { x = math.floor(spot_x + 0.5), y = math.floor(spot_y + 0.5) }
    local at_x, at_y = middle({ x = spot.x, y = spot.y, w = w, h = h })
    local distance = math.abs(at_x - x) / area.w + math.abs(at_y - y) / area.h
      + 0.9 * math.sqrt(((at_x - desk_x) / area.w) ^ 2 + ((at_y - desk_y) / area.h) ^ 2)
    if (not best or distance < best_distance) and not covers(spot) then
      best, best_distance = spot, distance
    end
  end

  local in_line_x, in_line_y = { x - w / 2 }, { y - h / 2 }
  for _, box in pairs(boxes) do
    table.insert(in_line_x, box.x + box.w + GAP + 1)
    table.insert(in_line_x, box.x - w - GAP - 1)
    table.insert(in_line_x, box.x)
    table.insert(in_line_y, box.y + box.h + GAP + TITLEBAR + 1)
    table.insert(in_line_y, box.y - h - GAP - TITLEBAR - 1)
    table.insert(in_line_y, box.y)
  end
  for _, spot_x in ipairs(in_line_x) do
    for _, spot_y in ipairs(in_line_y) do
      try(spot_x, spot_y)
    end
  end
  return best
end

-- Moves the desk under the camera, and the camera with it, so nothing is seen to
-- happen; and then the camera comes to rest, which is seen as the whole move.
local function rest_at(workspace, x, y)
  local monitor = workspace.monitor
  local area = area_of(monitor)
  local by_x, by_y = math.floor(area.x + area.w / 2 - x + 0.5), math.floor(area.y + area.h / 2 - y + 0.5)

  local animated = hl.get_config("animations.enabled")
  local glide = camera.glide_time()
  local zoom, at_x, at_y = 1, 0, 0
  if hl.plugin.roam then
    zoom, at_x, at_y = hl.plugin.roam.view()
  end
  if by_x ~= 0 or by_y ~= 0 then
    hl.config({ animations = { enabled = false } })
    for _, window in ipairs(hl.get_workspace_windows(tostring(workspace.id))) do
      if lies_on(window) then
        hl.dispatch(hl.dsp.window.move({ x = by_x, y = by_y, relative = true, window = window }))
      end
    end
    hl.config({ animations = { enabled = animated } })
    session.desk_moved(workspace.id, by_x, by_y)
  end

  camera.close()
  if hl.plugin.roam then
    hl.plugin.roam.show(monitor.name, zoom, at_x - zoom * by_x, at_y - zoom * by_y, 0, false)
    hl.plugin.roam.hide(glide)
  end
end

local Scene = {}
Scene.__index = Scene

function Scene:address(id)
  return id
end

function Scene:neighbour(id, direction)
  return M.neighbour(self.boxes, id, direction)
end

function Scene:go(id)
  rest_at(self.workspace, middle(self.boxes[id]))
  camera.focus(id)
end

function Scene:let_go(x, y)
  rest_at(self.workspace, x, y)
end

local function scene(workspace)
  if not workspace or not is_canvas(workspace.id) or not workspace.monitor then
    return nil
  end
  local made = setmetatable({ workspace = workspace, area = area_of(workspace.monitor), boxes = {} }, Scene)
  local active = hl.get_active_window()
  for _, window in ipairs(hl.get_workspace_windows(tostring(workspace.id))) do
    if lies_on(window) then
      made.boxes[window.address] = box_of(window)
      if not made.at or active and active.address == window.address then
        made.at = window.address
      end
    end
  end
  made.in_use = made.at
  return made
end

-- Brings a window into view, unless it is in view already.
local function reveal(window, box)
  local workspace = window.workspace
  if camera.free() then
    camera.centre(middle(box))
  elseif not camera.away() and not within(box, area_of(workspace.monitor)) then
    rest_at(workspace, middle(box))
  end
end

local function active_on_canvas()
  local window = hl.get_active_window()
  return lies_on(window) and window or nil
end

-- These answer whether the window in use is on a canvas, and so whether they did
-- what was asked.
function M.focus(direction)
  local window = active_on_canvas()
  if not window then
    return false
  end
  local boxes = scene(window.workspace).boxes
  local id = M.neighbour(boxes, window.address, direction)
  if id then
    reveal(window, boxes[id])
    camera.focus(id)
  elseif #hl.get_monitors() > 1 and hl.get_monitor(direction) then
    hl.dispatch(hl.dsp.focus({ monitor = direction }))
  end
  return true
end

function M.move(direction)
  local window = active_on_canvas()
  if not window then
    return false
  end
  local x = direction == "l" and -STEP or direction == "r" and STEP or 0
  local y = direction == "u" and -STEP or direction == "d" and STEP or 0
  hl.dispatch(hl.dsp.window.move({ x = x, y = y, relative = true, window = window }))
  session.changed()
  return true
end

-- For the next session, the windows the mode floats. The desk is moved under the
-- camera, so places are kept from a point on it that moves along.
local function remember(window, id)
  if not is_canvas(id) or not window.floating or not o.has_tag(window, FLOATED_TAG) then
    return nil
  end
  if (window.fullscreen or 0) == 0 then
    local desk = session.desk(id)
    known[window.address] = { on = "canvas", x = window.at.x - desk.x, y = window.at.y - desk.y, w = window.size.x, h = window.size.y }
  end
  return known[window.address]
end

local function take_remembered(window)
  local kept = session.take("canvas", window.workspace.id, window)
  local x, y, w, h = tonumber(kept and kept.x), tonumber(kept and kept.y), tonumber(kept and kept.w), tonumber(kept and kept.h)
  if x and y and w and h then
    local desk = session.desk(window.workspace.id)
    return { x = x + desk.x, y = y + desk.y, w = w, h = h }
  end
end

-- The desk where it was as the session began. With its windows back from the last one,
-- that is what was looked at then. Or where it was at another time, as `x` and `y`.
function M.look_back(id, x, y)
  local workspace, desk = hl.get_workspace(tostring(id)), session.desk(id)
  x, y = desk.x - (x or 0), desk.y - (y or 0)
  if workspace and workspace.monitor and is_canvas(id) and (x ~= 0 or y ~= 0) then
    local area = area_of(workspace.monitor)
    rest_at(workspace, area.x + area.w / 2 + x, area.y + area.h / 2 + y)
  end
end

-- A window the mode opened goes back to where it was left in the last session, or
-- else where it covers nothing, near what is looked at.
function M.opened(window)
  -- reopen.lua puts back what it opens.
  if not lies_on(window) or session.claimed(window) then
    return
  end
  local before = take_remembered(window)
  if before then
    local at = "address:" .. window.address
    hl.dispatch(hl.dsp.window.resize({ x = before.w, y = before.h, relative = false, window = at }))
    hl.dispatch(hl.dsp.window.move({ x = before.x, y = before.y, relative = false, window = at }))
    reveal(window, before)
    camera.fit_again()
    return
  end
  local boxes, box = scene(window.workspace).boxes, box_of(window)
  boxes[window.address] = nil
  local area = area_of(window.workspace.monitor)
  local x, y = area.x + area.w / 2, area.y + area.h / 2
  if hl.plugin.roam then
    local zoom, at_x, at_y = hl.plugin.roam.view()
    local monitor = window.workspace.monitor
    x, y = (x - monitor.x - at_x) / zoom + monitor.x, (y - monitor.y - at_y) / zoom + monitor.y
  end
  local spot = M.free_spot(boxes, box.w, box.h, x, y, area)
  if spot then
    hl.dispatch(hl.dsp.window.move({ x = spot.x, y = spot.y, relative = false, window = window }))
    box.x, box.y = spot.x, spot.y
  end
  reveal(window, box)
  camera.fit_again()
end

-- What lies beyond the screen comes back onto it when the canvas ends.
function M.ended(workspace)
  camera.close()
  local step = 0
  for _, window in ipairs(hl.get_workspace_windows(workspace)) do
    if window.floating and window.monitor and (window.fullscreen or 0) == 0 then
      local box, area = box_of(window), area_of(window.monitor)
      if not within(box, area) then
        hl.dispatch(hl.dsp.window.move({
          x = math.floor(math.max(area.x, area.x + (area.w - box.w) / 2 + step)),
          y = math.floor(math.max(area.y + TITLEBAR, area.y + (area.h - box.h) / 2 + step)),
          relative = false,
          window = window,
        }))
        step = (step + 36) % 144
      end
    end
  end
end

-- Called with the modes as they change: which workspaces are a canvas, or, when
-- a canvas is the default, which aren't.
function M.set(default, workspaces, check)
  is_canvas = check
  if not ready and (default or #workspaces > 0) then
    ready = true
    camera.add_scene(scene)
    session.describe(remember)
    hl.on("window.close", function(window)
      known[window.address] = nil
    end)
    -- Focus from elsewhere, such as the dock or Alt + Tab, brings the view along.
    hl.on("window.active", function(window)
      if lies_on(window) and not camera.away() then
        local box = box_of(window)
        local x, y = middle(box)
        if not camera.inside({ x = x, y = y }, area_of(window.workspace.monitor)) and not camera.inside(camera.pointer(), box) then
          rest_at(window.workspace, x, y)
        end
      end
    end)
  end
  if hl.plugin and hl.plugin.roam then
    hl.plugin.roam.canvases(default, table.unpack(workspaces))
  end
end

return M
