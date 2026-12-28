-- Atlas: an endless grid of tiled windows, with the screen as a view onto it.
--
-- Every window has a cell of its own, and keeps it. A column is as wide, and a
-- row as tall, as it was last made, a little less than the screen to begin
-- with, so the edges of the neighbours show. The view rests on one window and
-- moves when the keyboard, a click or a new window asks for another.
--
-- After kirollosatef/hyprscroll2d (MIT), which showed that a Lua layout can
-- scroll both ways.

local paths = require("default.hypr.paths")

local M = {}

local ROAM = "/usr/lib/roam/roam.so"
-- As long as windows take to move (looknfeel.lua), which the map does with them.
local GLIDE = 303
local CELLS_FILE = paths.state_home .. "/anarchy/atlas-cells"
-- The share of the screen a column or row takes when it isn't the only one.
local SHARE = 0.92
local MIN_SHARE, MAX_SHARE = 0.2, 1
local STEPS = {
  l = { axis = "col", by = -1 }, r = { axis = "col", by = 1 },
  u = { axis = "row", by = -1 }, d = { axis = "row", by = 1 },
}

local workspaces = {}
local held, mapped, saved_text = nil, nil, nil

function M.new_state()
  return { cells = {}, col = {}, row = {}, at = nil }
end

local function at_cell(state, col, row, except)
  for id, cell in pairs(state.cells) do
    if id ~= except and cell.col == col and cell.row == row then
      return id
    end
  end
end

-- The columns or rows in use, in order.
local function bands(state, axis)
  local seen, list = {}, {}
  for _, cell in pairs(state.cells) do
    if not seen[cell[axis]] then
      seen[cell[axis]] = true
      table.insert(list, cell[axis])
    end
  end
  table.sort(list)
  return list
end

-- Closes up columns and rows with nothing left in them, so the view never
-- crosses empty space to get somewhere.
local function close_up(state)
  for _, axis in ipairs({ "col", "row" }) do
    local number, sizes = {}, {}
    for index, band in ipairs(bands(state, axis)) do
      number[band] = index
      sizes[index] = state[axis][band]
    end
    for _, cell in pairs(state.cells) do
      cell[axis] = number[cell[axis]]
    end
    state[axis] = sizes
  end
end

-- What is nearest one way: straight ahead first, then the least to the side.
-- With `line_first` it is the nearest column or row that counts most.
local function nearest(cells, from, direction, line_first)
  local step = STEPS[direction]
  local across = step.axis == "col" and "row" or "col"
  local best, best_score
  for id, cell in pairs(cells) do
    local ahead = (cell[step.axis] - from[step.axis]) * step.by
    local aside = math.abs(cell[across] - from[across])
    if ahead > 0 then
      local score = line_first and { ahead, aside, cell[across] } or { aside, ahead, cell[across] }
      local by = 1
      while best and by < 3 and score[by] == best_score[by] do
        by = by + 1
      end
      if not best or score[by] < best_score[by] then
        best, best_score = id, score
      end
    end
  end
  return best, best and math.abs(cells[best][step.axis] - from[step.axis])
end

-- The windows the arrow keys never get to from here when each goes to the
-- nearest: now and then one sits askew of all the others, and is passed over.
local function passed_over(state, from)
  local left, queue = {}, { from }
  for id, cell in pairs(state.cells) do
    if cell.col ~= from.col or cell.row ~= from.row then
      left[id] = cell
    end
  end
  for _, cell in ipairs(queue) do
    for direction in pairs(STEPS) do
      local id = nearest(state.cells, cell, direction)
      if id and left[id] then
        table.insert(queue, left[id])
        left[id] = nil
      end
    end
  end
  return left
end

-- Where an arrow key leads. Left and right stop at a passed-over window on the
-- way; if up and down did too, they could cut off another in its place.
function M.neighbour(state, from, direction)
  local best, ahead = nearest(state.cells, from, direction)
  if STEPS[direction].axis == "col" then
    local missed, missed_ahead = nearest(passed_over(state, from), from, direction, true)
    if missed and (not best or missed_ahead < ahead) then
      return missed
    end
  end
  return best
end

