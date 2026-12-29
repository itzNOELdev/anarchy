-- Atlas: an endless grid of tiled windows, with the screen as a view onto it.
--
-- Every window has a cell of its own, and keeps it. A column is as wide, and a
-- row as tall, as it was last made, a little less than the screen to begin
-- with, so the edges of the neighbours show. The view rests on one window and
-- moves when the keyboard, a click or a new window asks for another.
--
-- After kirollosatef/hyprscroll2d (MIT), which showed that a Lua layout can
-- scroll both ways.

local camera = require("default.hypr.camera")
local paths = require("default.hypr.paths")

local M = {}

local CELLS_FILE = paths.state_home .. "/anarchy/atlas-cells"
-- The share of the screen a column or row takes when it isn't the only one.
local SHARE = 0.92
local MIN_SHARE, MAX_SHARE = 0.2, 1
-- How many logins a window is waited for.
local LOGINS = 3
local inside, pointer = camera.inside, camera.pointer
local STEPS = {
  l = { axis = "col", by = -1 }, r = { axis = "col", by = 1 },
  u = { axis = "row", by = -1 }, d = { axis = "row", by = 1 },
}

local workspaces = {}
local held, saved_text = nil, nil
-- While logging out closes every window, what was saved stays as it is.
local leaving = false
-- Unused in this session, it has not even been read.
local loaded = false

function M.new_state()
  return { cells = {}, col = {}, row = {}, at = nil, waiting = {} }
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

-- Where a window goes that was here as the last session ended. Those come back in
-- any order, and only some of them may, so it is put in order among the ones that
-- have: into their column or row if it was in it, or else between them.
local function take_back(state, class)
  for index, place in ipairs(class and state.waiting or {}) do
    if place.class == class then
      local cell = { was = { col = place.col, row = place.row } }
      for _, axis in ipairs({ "col", "row" }) do
        local same, before, after
        for _, other in pairs(state.cells) do
          local was = other.was and other.was[axis]
          if was == place[axis] then
            same = other[axis]
          elseif was and was < place[axis] then
            before = math.max(before or other[axis], other[axis])
          elseif was then
            after = math.min(after or other[axis], other[axis])
          end
        end
        if not (same or before or after) and next(state.cells) then
          return
        end
        cell[axis] = same or before and before + 0.5 or after and after - 0.5 or 1
        if not same then
          state[axis][cell[axis]] = place[axis .. "_share"]
        end
      end
      while at_cell(state, cell.col, cell.row) do
        cell.col = cell.col + 0.25
      end
      table.remove(state.waiting, index)
      return cell
    end
  end
end

-- Brings the cells in line with the windows there are. A new one goes in the
-- first free cell to the right of the one in use, and the view goes with it.
-- One whose class was here in the last session goes back to its place.
-- `keep` has those whose cells wait for them, though they aren't laid out now.
function M.sync(state, ids, active, keep, classes)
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
      local cell = take_back(state, classes and classes[id])
      if cell then
        state.cells[id] = cell
        close_up(state)
      else
        local beside = state.cells[active] or state.cells[state.at]
        local col, row = beside and beside.col + 1 or 1, beside and beside.row or 1
        while at_cell(state, col, row) do
          col = col + 1
        end
        state.cells[id] = { col = col, row = row }
      end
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

-- The cells are kept under window addresses, which outlast a config reload but not
-- Hyprland. The next session goes by the class of each window.
local function save()
  if leaving or not loaded then
    return
  end
  local lines = {}
  for id, state in pairs(workspaces) do
    for window, cell in pairs(state.cells) do
      table.insert(lines, string.format("%s\tcell\t%s\t%d\t%d\n", id, window, cell.col, cell.row))
      if cell.was then
        table.insert(lines, string.format("%s\twas\t%s\t%d\t%d\n", id, window, cell.was.col, cell.was.row))
      end
      if cell.class then
        table.insert(lines, string.format("%s\tapp\t%d\t%d\t%.4f\t%.4f\t0\t%s\n", id, cell.col, cell.row,
          state.col[cell.col] or 0, state.row[cell.row] or 0, cell.class))
      end
    end
    for _, place in ipairs(state.waiting) do
      table.insert(lines, string.format("%s\twaiting\t%d\t%d\t%.4f\t%.4f\t%d\t%s\n", id, place.col, place.row,
        place.col_share or 0, place.row_share or 0, place.age, place.class))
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
  loaded = true
  local file = io.open(CELLS_FILE, "r")
  if not file then
    return
  end
  local same = file:read("l") == (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "")
  for line in file:lines() do
    local id, kind, col, row, col_share, row_share, age, class = line:match("^(%S+)\t(%l+)\t(%d+)\t(%d+)\t([%d.]+)\t([%d.]+)\t(%d+)\t(.+)$")
    age = class and tonumber(age) + (same and 0 or 1)
    if class and (kind == "app" and not same or kind == "waiting") and age <= LOGINS then
      workspaces[id] = workspaces[id] or M.new_state()
      local function share(text)
        local value = tonumber(text)
        return value and value > 0 and value or nil
      end
      table.insert(workspaces[id].waiting, {
        col = math.tointeger(tonumber(col)), row = math.tointeger(tonumber(row)),
        col_share = share(col_share), row_share = share(row_share), age = age, class = class,
      })
    elseif same and not class then
      local id, kind, first, second, third = line:match("^(%S+)\t(%l+)\t(%S+)\t?(%S*)\t?(%S*)$")
      if id then
        workspaces[id] = workspaces[id] or M.new_state()
        if kind == "cell" and tonumber(second) and tonumber(third) then
          workspaces[id].cells[first] = { col = math.tointeger(tonumber(second)), row = math.tointeger(tonumber(third)) }
        elseif kind == "was" and workspaces[id].cells[first] and tonumber(second) and tonumber(third) then
          workspaces[id].cells[first].was = { col = math.tointeger(tonumber(second)), row = math.tointeger(tonumber(third)) }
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

