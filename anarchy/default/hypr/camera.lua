-- The camera over an endless layout, which Roam draws the windows through.
-- Super + Z shows them all at once: an arrow picks one, Enter or a click goes to
-- it, and Escape goes back. Moved by hand it stays where it is put, and the
-- windows can be used there.
--
-- A layout takes part with a scene: a function that is given a workspace and
-- returns nothing if it isn't the layout's, or else a table with
--   boxes      where each window is, by an id of the layout's choosing
--   area       the part of the monitor the windows have to themselves
--   at         the id of the window in use
--   address    the address of the window with an id
--   neighbour  the id one step from another in a direction
--   go         brings a window into view at full size
--   let_go     what happens as a hand lets go at a point, near full size

local M = {}

local ROAM = "/usr/lib/roam/roam.so"
-- As long as windows take to move (looknfeel.lua), which the camera does with them.
local GLIDE = 303

local scenes = {}
local mapped = nil
local ready = false

function M.glide_time()
  return hl.get_config("animations.enabled") and GLIDE or 0
end

function M.inside(point, box)
  return point.x >= box.x and point.x < box.x + box.w and point.y >= box.y and point.y < box.y + box.h
end

-- Where the pointer is among the windows, which Roam may have drawn elsewhere.
function M.pointer()
  if hl.plugin.roam then
    local x, y = hl.plugin.roam.pointer()
    return { x = x, y = y }
  end
  return hl.get_cursor_pos()
end

-- Whether the camera is away from the plain view, and whether a hand has it.
function M.away()
  return mapped ~= nil
end

function M.free()
  return mapped ~= nil and mapped.free
end

local function look_through(zoom, x, y)
  local monitor = mapped.monitor
  hl.plugin.roam.show(monitor.name, zoom, x - monitor.x, y - monitor.y, M.glide_time(), mapped.free)
end

-- Puts a point among the windows in the middle, as near or far as it is now.
function M.centre(x, y)
  local area, monitor = mapped.scene.area, mapped.monitor
  local zoom = hl.plugin.roam.view()
  look_through(zoom, area.x + area.w / 2 - zoom * (x - monitor.x), area.y + area.h / 2 - zoom * (y - monitor.y))
end

local function fit()
  local scene, monitor = mapped.scene, mapped.monitor
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  for _, box in pairs(scene.boxes) do
    left, top = math.min(left, box.x), math.min(top, box.y)
    right, bottom = math.max(right, box.x + box.w), math.max(bottom, box.y + box.h)
  end
  local area = scene.area
  local zoom = math.min(0.85, 0.96 * area.w / (right - left), 0.96 * area.h / (bottom - top))
  look_through(zoom,
    area.x + area.w / 2 - zoom * ((left + right) / 2 - monitor.x),
    area.y + area.h / 2 - zoom * ((top + bottom) / 2 - monitor.y))
end

local function scene_of(workspace)
  for _, scene in ipairs(scenes) do
    local found = scene(workspace)
    if found then
      return found
    end
  end
end

local function open(free)
  local monitor = hl.get_active_monitor()
  local workspace = monitor and monitor.active_workspace
  local scene = hl.plugin.roam and workspace and not workspace.has_fullscreen and not monitor.active_special_workspace
    and scene_of(workspace)
  if not scene or not scene.boxes or not (free or next(scene.boxes)) then
    return false
  end
  mapped = {
    scene = scene, pick = scene.at, at = scene.at, free = free, keys = {}, workspace = workspace,
    no_warps = hl.get_config("cursor.no_warps"), monitor = { name = monitor.name, x = monitor.x, y = monitor.y },
  }
  -- Hyprland would send the pointer to where a window is, not where it's drawn.
  hl.config({ cursor = { no_warps = true } })
  return true
end

local function release_keys()
  for _, key in ipairs(mapped.keys) do
    key:remove()
  end
  mapped.keys = {}
end

function M.close()
  if not mapped then
    return
  end
  release_keys()
  hl.config({ cursor = { no_warps = mapped.no_warps } })
  hl.plugin.roam.hide(M.glide_time())
  mapped = nil
end

function M.focus(address)
  hl.dispatch(hl.dsp.focus({ window = "address:" .. address }))
end

-- The windows as they are now, for a layout that doesn't say when they change.
local function look_again()
  mapped.scene = scene_of(mapped.workspace) or mapped.scene
  return mapped.scene
end

-- Answers whether an arrow key was for the overview.
function M.pick(direction)
  if not mapped or mapped.free then
    return false
  end
  local scene = look_again()
  local id = scene.boxes[mapped.pick] and scene:neighbour(mapped.pick, direction) or not scene.boxes[mapped.pick] and scene.at
  if id and scene.boxes[id] then
    mapped.pick = id
    M.focus(scene:address(id))
  end
  return true
end

function M.go(id)
  local scene = look_again()
  id = id or mapped.pick
  id = scene.boxes[id] and id or scene.at
  if id and scene.boxes[id] then
    scene:go(id)
  else
    M.close()
  end
end

function M.go_to_pointer()
  local point = M.pointer()
  for id, box in pairs(look_again().boxes) do
    if M.inside(point, box) then
      return M.go(id)
    end
  end
end

function M.toggle()
  if mapped then
    return M.go(mapped.free and look_again().in_use or mapped.at)
  end
  if not open(false) then
    return
  end
  local function borrow(key, action, repeating)
    table.insert(mapped.keys, hl.bind(key, action, { repeating = repeating }))
  end
  for key, direction in pairs({ LEFT = "l", RIGHT = "r", UP = "u", DOWN = "d" }) do
    borrow(key, function() M.pick(direction) end, true)
  end
  borrow("RETURN", function() M.go() end)
  borrow("ESCAPE", M.toggle)
  borrow("mouse:272", M.go_to_pointer)
  fit()
end

-- A layout says so when it has moved its windows, or has a new one in use.
function M.changed(scene)
  if not mapped or mapped.scene ~= scene then
    return
  end
  if not mapped.free then
    fit()
  elseif mapped.at ~= scene.at then
    M.centre(scene.area.x + scene.area.w / 2, scene.area.y + scene.area.h / 2)
  end
  mapped.at = scene.at
end

-- Fits a window that opened during the overview into it.
function M.fit_again()
  if mapped and not mapped.free then
    look_again()
    fit()
  end
end

-- Roam calls these: as a hand takes the camera, at a click while it is away, and
-- as it is let go so near to full size that it goes the rest of the way.
function M.taken()
  if mapped then
    mapped.free = true
    release_keys()
  else
    open(true)
  end
end

function M.clicked(address)
  local active = hl.get_active_window()
  if not active or active.address ~= address then
    M.focus(address)
  end
end

function M.let_go(x, y)
  if mapped then
    look_again():let_go(x, y)
  end
end

function M.add_scene(scene)
  table.insert(scenes, scene)
  if ready then
    return
  end
  ready = true

  local file = io.open(ROAM, "r")
  if file then
    file:close()
    hl.plugin.load(ROAM)
  end
  if hl.plugin.roam then
    hl.plugin.roam.hide(0)
  end
  hl.on("workspace.active", function(workspace)
    if mapped and workspace and workspace.id ~= mapped.workspace.id then
      M.close()
    end
  end)
end

return M