-- Brings the cells in line with the windows there are. A new one goes in the
-- first free cell to the right of the one in use, and the view goes with it.
-- `keep` has those whose cells wait for them, though they aren't laid out now.
function M.sync(state, ids, active, keep)
  local present, closed = setmetatable({}, { __index = keep }), nil
  for _, id in ipairs(ids) do
    present[id] = true
  end
  for id, cell in pairs(state.cells) do
    if not present[id] then
      if state.at == id then
        closed = cell
      end
      state.cells[id] = nil
    end
  end

  if closed then
    state.at = state.cells[active] and active or nil
    if not state.at then
      local near
      for id, cell in pairs(state.cells) do
        local distance = math.abs(cell.col - closed.col) + math.abs(cell.row - closed.row)
          + cell.col / 1000 + cell.row / 100000
        if not near or distance < near then
          state.at, near = id, distance
        end
      end
    end
  end

  for _, id in ipairs(ids) do
    if not state.cells[id] then
      local beside = state.cells[active] or state.cells[state.at]
      local col, row = beside and beside.col + 1 or 1, beside and beside.row or 1
      while at_cell(state, col, row) do
        col = col + 1
      end
      state.cells[id] = { col = col, row = row }
      state.at = id
    end
  end
  close_up(state)
end

-- Into the next cell over: free, it is taken, and otherwise the two trade.
function M.shift(state, id, direction)
  local step, cell = STEPS[direction], state.cells[id]
  local to = { col = cell.col, row = cell.row }
  to[step.axis] = to[step.axis] + step.by
  local other = at_cell(state, to.col, to.row)
  if other then
    state.cells[other] = cell
  end
  state.cells[id] = to
  close_up(state)
end

