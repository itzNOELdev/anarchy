-- The tiled layouts Anarchy adds to Hyprland's own: Orbit and Grid, and the
-- way into Atlas, Deck, Duo and Zones, each in a file of its own.
--
-- Hyprland keeps the windows of a workspace in order, through swaps, moves
-- between workspaces and config reloads, and asks a layout only for the boxes,
-- so a window's place in that order is its place on screen. New windows go
-- last, which leaves the ones already there where they are.
--
-- Orbit is after vdrmrt/omarchy-orbit-layout (MIT), which keeps one window in
-- the middle with the rest beside it. This one goes all the way round it.
--
-- Hyprland tells a Lua layout to lay itself out again while an edge is dragged
-- but not how far, and drops a resize from the keyboard altogether. Its
-- dividers are therefore followed here, from where the pointer took hold.

local atlas = require("default.hypr.atlas")
local camera = require("default.hypr.camera")
local canvas = require("default.hypr.canvas")
local deck = require("default.hypr.deck")
local duo = require("default.hypr.duo")
local paths = require("default.hypr.paths")
local scrolling = require("default.hypr.scrolling")
local session = require("default.hypr.session")
local snap = require("default.hypr.snap")
local tiling = require("default.hypr.tiling")
local zones = require("default.hypr.zones")

local M = {}

o = o or {}
o.layouts = M
o.bind_expressions = o.bind_expressions or {}

-- The keybindings menu can't run a Lua function Hyprland only names, so it
-- replays a hotkey through this expression.
local function action(fn, expression)
  o.bind_expressions[fn] = expression
  return fn
end

local SIZES_FILE = paths.state_home .. "/anarchy/orbit-sizes"
local SIDES = { "left", "right", "bottom", "top" }
-- The share of the screen each side takes until it is resized. A lone planet
-- leaves the other side free, so it gets a little more.
local SIDE = 0.25
local LONE_SIDE = 1 / 3
local CENTER_MIN = 0.2
local MIN_PIXELS = 100
local DOUBLE_CLICK_MS = 400
-- How often a window being moved is checked for the spot it is over: Hyprland
-- has no event for the pointer, so nothing else says it moved.
local MOVE_CHECK_MS = 16

-- What is on screen, by workspace: the boxes, dividers, and window addresses in
-- order, as last laid out.
local shown = {}
local sizes = {}
local resizing, moving, last_click = nil, nil, nil
local centered = {}
local ready, atlas_ready, deck_ready, duo_ready, zones_ready = false, false, false, false, false

local function clamp(value, low, high)
  return math.max(low, math.min(high, value))
end