-- A workspace turned into a canvas or a floating one still has the tiled layout
-- it had, with nothing in it.
local function atlas_of(workspace)
  local floats = workspace.id > 0 and require("default.hypr.workspace-modes").floats(workspace)
  return workspace.tiled_layout == "lua:atlas" and not floats and workspaces[tostring(workspace.id)] or nil
end

local function under_pointer()
  local monitor = hl.get_monitor_at_cursor()
  local workspace = monitor and (monitor.active_special_workspace or monitor.active_workspace)
  local state = workspace and not workspace.has_fullscreen and atlas_of(workspace)
  local point = pointer()
  if state and state.boxes and (camera.away() or inside(point, state.area)) then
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

-- What the camera (camera.lua) needs of a workspace.
local Scene = {}
Scene.__index = Scene

function Scene:address(id)
  return self.windows[id]
end

function Scene:neighbour(id, direction)
  return M.neighbour(self, self.cells[id], direction)
end

function Scene:go(id)
  self.at = id
  camera.close()
  lay_out_again()
  camera.focus(self.windows[id])
end

function Scene:let_go(x, y)
  local nearest, distance
  for id, box in pairs(self.boxes) do
    local away = math.abs(box.x + box.w / 2 - x) + math.abs(box.y + box.h / 2 - y)
    if not nearest or away < distance then
      nearest, distance = id, away
    end
  end
  if nearest then
    self:go(nearest)
  end
end

local function scene(workspace)
  local state = atlas_of(workspace)
  if state and state.boxes then
    local active = id_of(hl.get_active_window())
    state.in_use = state.cells[active] and active or state.at
    return setmetatable(state, Scene)
  end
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

  local ids, targets, classes, active = {}, {}, {}, nil
  state.windows = {}
  for _, target in ipairs(ctx.targets) do
    local id = id_of(target.window)
    if id then
      table.insert(ids, id)
      targets[id] = target
      state.windows[id] = target.window.address
      local class = target.window.initial_class or ""
      classes[id] = class ~= "" and not class:find("[\t\n]") and class or nil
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
  M.sync(state, ids, active, keep, classes)
  for id, class in pairs(classes) do
    state.cells[id].class = class
  end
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
  if not held then
    camera.changed(state)
  end
end

-- Focus that came from elsewhere, such as the dock or Alt + Tab, brings the
-- view along. The pointer passing over a neighbour's edge doesn't, or the
-- desktop would run off under it.
local function focused(window)
  local state, id = on_atlas(window)
  if not state or not state.boxes or state.at == id or held or camera.away() then
    return
  end
  local point, box = pointer(), state.boxes[id]
  if not (box and inside(point, box) and inside(point, state.area)) then
    look_at(state, id)
  end
end

-- Two workspaces trade numbers.
function M.trade(a, b)
  workspaces[a], workspaces[b] = workspaces[b], workspaces[a]
  save()
end

-- As logging out closes every window: what is open now is what was left.
function M.leave()
  save()
  leaving = true
end

function M.set_up()
  load()
  hl.on("window.open_early", function() leaving = false end)
  hl.layout.register("atlas", {
    recalculate = recalculate,
    -- Any message is a reason to lay the windows out again, and nothing more.
    layout_msg = function()
      return true
    end,
  })
  camera.add_scene(scene)
  hl.on("window.active", focused)
  hl.bind("mouse:272", function()
    local state, id = under_pointer()
    local window = hl.get_active_window()
    if state and not camera.away() and window and id_of(window) == id then
      look_at(state, id)
    end
  end, { non_consuming = true, release = true })
end

return M