-- Where each column or row begins and how long it is, with the one looked at
-- in the middle, or against the edge when nothing is beyond it.
local function spans(state, axis, from, length)
  local list, spans, total = bands(state, axis), {}, 0
  local looked_at = state.cells[state.at]
  for _, band in ipairs(list) do
    local size = math.floor(length * (state[axis][band] or (#list > 1 and SHARE or 1)) + 0.5)
    spans[band] = { at = total, size = size }
    total = total + size
  end
  local start = (length - total) / 2
  if total > length and looked_at then
    local span = spans[looked_at[axis]]
    start = math.min(0, math.max(length - total, (length - span.size) / 2 - span.at))
  end
  for _, span in pairs(spans) do
    span.at = math.floor(from + start + span.at + 0.5)
  end
  return spans
end

function M.boxes(state, area)
  local cols, rows = spans(state, "col", area.x, area.w), spans(state, "row", area.y, area.h)
  local boxes = {}
  for id, cell in pairs(state.cells) do
    local col, row = cols[cell.col], rows[cell.row]
    boxes[id] = { x = col.at, y = row.at, w = col.size, h = row.size }
  end
  return boxes
end

function M.resize_band(state, axis, band, share)
  state[axis][band] = math.max(MIN_SHARE, math.min(MAX_SHARE, share))
end

-- The cells outlast a config reload but not Hyprland, whose window addresses
-- they are kept under.
local function save()
  local lines = {}
  for id, state in pairs(workspaces) do
    for window, cell in pairs(state.cells) do
      table.insert(lines, string.format("%s\tcell\t%s\t%d\t%d\n", id, window, cell.col, cell.row))
    end
    for _, axis in ipairs({ "col", "row" }) do
      for band, share in pairs(state[axis]) do
        table.insert(lines, string.format("%s\t%s\t%d\t%.4f\n", id, axis, band, share))
      end
    end
    if state.at then
      table.insert(lines, string.format("%s\tat\t%s\n", id, state.at))
    end
  end
  table.sort(lines)
  local text = (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "") .. "\n" .. table.concat(lines)
  if text == saved_text then
    return
  end

  -- Renamed into place, so a full disk leaves the old cells, not half a file.
  local file = io.open(CELLS_FILE .. ".new", "w")
  if not file then
    return
  end
  local written = file:write(text)
  if file:close() and written and os.rename(CELLS_FILE .. ".new", CELLS_FILE) then
    saved_text = text
  end
end

local function load()
  local file = io.open(CELLS_FILE, "r")
  if not file then
    return
  end
  if file:read("l") == (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "") then
    for line in file:lines() do
      local id, kind, first, second, third = line:match("^(%S+)\t(%l+)\t(%S+)\t?(%S*)\t?(%S*)$")
      if id then
        workspaces[id] = workspaces[id] or M.new_state()
        if kind == "cell" and tonumber(second) and tonumber(third) then
          workspaces[id].cells[first] = { col = math.tointeger(tonumber(second)), row = math.tointeger(tonumber(third)) }
        elseif kind == "at" then
          workspaces[id].at = first
        elseif (kind == "col" or kind == "row") and tonumber(first) and tonumber(second) then
          M.resize_band(workspaces[id], kind, math.tointeger(tonumber(first)), tonumber(second))
        end
      end
    end
  end
  file:close()
end

-- A group is one tile whichever of its windows shows, so it goes by its first.
local function id_of(window)
  local members = window and window.group and window.group.members
  local first = type(members) == "table" and members[1] or window
  return first and first.address
end

local function on_atlas(window)
  local state = window and not window.floating and window.workspace and workspaces[tostring(window.workspace.id)]
  if state and window.workspace.tiled_layout == "lua:atlas" then
    local id = id_of(window)
    if state.cells[id] then
      return state, id
    end
  end
end

local function lay_out_again()
  hl.dispatch(hl.dsp.layout("refresh"))
end

local function inside(point, box)
  return point.x >= box.x and point.x < box.x + box.w and point.y >= box.y and point.y < box.y + box.h
end

-- Where the pointer is among the windows, which Roam may have drawn elsewhere.
local function pointer()
  if hl.plugin.roam then
    local x, y = hl.plugin.roam.pointer()
    return { x = x, y = y }
  end
  return hl.get_cursor_pos()
end

local function under_pointer()
  local monitor = hl.get_monitor_at_cursor()
  local workspace = monitor and (monitor.active_special_workspace or monitor.active_workspace)
  local state = workspace and workspace.tiled_layout == "lua:atlas" and not workspace.has_fullscreen
    and workspaces[tostring(workspace.id)]
  local point = pointer()
  if state and state.boxes and (mapped or inside(point, state.area)) then
    for id, box in pairs(state.boxes) do
      if state.cells[id] and inside(point, box) then
        return state, id, point
      end
    end
  end
end

local function look_at(state, id)
  if state.at ~= id then
    state.at = id
    lay_out_again()
  end
end

-- These answer whether the window in use is on an Atlas workspace, and so
-- whether they did what was asked.
function M.focus(direction)
  if mapped and not mapped.free then
    return M.pick(direction)
  end
  local state, id = on_atlas(hl.get_active_window())
  local next_id = state and M.neighbour(state, state.cells[id], direction)
  if not next_id then
    return false
  end
  look_at(state, next_id)
  local target = state.windows[next_id]
  hl.dispatch(hl.dsp.focus({ window = "address:" .. target }))
  return true
end

function M.move(direction)
  local state, id = on_atlas(hl.get_active_window())
  if not state then
    return false
  end
  M.shift(state, id, direction)
  state.at = id
  lay_out_again()
  return true
end

function M.resize(x, y)
  local state, id = on_atlas(hl.get_active_window())
  if not state then
    return false
  end
  local cell, box = state.cells[id], state.boxes[id]
  if x ~= 0 then
    M.resize_band(state, "col", cell.col, (box.w + x) / state.area.w)
  end
  if y ~= 0 then
    M.resize_band(state, "row", cell.row, (box.h + y) / state.area.h)
  end
  state.at = id
  lay_out_again()
  return true
end

-- The camera, which Roam draws the windows through. Super + Z shows them all at
-- once: an arrow picks one, Enter or a click goes to it, and Escape goes back.
-- Moved by hand it stays where it is put, and the windows can be used there.
local function glide_time()
  return hl.get_config("animations.enabled") and GLIDE or 0
end

local function look_through(state, zoom, x, y)
  local monitor = mapped.monitor
  hl.plugin.roam.show(monitor.name, zoom, x - monitor.x, y - monitor.y, glide_time(), mapped.free)
end

local function fit(state)
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  for _, box in pairs(state.boxes) do
    left, top = math.min(left, box.x), math.min(top, box.y)
    right, bottom = math.max(right, box.x + box.w), math.max(bottom, box.y + box.h)
  end
  local area, monitor = state.area, mapped.monitor
  local zoom = math.min(0.85, 0.96 * area.w / (right - left), 0.96 * area.h / (bottom - top))
  look_through(state, zoom,
    area.x + area.w / 2 - zoom * ((left + right) / 2 - monitor.x),
    area.y + area.h / 2 - zoom * ((top + bottom) / 2 - monitor.y))
end

-- The layout has already put the window looked at in the middle, or as near as
-- the edge lets it, so the camera only has to face straight ahead.
local function face(state)
  local area, monitor = state.area, mapped.monitor
  local zoom = hl.plugin.roam.zoom() or 1
  look_through(state, zoom,
    area.x + area.w / 2 - zoom * (area.x + area.w / 2 - monitor.x),
    area.y + area.h / 2 - zoom * (area.y + area.h / 2 - monitor.y))
end

local function open_camera(free)
  local monitor = hl.get_active_monitor()
  local workspace = monitor and monitor.active_workspace
  local state = workspace and workspace.tiled_layout == "lua:atlas" and not workspace.has_fullscreen
    and not monitor.active_special_workspace and workspaces[tostring(workspace.id)]
  if not (hl.plugin.roam and state and state.boxes and next(state.cells)) then
    return
  end
  mapped = {
    state = state, pick = state.at, at = state.at, free = free, keys = {}, workspace = workspace.id,
    no_warps = hl.get_config("cursor.no_warps"), monitor = { name = monitor.name, x = monitor.x, y = monitor.y },
  }
  -- Hyprland would send the pointer to where a window is, not where it's drawn.
  hl.config({ cursor = { no_warps = true } })
  return state
end

local function release_keys()
  for _, key in ipairs(mapped.keys) do
    key:remove()
  end
  mapped.keys = {}
end

local function close_camera()
  release_keys()
  hl.config({ cursor = { no_warps = mapped.no_warps } })
  hl.plugin.roam.hide(glide_time())
  mapped = nil
end

local function focus_id(state, id)
  hl.dispatch(hl.dsp.focus({ window = "address:" .. state.windows[id] }))
end

function M.pick(direction)
  local state = mapped.state
  local cell = state.cells[mapped.pick]
  local id = cell and M.neighbour(state, cell, direction) or not cell and state.at
  if id and state.windows[id] then
    mapped.pick = id
    focus_id(state, id)
  end
  return true
end

function M.go(id)
  local state = mapped.state
  id = state.cells[id or mapped.pick] and (id or mapped.pick) or state.at
  close_camera()
  if id and state.windows[id] then
    state.at = id
    lay_out_again()
    focus_id(state, id)
  end
end

function M.go_to_pointer()
  local point = pointer()
  for id, box in pairs(mapped.state.boxes) do
    if inside(point, box) then
      return M.go(id)
    end
  end
end

function M.toggle_map()
  if mapped then
    local active = mapped.free and id_of(hl.get_active_window())
    return M.go(active and mapped.state.cells[active] and active or mapped.state.at)
  end
  local state = open_camera(false)
  if not state then
    return
  end
  local function borrow(key, action)
    table.insert(mapped.keys, hl.bind(key, action, { repeating = key ~= "RETURN" and key ~= "ESCAPE" and key ~= "mouse:272" }))
  end
  for key, direction in pairs({ LEFT = "l", RIGHT = "r", UP = "u", DOWN = "d" }) do
    borrow(key, function() M.pick(direction) end)
  end
  borrow("RETURN", function() M.go() end)
  borrow("ESCAPE", M.toggle_map)
  borrow("mouse:272", M.go_to_pointer)
  fit(state)
end

-- Roam calls these: as a hand takes the camera, at a click while it is away, and
-- as it is let go so near to full size that it goes the rest of the way.
function M.camera_taken()
  if mapped then
    mapped.free = true
    release_keys()
  else
    open_camera(true)
  end
end

function M.camera_clicked(address)
  local active = hl.get_active_window()
  if not active or active.address ~= address then
    hl.dispatch(hl.dsp.focus({ window = "address:" .. address }))
  end
end

function M.camera_let_go(x, y)
  local nearest, distance
  for id, box in pairs(mapped and mapped.state.boxes or {}) do
    local away = math.abs(box.x + box.w / 2 - x) + math.abs(box.y + box.h / 2 - y)
    if not nearest or away < distance then
      nearest, distance = id, away
    end
  end
  if nearest then
    M.go(nearest)
  end
end

local function set_up_camera()
  local file = io.open(ROAM, "r")
  if file then
    file:close()
    hl.plugin.load(ROAM)
  end
  if hl.plugin.roam then
    hl.plugin.roam.hide(0)
  end
  hl.on("workspace.active", function(workspace)
    if mapped and workspace and workspace.id ~= mapped.workspace then
      close_camera()
    end
  end)
end

-- A window held by the mouse, to be moved or resized.
function M.hold(kind)
  held = nil
  local state, id, point = under_pointer()
  if state then
    local box = state.boxes[id]
    held = {
      kind = kind, state = state, id = id, from = point, w = box.w, h = box.h,
      x_by = point.x >= box.x + box.w / 2 and 1 or -1, y_by = point.y >= box.y + box.h / 2 and 1 or -1,
    }
  end
end

local function follow_pointer()
  local point, cell = pointer(), held.state.cells[held.id]
  local x, y = (point.x - held.from.x) * held.x_by, (point.y - held.from.y) * held.y_by
  if cell and (held.x or math.abs(x) >= 4) then
    held.x = true
    M.resize_band(held.state, "col", cell.col, (held.w + x) / held.state.area.w)
  end
  if cell and (held.y or math.abs(y) >= 4) then
    held.y = true
    M.resize_band(held.state, "row", cell.row, (held.h + y) / held.state.area.h)
  end
end

function M.let_go()
  local let = held
  if not let then
    return
  end
  if let.kind == "resize" then
    follow_pointer()
  else
    local state, over = under_pointer()
    if state == let.state and over ~= let.id then
      state.cells[over], state.cells[let.id] = state.cells[let.id], state.cells[over]
    end
    let.state.at = let.id
  end
  held = nil
  lay_out_again()
end

local function recalculate(ctx)
  local first = ctx.targets[1] and ctx.targets[1].window
  if not first or not first.workspace then
    return
  end
  local key = tostring(first.workspace.id)
  local state = workspaces[key] or M.new_state()
  workspaces[key] = state

  local ids, targets, active = {}, {}, nil
  state.windows = {}
  for _, target in ipairs(ctx.targets) do
    local id = id_of(target.window)
    if id then
      table.insert(ids, id)
      targets[id] = target
      state.windows[id] = target.window.address
      if target.window.active then
        active = id
      end
    end
  end

  local mine = held and held.state == state
  if mine and held.kind == "resize" then
    follow_pointer()
  end
  -- A config reload and a change of layout hand the windows over one at a time,
  -- so one that is missing has only gone if the workspace doesn't have it.
  local keep = {}
  for _, window in ipairs(hl.get_workspace_windows(key)) do
    if window.mapped and not window.floating then
      keep[id_of(window)] = true
    end
  end
  if mine and held.kind == "move" then
    keep[held.id] = true
  end
  M.sync(state, ids, active, keep)
  if not state.cells[state.at] then
    state.at = active or ids[1]
  end
  state.area = { x = ctx.area.x, y = ctx.area.y, w = ctx.area.w, h = ctx.area.h }
  state.boxes = M.boxes(state, state.area)
  for id, target in pairs(targets) do
    target:place(state.boxes[id])
  end
  if not mine then
    save()
  end
  if mapped and mapped.state == state and not held then
    if not mapped.free then
      fit(state)
    elseif mapped.at ~= state.at then
      face(state)
    end
    mapped.at = state.at
  end
end

-- Focus that came from elsewhere, such as the dock or Alt + Tab, brings the
-- view along. The pointer passing over a neighbour's edge doesn't, or the
-- desktop would run off under it.
local function focused(window)
  local state, id = on_atlas(window)
  if not state or not state.boxes or state.at == id or held or mapped then
    return
  end
  local point, box = pointer(), state.boxes[id]
  if not (box and inside(point, box) and inside(point, state.area)) then
    look_at(state, id)
  end
end

function M.set_up()
  load()
  hl.layout.register("atlas", {
    recalculate = recalculate,
    -- Any message is a reason to lay the windows out again, and nothing more.
    layout_msg = function()
      return true
    end,
  })
  set_up_camera()
  hl.on("window.active", focused)
  hl.bind("mouse:272", function()
    local state, id = under_pointer()
    local window = hl.get_active_window()
    if state and not mapped and window and id_of(window) == id then
      look_at(state, id)
    end
  end, { non_consuming = true, release = true })
end

return M