-- Orbit is worked out for a screen wider than it is tall. On an upright one the
-- same thing lies on its side: left and right become top and bottom.
function M.orbit(count, area, saved)
  local upright = area.h > area.w
  local width, height = area.w, area.h
  if upright then
    width, height = height, width
  end

  local tiles, dividers = {}, {}

  -- Everything below is in shares of the area, from 0 to 1.
  local function tile(index, x0, y0, x1, y1)
    if upright then
      x0, y0, x1, y1 = y0, x0, y1, x1
    end
    local left, top = area.x + area.w * x0, area.y + area.h * y0
    tiles[index] = { x = left, y = top, w = area.x + area.w * x1 - left, h = area.y + area.h * y1 - top }
  end

  -- A divider moves the share kept under its key. `from` and `span` are the
  -- stretch of the area that share is of; a side that hangs off the far edge
  -- grows the other way, so its span is negative.
  local function divider(axis, key, share, low, high, from, span, first, last)
    if upright then
      axis = axis == "x" and "y" or "x"
    end
    local origin, length = area[axis], axis == "x" and area.w or area.h
    local across, across_length = axis == "x" and area.y or area.x, axis == "x" and area.h or area.w
    table.insert(dividers, {
      axis = axis,
      key = key,
      share = share,
      low = low,
      high = high,
      span = length * span,
      position = origin + length * (from + span * share),
      first = across + across_length * first,
      last = across + across_length * last,
    })
  end

  local around = { left = {}, right = {}, bottom = {}, top = {} }
  for index = 2, count do
    table.insert(around[SIDES[(index - 2) % #SIDES + 1]], index)
  end

  -- The far side is settled first and the near one takes what it leaves, so the
  -- center always keeps some room.
  local function pair(near, far, length)
    local least = math.min(MIN_PIXELS / length, SIDE)
    local most = 1 - CENTER_MIN
    local near_share, far_share = 0, 0
    if #around[far] > 0 then
      far_share = clamp(saved[far] or SIDE, least, most - (#around[near] > 0 and least or 0))
    end
    if #around[near] > 0 then
      local key, default = near, SIDE
      if count == 2 then
        key, default = "lone", LONE_SIDE
      end
      near_share = clamp(saved[key] or default, least, most - far_share)
    end
    return near_share, far_share, least, most
  end

  local left, right, least_x, most_x = pair("left", "right", width)
  local top, bottom, least_y, most_y = pair("top", "bottom", height)

  if left > 0 then
    divider("x", count == 2 and "lone" or "left", left, least_x, most_x - right, 0, 1, 0, 1)
  end
  if right > 0 then
    divider("x", "right", right, least_x, most_x - left, 1, -1, 0, 1)
  end
  if top > 0 then
    divider("y", "top", top, least_y, most_y - bottom, 0, 1, left, 1 - right)
  end
  if bottom > 0 then
    divider("y", "bottom", bottom, least_y, most_y - top, 1, -1, left, 1 - right)
  end

  if count > 0 then
    tile(1, left, top, 1 - right, 1 - bottom)
  end

  -- Several windows on one side share it between them.
  local function share_out(side, axis, x0, y0, x1, y1)
    local windows = around[side]
    local from, span = y0, y1 - y0
    if axis == "x" then
      from, span = x0, x1 - x0
    end
    local least = math.min(MIN_PIXELS / ((axis == "x" and width or height) * span), 0.5 / #windows)

    local cuts = { [0] = 0, [#windows] = 1 }
    for i = 1, #windows - 1 do
      local key = side .. "-" .. #windows .. "-" .. i
      cuts[i] = clamp(saved[key] or i / #windows, cuts[i - 1] + least, 1 - (#windows - i) * least)
    end

    for i, index in ipairs(windows) do
      local start, stop = from + span * cuts[i - 1], from + span * cuts[i]
      if axis == "x" then
        tile(index, start, y0, stop, y1)
      else
        tile(index, x0, start, x1, stop)
      end
      if i < #windows then
        local key = side .. "-" .. #windows .. "-" .. i
        local first, last = x0, x1
        if axis == "x" then
          first, last = y0, y1
        end
        divider(axis, key, cuts[i], cuts[i - 1] + least, cuts[i + 1] - least, from, span, first, last)
      end
    end
  end

  if left > 0 then share_out("left", "y", 0, 0, left, 1) end
  if right > 0 then share_out("right", "y", 1 - right, 0, 1, 1) end
  if top > 0 then share_out("top", "x", left, 0, 1 - right, top) end
  if bottom > 0 then share_out("bottom", "x", left, 1 - bottom, 1 - right, 1) end

  return tiles, dividers
end

-- Equal shares, filled row by row. Rows that can't all hold the same number
-- differ by one, the longer ones first, and each fills the whole width.
function M.grid(count, area)
  local shape = area.w / area.h
  local rows
  if shape >= 1 then
    -- Past 21:9 a screen has room for more windows beside each other.
    rows = math.max(1, math.floor(math.sqrt(count / math.max(1, shape / 2.4))))
  else
    rows = math.ceil(count / math.max(1, math.floor(math.sqrt(count))))
  end

  local tiles = {}
  local least, longer = count // rows, count % rows
  for row = 1, rows do
    local columns = least + (row <= longer and 1 or 0)
    local top, bottom = area.y + area.h * (row - 1) / rows, area.y + area.h * row / rows
    for column = 1, columns do
      local left, right = area.x + area.w * (column - 1) / columns, area.x + area.w * column / columns
      table.insert(tiles, { x = left, y = top, w = right - left, h = bottom - top })
    end
  end

  return tiles, {}
end

-- One line for each side ever resized: the workspace, the side, and its share.
local function load_sizes()
  local file = io.open(SIZES_FILE, "r")
  if not file then
    return
  end

  for line in file:lines() do
    local id, key, share = line:match("^(%d+)\t([%w-]+)\t([%d.]+)$")
    share = tonumber(share)
    if share and share > 0 and share < 1 then
      sizes[id] = sizes[id] or {}
      sizes[id][key] = share
    end
  end
  file:close()
end

-- Special and named workspaces have no lasting number to keep sizes under, so
-- theirs last until the config is next loaded.
local function save_sizes()
  local lines = {}
  for id, saved in pairs(sizes) do
    if id:match("^%d+$") then
      for key, share in pairs(saved) do
        table.insert(lines, string.format("%s\t%s\t%.4f\n", id, key, share))
      end
    end
  end
  table.sort(lines)

  -- Renamed into place, so a full disk leaves the old sizes, not half a file.
  local file = io.open(SIZES_FILE .. ".new", "w")
  if not file then
    return
  end
  local written = file:write(table.concat(lines))
  if file:close() and written then
    os.rename(SIZES_FILE .. ".new", SIZES_FILE)
  end
end

local function workspace_key(workspace)
  return workspace and tostring(workspace.id)
end

local function inside(point, box, margin)
  margin = margin or 0
  return point.x >= box.x - margin and point.x < box.x + box.w + margin
    and point.y >= box.y - margin and point.y < box.y + box.h + margin
end

local function tile_at(tiles, point)
  for index, tile in ipairs(tiles) do
    if inside(point, tile) then
      return index
    end
  end
end

-- The laid out workspace under the pointer, if its tiles can be reached there.
local function shown_at_pointer()
  local monitor = hl.get_monitor_at_cursor()
  local workspace = monitor and (monitor.active_special_workspace or monitor.active_workspace)
  local layout = workspace and shown[workspace_key(workspace)]
  if layout and workspace.tiled_layout == layout.name and not workspace.has_fullscreen then
    return layout, workspace, hl.get_cursor_pos()
  end
end

local function shown_with_focus()
  local window = hl.get_active_window()
  local layout = window and not window.floating and shown[workspace_key(window.workspace)]
  if layout and window.workspace.tiled_layout == layout.name then
    return layout, window
  end
end

local function lay_out_again()
  hl.dispatch(hl.dsp.layout("refresh"))
end

-- The divider along one side of a tile, or the one across from it when that
-- side is the screen's edge.
local function divider_beside(layout, tile, axis, far_first)
  local size = axis == "x" and "w" or "h"
  local across, across_size = axis == "x" and "y" or "x", axis == "x" and "h" or "w"
  local middle = tile[across] + tile[across_size] / 2
  local near, far

  for _, divider in ipairs(layout.dividers) do
    if divider.axis == axis and middle >= divider.first and middle <= divider.last then
      if math.abs(divider.position - tile[axis]) < 1 then
        near = divider
      elseif math.abs(divider.position - tile[axis] - tile[size]) < 1 then
        far = divider
      end
    end
  end

  if far_first then
    return far or near
  end
  return near or far
end

local function resize_to(layout, divider, distance)
  layout.sizes[divider.key] = clamp(divider.share + distance / divider.span, divider.low, divider.high)
end

local function start_resizing(layout, point, dividers)
  if next(dividers) then
    resizing = { layout = layout, from = point, dividers = dividers }
  end
end

-- Moves the held edges to the pointer.
local function follow_pointer()
  local point = hl.get_cursor_pos()
  for axis, divider in pairs(resizing.dividers) do
    local distance = point[axis] - resizing.from[axis]
    if resizing.changed or math.abs(distance) >= 1 then
      resize_to(resizing.layout, divider, distance)
      resizing.changed = true
    end
  end
end

-- Hyprland spaces its updates out, so the last of them can miss where the
-- pointer let go.
local function stop_resizing()
  local stopped = resizing
  if stopped then
    follow_pointer()
    resizing = nil
    if stopped.changed then
      save_sizes()
      lay_out_again()
    end
  end
  return stopped
end

-- Called as Hyprland lays the workspace out, which it does while an edge is
-- dragged. A window opening or closing meanwhile lets go of the edge.
local function follow_resizing(id, count)
  if resizing and resizing.layout.id == id then
    if #resizing.layout.tiles == count then
      follow_pointer()
    else
      resizing = nil
    end
  end
end

-- An edge is held from the gap between windows, as far out as Hyprland itself
-- takes it. Near a corner both edges are, one on each axis.
local function press_edge()
  resizing = nil
  local layout, workspace, point = shown_at_pointer()
  if not layout or #layout.dividers == 0 or not hl.get_config("general.resize_on_border") then
    return
  end

  for _, window in ipairs(hl.get_workspace_windows(workspace)) do
    if inside(point, { x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y }) then
      return
    end
  end

  local gaps = hl.get_config("general.gaps_in")
  local reach = (hl.get_config("general.border_size") or 0) + (hl.get_config("general.extend_border_grab_area") or 0)
    + (type(gaps) == "table" and math.max(gaps.left, gaps.right, gaps.top, gaps.bottom) or 0)
  local held, nearest = {}, {}
  for _, divider in ipairs(layout.dividers) do
    local across = divider.axis == "x" and point.y or point.x
    local distance = math.abs(point[divider.axis] - divider.position)
    if across >= divider.first - reach and across <= divider.last + reach
      and distance <= (nearest[divider.axis] or reach) then
      held[divider.axis], nearest[divider.axis] = divider, distance
    end
  end
  start_resizing(layout, point, held)
end

-- Double-clicking an edge puts it back where it was before it was resized.
local function release_edge()
  local stopped = stop_resizing()
  if not stopped or stopped.changed then
    last_click = nil
    return
  end

  local keys = {}
  for axis, divider in pairs(stopped.dividers) do
    keys[axis] = divider.key
  end
  local previous = last_click
  last_click = nil
  if previous and previous.id == stopped.layout.id and previous.x == keys.x and previous.y == keys.y then
    for _, key in pairs(keys) do
      stopped.layout.sizes[key] = nil
    end
    save_sizes()
    lay_out_again()
    return
  end

  local click = { id = stopped.layout.id, x = keys.x, y = keys.y }
  last_click = click
  hl.timer(function()
    if last_click == click then
      last_click = nil
    end
  end, { type = "oneshot", timeout = DOUBLE_CLICK_MS })
end

-- Hyprland runs a mouse binding when the button goes down and again when it
-- comes up. The answer to the first says whether a second will follow.
local function held_binding(dispatcher, pressed, released)
  local held = false
  return function()
    if held then
      held = false
      local result = hl.dispatch(dispatcher())
      released()
      return result
    end
    pressed()
    local result = hl.dispatch(dispatcher())
    held = result and result.request_release or false
    if not held then
      released()
    end
    return result
  end
end

M.resize_window = held_binding(function() return hl.dsp.window.resize() end, function()
  resizing = nil
  atlas.hold("resize")
  snap.hold()
  local layout, _, point = shown_at_pointer()
  local tile = layout and layout.tiles[tile_at(layout.tiles, point)]
  if tile then
    start_resizing(layout, point, {
      x = divider_beside(layout, tile, "x", point.x >= tile.x + tile.w / 2),
      y = divider_beside(layout, tile, "y", point.y >= tile.y + tile.h / 2),
    })
  end
end, function()
  stop_resizing()
  atlas.let_go()
  snap.let_go()
  session.changed()
end)

-- The spot a window being moved is over, unless it is the one it came from.
local function spot_under(move)
  local index = tile_at(move.layout.tiles, hl.get_cursor_pos())
  -- Every tab of a Duo is there, and the one in front is meant.
  if move.layout.name == "lua:duo" and (index or 1) > 1 then
    index = move.from > 1 and move.from or duo.front_index(move.layout.id)
  end
  if index ~= move.from then
    return index
  end
end

local function check_move(move)
  if moving ~= move then
    return
  end
  local over = spot_under(move)
  if over ~= move.over then
    move.over = over
    local workspace = hl.get_active_workspace()
    if workspace and workspace_key(workspace) == move.layout.id then
      lay_out_again()
    end
  end
  hl.timer(function() check_move(move) end, { type = "oneshot", timeout = MOVE_CHECK_MS })
end

-- Brings the windows of a workspace into the given order, one swap at a time.
local function put_in_order(layout, wanted)
  local order = { table.unpack(layout.order) }
  if #order ~= #wanted then
    return
  end
  for i, address in ipairs(wanted) do
    if order[i] ~= address then
      local at
      for j = i + 1, #order do
        if order[j] == address then
          at = j
        end
      end
      if not at then
        return
      end
      hl.dispatch(hl.dsp.window.swap({ window = "address:" .. order[i], target = "address:" .. address }))
      order[i], order[at] = order[at], order[i]
    end
  end
end

-- A window dropped on another one trades places with it. Hyprland takes the
-- window out of the layout while it is moved and puts it back at the end, so
-- the order from before is restored around the two.
M.move_window = held_binding(function() return hl.dsp.window.drag() end, function()
  moving = nil
  zones.press()
  snap.pressed()
  atlas.hold("move")
  local layout, workspace, point = shown_at_pointer()
  local from = layout and tile_at(layout.tiles, point)
  if from and from > 1 and layout.name == "lua:duo" then
    from = duo.front_index(layout.id)
  end
  if not from then
    return
  end
  for _, window in ipairs(hl.get_workspace_windows(workspace)) do
    if window.floating and inside(point, { x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y }, 10) then
      return
    end
  end
  moving = { layout = layout, from = from }
  check_move(moving)
end, function()
  local move = moving
  moving = nil
  atlas.let_go()
  snap.dropped()
  if not move or not move.lifted then
    return
  end
  local over = spot_under(move)
  local wanted = { table.unpack(move.layout.order) }
  if over then
    wanted[move.from], wanted[over] = wanted[over], wanted[move.from]
  end
  put_in_order(shown[move.layout.id], wanted)
end)

-- Keyboard resizing for every layout. These are laid out from their dividers,
-- so there the nearest divider moves by the same distance.
function M.resize(x, y)
  local native = hl.dsp.window.resize({ x = x, y = y, relative = true })
  return action(function()
    if atlas.resize(x, y) or scrolling.resize(x, y) then
      return
    end
    local layout, window = shown_with_focus()
    if not layout then
      return not snap.resize(x, y) and hl.dispatch(native) or nil
    end
    for index, address in ipairs(layout.order) do
      if address == window.address then
        local axis, distance = "x", x
        if x == 0 then
          axis, distance = "y", y
        end
        local divider = divider_beside(layout, layout.tiles[index], axis, true)
        if divider then
          resize_to(layout, divider, distance)
          save_sizes()
          lay_out_again()
        end
      end
    end
  end, string.format("o.layouts.resize(%d, %d)", x, y))
end

-- Super + an arrow, and with Shift. Hyprland only looks for windows on the
-- screen, and most of an Atlas is off it.
function M.focus(direction)
  local native = hl.dsp.focus({ direction = direction })
  return action(function()
    if not (o.scatter and o.scatter.move(direction) or camera.pick(direction) or atlas.focus(direction) or canvas.focus(direction) or deck.flip(direction) or duo.focus(direction) or zones.focus(direction)) then
      return hl.dispatch(native)
    end
  end, string.format("o.layouts.focus(%q)", direction))
end

function M.swap(direction)
  local native = hl.dsp.window.swap({ direction = direction })
  return action(function()
    if not (atlas.move(direction) or canvas.move(direction) or duo.move(direction) or zones.move(direction) or snap.move(direction)) then
      return hl.dispatch(native)
    end
  end, string.format("o.layouts.swap(%q)", direction))
end

-- Super + T. Nothing is tiled on a floating workspace, so there it snaps a window
-- to a half of the screen, or sets it loose again.
M.toggle_floating = action(function()
  if not snap.toggle() then
    return hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
  end
end, "o.layouts.toggle_floating")

-- Logging out closes every window, which is not putting them away: what is open is
-- there again afterwards.
function M.leave()
  atlas.leave()
  session.leave()
end

-- Two workspaces trade numbers, with all that is kept under them.
function M.trade(a, b)
  if sizes[a] or sizes[b] then
    sizes[a], sizes[b] = sizes[b], sizes[a]
    save_sizes()
  end
  centered[a], centered[b] = centered[b], centered[a]
  shown[a], shown[b] = nil, nil
  for _, kept in ipairs({ atlas, deck, duo, scrolling, session, tiling, zones }) do
    kept.trade(a, b)
  end
end

-- From Settings: how many cards Deck shows behind the one in front, and the side
-- Duo has the main window on, which keeps its size.
function M.deck_cards(count)
  local done = deck.cards(count)
  if done then
    lay_out_again()
  end
  return done
end

function M.duo_side(side)
  if duo.side(side) then
    for _, saved in pairs(sizes) do
      saved.duo = saved.duo and 1 - saved.duo
    end
    save_sizes()
    lay_out_again()
  end
  return true
end

-- Four fingers: the next card of a Deck, if that is what is shown.
M.flip = deck.flip

M.zones = zones

-- Super + Z: every window of an Atlas or a Canvas at once.
M.toggle_map = action(camera.toggle, "o.layouts.toggle_map")
M.camera_taken, M.camera_clicked, M.camera_let_go = camera.taken, camera.clicked, camera.let_go

-- Super + J: the split in Tiling, the way Scrolling goes, and the center in Orbit or the main window
-- in Duo and in Tiling's master. The window there already trades back with the one it took the place of.
M.split_or_center = action(function()
  local workspace = hl.get_active_workspace()
  local layout, window = shown_with_focus()
  if not layout then
    if scrolling.turn() or tiling.swap_with_main() then
      return
    end
    if workspace and not workspace.tiled_layout:match("^lua:") then
      return hl.dispatch(hl.dsp.layout("togglesplit"))
    end
    return
  end
  if (layout.name ~= "lua:orbit" and layout.name ~= "lua:duo") or #layout.order < 2 then
    return
  end

  local center, other = layout.order[1], window.address
  if other == center then
    other = layout.order[2]
    for _, address in ipairs(layout.order) do
      if address == centered[layout.id] and address ~= center then
        other = address
      end
    end
  end
  centered[layout.id] = center
  hl.dispatch(hl.dsp.window.swap({ window = "address:" .. center, target = "address:" .. other }))
end, "o.layouts.split_or_center")

local function provider(name, arrange)
  return {
    recalculate = function(ctx)
      local count = #ctx.targets
      if count == 0 then
        return
      end

      local first = ctx.targets[1].window
      local id = first and workspace_key(first.workspace) or ""
      sizes[id] = sizes[id] or {}

      -- With its window lifted out, the workspace keeps its places: the one it
      -- left stays open, and takes the window it is held over.
      if moving and moving.layout.id == id then
        if count == #moving.layout.tiles - 1 then
          moving.lifted = true
          local index = 1
          for _, target in ipairs(ctx.targets) do
            if index == moving.from then
              index = index + 1
            end
            target:place(moving.layout.tiles[index == moving.over and moving.from or index])
            index = index + 1
          end
          return
        elseif count ~= #moving.layout.tiles then
          moving = nil
        end
      end

      follow_resizing(id, count)
      local tiles, dividers = arrange(count, ctx.area, sizes[id])
      local order, windows = {}, {}
      for index, target in ipairs(ctx.targets) do
        target:place(tiles[index])
        order[index] = target.window and target.window.address
        windows[order[index] or 0] = target.window
      end
      if name == "duo" then
        duo.laid_out(id, order, windows)
      end
      shown[id] = { id = id, name = "lua:" .. name, tiles = tiles, dividers = dividers, order = order, sizes = sizes[id] }
    end,

    -- Any message is a reason to lay the windows out again, and nothing more.
    layout_msg = function()
      return true
    end,
  }
end

-- What Deck, Duo and Zones have put on their windows, which would leave one that has
-- moved on to another layout out of sight or out of the pointer's reach.
local MARKS = {
  deck = { "anarchy-deck-behind", "anarchy-deck-last", "anarchy-deck-covered" },
  duo = { "anarchy-tab", "anarchy-tab-behind", "anarchy-deck-behind" },
  zones = { "anarchy-tab", "anarchy-tab-behind", "anarchy-deck-behind" },
}

function M.unmark(window, mode)
  if mode ~= "zones" then
    zones.unmark(window)
  end
  local has = {}
  for _, tag in ipairs(window.tags or {}) do
    has[(tag:gsub("%*$", ""))] = true
  end
  for _, tag in ipairs(MARKS[mode] or {}) do
    has[tag] = nil
  end
  for _, marks in pairs(MARKS) do
    for _, tag in ipairs(marks) do
      if has[tag] then
        has[tag] = nil
        hl.dispatch(hl.dsp.window.tag({ tag = "-" .. tag, window = "address:" .. window.address }))
      end
    end
  end
end

-- A workspace that has gone on to another layout starts afresh in these.
function M.left(id, mode)
  if mode ~= "deck" then
    deck.left(id)
  end
  if mode ~= "duo" then
    duo.left(id)
  end
  if mode ~= "zones" then
    zones.left(id)
  else
    zones.entered(id)
  end
end

-- The name Hyprland knows a layout by. The first workspace to use one of these
-- sets them up, so a session without them runs nothing here.
function M.hyprland_name(mode)
  if mode == "atlas" then
    if not atlas_ready then
      atlas_ready = true
      atlas.set_up()
    end
    return "lua:atlas"
  end
  if mode == "deck" then
    if not deck_ready then
      deck_ready = true
      deck.set_up()
    end
    return "lua:deck"
  end
  if mode == "zones" then
    if not zones_ready then
      zones_ready = true
      zones.set_up()
    end
    return "lua:zones"
  end
  if mode ~= "orbit" and mode ~= "grid" and mode ~= "duo" then
    return mode
  end

  if not ready then
    ready = true
    load_sizes()
    hl.layout.register("orbit", provider("orbit", M.orbit))
    hl.layout.register("grid", provider("grid", M.grid))
    hl.layout.register("duo", provider("duo", duo.arrange))
    hl.bind("mouse:272", press_edge, { non_consuming = true })
    hl.bind("mouse:272", release_edge, { non_consuming = true, release = true })
  end
  if mode == "duo" and not duo_ready then
    duo_ready = true
    duo.set_up()
  end
  return "lua:" .. mode
end

return M
