-- Snapping on a floating workspace: a window dragged to an edge or a corner of the
-- screen fills that half or quarter, and one dragged onto the island at the top
-- takes the place it is held over there. Dragged away again, it has its own size
-- back. The shell draws what is about to happen (shell/plugins/zones/Snap.qml).
--
-- layouts.lua tells of a drag with Super held, and Collar of one by the titlebar.

local canvas = require("default.hypr.canvas")
local paths = require("default.hypr.paths")
local session = require("default.hypr.session")
local zones = require("default.hypr.zones")

local M = {}

-- How near an edge the pointer is taken to be at it, and how much of that edge
-- belongs to the corner at either end.
local EDGE = 12
local CORNER = .25
-- How far the pointer goes before a window held with Super counts as dragged.
local MOVED = 8
local CHECK_MS = 16
-- How long until an app has said that it won't be as small as its place.
local REFUSED_MS = 120
-- The size a snapped window had, where it was, and the share of the screen it
-- has, on the window itself so that it outlives a reload.
local TAG = "reynard-snap-"
local FLOATED_TAG = "reynard-mode-floated"
local OFFER_FILE = paths.state_home .. "/reynard/snap-offer"
-- How long after a window was snapped it is where it will be, and how many others
-- are offered for the space left.
local SETTLED_MS = 160
-- The least of the screen a window beside a resized one is left with.
local LEAST = .15
-- How far inside a window its edge can still be taken hold of, as in an app that
-- draws its own.
local GRIP = 12
local MOST_OFFERED = 9

-- The arrangements on the island. Your own sets of areas for Zones come after.
local ARRANGEMENTS = {
  "0,0,.5,1 .5,0,.5,1",
  "0,0,.66667,1 .66667,0,.33333,1",
  "0,0,.33333,1 .33333,0,.33334,1 .66667,0,.33333,1",
  "0,0,.5,1 .5,0,.5,.5 .5,.5,.5,.5",
  "0,0,.5,.5 .5,0,.5,.5 0,.5,.5,.5 .5,.5,.5,.5",
  "0,0,1,1",
}
local MOST = 10
local CARD_W, CARD_H, CARD_GAP, PAD = 88, 55, 12, 12
local PILL_W, PILL_H = 120, 10
-- How far below the edge the island is, which leaves the edge itself reachable, how
-- near it opens, and how far off it closes.
local DROP, OPENS, CLOSES = 20, 36, 40

-- Whether a workspace floats: workspace-modes.lua knows.
local floats = function() return false end
local drag
local offering = true
local offer

local function plugin(name)
  local collar = hl.plugin and hl.plugin.hyprbars
  return collar and collar[name]
end

local function tell(...)
  hl.dispatch(hl.dsp.event(table.concat({ "reynard-snap", ... }, ",")))
end

local function window_at(address)
  return hl.get_window("address:" .. address)
end

local function takes(workspace)
  return workspace and (workspace.id or 0) > 0 and floats(workspace) and not canvas.is(workspace.id)
end

local function gap(name, side)
  local gaps = hl.get_config("general." .. name)
  return type(gaps) == "table" and (gaps[side] or 0) or tonumber(gaps) or 0
end

-- Where a share of the screen is, with the gaps that tiled windows have.
function M.cell(share, monitor)
  local area = canvas.area_of(monitor)
  local left, top = area.x + gap("gaps_out", "left"), area.y + gap("gaps_out", "top")
  local width = area.x + area.w - gap("gaps_out", "right") - left
  local height = area.y + area.h - gap("gaps_out", "bottom") - top
  local x0, y0 = left + width * share.x, top + height * share.y
  local x1, y1 = x0 + width * share.w, y0 + height * share.h
  x0 = share.x > .001 and x0 + gap("gaps_in", "left") or x0
  y0 = share.y > .001 and y0 + gap("gaps_in", "top") or y0
  x1 = share.x + share.w < .999 and x1 - gap("gaps_in", "right") or x1
  y1 = share.y + share.h < .999 and y1 - gap("gaps_in", "bottom") or y1
  x0, y0, x1, y1 = math.floor(x0 + .5), math.floor(y0 + .5), math.floor(x1 + .5), math.floor(y1 + .5)
  return { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
end

-- The same without the border and titlebar around the window.
local function inside(window, share)
  local cell = M.cell(share, window.monitor)
  local left, top, right, bottom
  if plugin("frame") then
    left, top, right, bottom = hl.plugin.hyprbars.frame(window.address)
  end
  if not left then
    left = hl.get_config("general.border_size") or 0
    top, right, bottom = left, left, left
  end
  return { x = math.floor(cell.x + left), y = math.floor(cell.y + top), w = math.floor(cell.w - left - right), h = math.floor(cell.h - top - bottom) }
end

local function geometry(window, box)
  local at = "address:" .. window.address
  hl.dispatch(hl.dsp.window.resize({ x = box.w, y = box.h, relative = false, window = at }))
  hl.dispatch(hl.dsp.window.move({ x = box.x, y = box.y, relative = false, window = at }))
end

local function snapped(window)
  for _, tag in ipairs(window.tags or {}) do
    if tag:sub(1, #TAG) == TAG then
      local n = {}
      for value in tag:sub(#TAG + 1):gmatch("[^_]+") do
        table.insert(n, tonumber(value))
      end
      if #n == 8 then
        return { x = n[5] / 1e5, y = n[6] / 1e5, w = n[7] / 1e5, h = n[8] / 1e5 }, { w = n[1], h = n[2], x = n[3], y = n[4] }, tag
      end
    end
  end
end

-- Snapped no longer, wherever it is.
function M.forget(window)
  local _, _, tag = snapped(window)
  if tag then
    hl.dispatch(hl.dsp.window.tag({ tag = "-" .. tag, window = "address:" .. window.address }))
  end
end

-- One that has been moved or made smaller since is a window with a size of its own.
-- An app that won't be as small as its place is larger than it.
local function in_place(window)
  local share, own = snapped(window)
  if not share then
    return
  end
  local box = inside(window, share)
  if math.abs(box.x - window.at.x) > 3 or math.abs(box.y - window.at.y) > 3
    or window.size.x < box.w - 3 or window.size.y < box.h - 3 then
    M.forget(window)
    return
  end
  return share, own
end

local function own_box(window)
  local _, own = in_place(window)
  local origin = window.monitor
  return own or { w = window.size.x, h = window.size.y, x = window.at.x - origin.x, y = window.at.y - origin.y }
end

local function maximize(window, action)
  hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = action, window = "address:" .. window.address }))
end

local function mark(window, share, own)
  M.forget(window)
  local parts = { own.w, own.h, own.x, own.y, share.x * 1e5, share.y * 1e5, share.w * 1e5, share.h * 1e5 }
  for index, part in ipairs(parts) do
    parts[index] = string.format("%.0f", part)
  end
  hl.dispatch(hl.dsp.window.tag({ tag = "+" .. TAG .. table.concat(parts, "_"), window = "address:" .. window.address }))
end

-- Windows snapped side by side share the line between them, and it moves for all
-- of them when one is resized.
local joined
-- Set further down, where the mouse is listened to.
local watch

-- The lines a held window has moved: what each was and is, by axis. One at the
-- edge of the screen isn't shared.
function M.lines(share, now)
  local lines = {}
  for _, axis in ipairs({ "x", "y" }) do
    local size = axis == "x" and "w" or "h"
    for _, edge in ipairs({ { share[axis], now[axis] }, { share[axis] + share[size], now[axis] + now[size] } }) do
      if edge[1] > .001 and edge[1] < .999 and math.abs(edge[1] - edge[2]) > .0005 then
        table.insert(lines, { axis = axis, from = edge[1], to = edge[2] })
      end
    end
  end
  return lines
end

-- Every share with its edges on those lines moved along, no smaller than LEAST or
-- than its app lets it be (`least_w` and `least_h`).
-- Answers nothing when only the held one has any.
function M.along(shares, held, lines)
  local moved, together = {}, false
  for index, share in ipairs(shares) do
    moved[index] = { x = share.x, y = share.y, w = share.w, h = share.h }
  end
  for _, line in ipairs(lines) do
    local axis, size = line.axis, line.axis == "x" and "w" or "h"
    local low, high, others = 0, 1, false
    local function least(share)
      return math.max(LEAST, share["least_" .. size] or 0)
    end
    local starts, ends = {}, {}
    for index, share in ipairs(shares) do
      if math.abs(share[axis] - line.from) < .002 then
        starts[index] = true
        high = math.min(high, share[axis] + share[size] - least(share))
        others = others or index ~= held
      elseif math.abs(share[axis] + share[size] - line.from) < .002 then
        ends[index] = true
        low = math.max(low, share[axis] + least(share))
        others = others or index ~= held
      end
    end
    if others then
      together = true
      -- With room for neither, it stays where it is.
      local to = low <= high and math.max(low, math.min(high, line.to)) or line.from
      for index in pairs(starts) do
        moved[index][size] = moved[index][axis] + moved[index][size] - to
        moved[index][axis] = to
      end
      for index in pairs(ends) do
        moved[index][size] = to - moved[index][axis]
      end
    end
  end
  return together and moved or nil
end

-- The least of the screen an app can do with, its frame and the gaps included.
local function least_share(window, share)
  local w, h
  if plugin("least") then
    w, h = hl.plugin.hyprbars.least(window.address)
  end
  if not w then
    return 0, 0
  end
  local full = M.cell({ x = 0, y = 0, w = 1, h = 1 }, window.monitor)
  local box = inside(window, share)
  return (w + full.w * share.w - box.w) / full.w, (h + full.h * share.h - box.h) / full.h
end

-- The share a window has as it is, which `inside` is the other way round.
local function share_now(window, share)
  local full = M.cell({ x = 0, y = 0, w = 1, h = 1 }, window.monitor)
  local cell, box = M.cell(share, window.monitor), inside(window, share)
  local x0 = share.x > .001 and gap("gaps_in", "left") or 0
  local y0 = share.y > .001 and gap("gaps_in", "top") or 0
  local x1 = share.x + share.w < .999 and gap("gaps_in", "right") or 0
  local y1 = share.y + share.h < .999 and gap("gaps_in", "bottom") or 0
  local left = window.at.x - (box.x - cell.x) - x0
  local top = window.at.y - (box.y - cell.y) - y0
  local right = window.at.x + window.size.x + (cell.x + cell.w - box.x - box.w) + x1
  local bottom = window.at.y + window.size.y + (cell.y + cell.h - box.y - box.h) + y1
  -- An edge that is where it was stays exactly so.
  local function same(value, was)
    return math.abs(value - was) < .002 and was or value
  end
  left, right = same((left - full.x) / full.w, share.x), same((right - full.x) / full.w, share.x + share.w)
  top, bottom = same((top - full.y) / full.h, share.y), same((bottom - full.y) / full.h, share.y + share.h)
  return { x = left, y = top, w = right - left, h = bottom - top }
end

-- The line under a point between windows, if there is one.
local function line_at(list, point)
  local found, nearest = nil, GRIP
  for _, entry in ipairs(list) do
    local window = window_at(entry.address)
    local cell = M.cell(entry.share, window.monitor)
    if point.x >= cell.x and point.x < cell.x + cell.w and point.y >= cell.y and point.y < cell.y + cell.h then
      return
    end
    for _, axis in ipairs({ "x", "y" }) do
      local size, across, across_size = "w", "y", "h"
      if axis == "y" then
        size, across, across_size = "h", "x", "w"
      end
      for _, edge in ipairs({ { entry.share[axis], cell[axis] }, { entry.share[axis] + entry.share[size], cell[axis] + cell[size] } }) do
        local distance = math.abs(point[axis] - edge[2])
        if edge[1] > .001 and edge[1] < .999 and distance < nearest
          and point[across] >= cell[across] and point[across] < cell[across] + cell[across_size] then
          found, nearest = { axis = axis, from = edge[1], of = M.cell({ x = 0, y = 0, w = 1, h = 1 }, window.monitor)[size] }, distance
        end
      end
    end
  end
  return found
end

-- Moves the others as the held one is resized, and that one too once it is let go.
local function move_along(now, last)
  local windows, shares = {}, {}
  for index, entry in ipairs(now.list) do
    windows[index] = window_at(entry.address)
    if not windows[index] or not snapped(windows[index]) then
      return false
    end
    shares[index] = entry.share
    if not now.held and not now.carried and (math.abs(windows[index].size.x - entry.w) > 1 or math.abs(windows[index].size.y - entry.h) > 1) then
      now.held = index
    end
  end
  local held = now.held
  local lines
  if held then
    lines = M.lines(shares[held], now.wanted or share_now(windows[held], shares[held]))
  elseif now.line then
    -- Between the reach of the two windows, neither has taken it.
    local by = hl.get_cursor_pos()[now.line.axis] - now.from[now.line.axis]
    now.carried = now.carried or math.abs(by) >= MOVED
    lines = now.carried and { { axis = now.line.axis, from = now.line.from, to = now.line.from + by / now.line.of } }
  end
  local moved = lines and M.along(shares, held, lines)
  for index, share in ipairs(moved or {}) do
    if last then
      mark(windows[index], share, now.list[index].own)
    end
    if index ~= held or last then
      local box, at = inside(windows[index], share), windows[index]
      if math.abs(box.x - at.at.x) > 1 or math.abs(box.y - at.at.y) > 1 or math.abs(box.w - at.size.x) > 1 or math.abs(box.h - at.size.y) > 1 then
        geometry(at, box)
      end
    end
  end
  return moved and "moved" or "still"
end

local function follow_edge(now)
  if joined == now and move_along(now) then
    hl.timer(function() follow_edge(now) end, { type = "oneshot", timeout = CHECK_MS })
  end
end

-- A window may be about to be resized, or the line pressed on beside it.
function M.hold(pressed)
  joined = nil
  local workspace = hl.get_active_workspace()
  if not takes(workspace) then
    return
  end
  local now = { list = {} }
  for _, window in ipairs(hl.get_workspace_windows(tostring(workspace.id))) do
    local share, own = nil, nil
    if window.floating and (window.fullscreen or 0) == 0 then
      share, own = in_place(window)
    end
    if share then
      share.least_w, share.least_h = least_share(window, share)
      table.insert(now.list, { address = window.address, share = share, own = own, w = window.size.x, h = window.size.y })
    end
  end
  if #now.list > 1 then
    now.from = hl.get_cursor_pos()
    now.line = pressed and line_at(now.list, now.from)
    joined = now
    follow_edge(now)
  end
end

-- Makes a window wider or taller by the edge it shares. Answers whether there was
-- one.
local function grow(window, x, y)
  M.hold()
  local now = joined
  joined = nil
  for index, entry in ipairs(now and now.list or {}) do
    if window and entry.address == window.address then
      local share, full = entry.share, M.cell({ x = 0, y = 0, w = 1, h = 1 }, window.monitor)
      local wanted = { x = share.x, y = share.y, w = share.w + x / full.w, h = share.h + y / full.h }
      if share.x + share.w > .999 then
        wanted.x = 1 - wanted.w
      end
      if share.y + share.h > .999 then
        wanted.y = 1 - wanted.h
      end
      now.held, now.wanted = index, wanted
      return move_along(now, true) == "moved"
    end
  end
  return false
end

-- From the keyboard, for the window in use.
function M.resize(x, y)
  return grow(hl.get_active_window(), x, y)
end

function M.let_go()
  local now = joined
  joined = nil
  if now then
    move_along(now, true)
  end
end

function M.place(window, share, own)
  watch()
  own = own or own_box(window)
  if share.w > .999 and share.h > .999 then
    M.forget(window)
    return maximize(window, "set")
  end
  mark(window, share, own)
  local box, address = inside(window, share), window.address
  geometry(window, box)
  -- Hyprland centers one that stays larger on its place. Its titlebar goes back under
  -- the bar, and the room it needs comes from those beside it.
  hl.timer(function()
    local now = window_at(address)
    local still = now and snapped(now)
    if still and still.x == share.x and still.y == share.y and (now.size.x > box.w + 3 or now.size.y > box.h + 3) then
      hl.dispatch(hl.dsp.window.move({ x = box.x, y = box.y, relative = false, window = "address:" .. address }))
      grow(window_at(address), math.max(0, now.size.x - box.w), math.max(0, now.size.y - box.h))
    end
  end, { type = "oneshot", timeout = REFUSED_MS })
end

local function loosen(window)
  local _, own = in_place(window)
  if not own then
    return false
  end
  M.forget(window)
  geometry(window, { x = own.x + window.monitor.x, y = own.y + window.monitor.y, w = own.w, h = own.h })
  return true
end

-- The places taken on a workspace, but for a window that is about to have one.
local function taken_on(workspace, except)
  local taken = {}
  for _, window in ipairs(hl.get_workspace_windows(tostring(workspace.id))) do
    local share = window.address ~= except and window.floating and (window.fullscreen or 0) == 0 and in_place(window)
    if share then
      table.insert(taken, share)
    end
  end
  return taken
end

-- A half or a quarter beside windows that have been resized: the room there is up
-- to them, or as much as the one above or below it has.
function M.fit(share, taken)
  local fitted = { x = share.x, y = share.y, w = share.w, h = share.h }
  for _, axis in ipairs({ "x", "y" }) do
    local size, across, across_size = "w", "y", "h"
    if axis == "y" then
      size, across, across_size = "h", "x", "w"
    end
    local first, last = math.abs(share[axis] + share[size] - .5) < .001, math.abs(share[axis] - .5) < .001
    local beside, along
    for _, other in ipairs(first ~= last and taken or {}) do
      local start, finish = other[axis], other[axis] + other[size]
      local facing, same = first and start or finish, first and finish or start
      local shared = math.min(share[across] + share[across_size], other[across] + other[across_size]) - math.max(share[across], other[across])
      if shared > .01 and facing > .001 and facing < .999 then
        if not beside or math.abs(facing - .5) < math.abs(beside - .5) then
          beside = facing
        end
      elseif shared <= .01 and same > .001 and same < .999 then
        along = along or same
      end
    end
    local line = beside or along
    if line and first then
      fitted[size] = line - fitted[axis]
    elseif line then
      fitted[axis], fitted[size] = line, 1 - line
    end
  end
  return fitted
end

-- The half or quarter for a point at the edge of an area.
function M.at_edge(point, area)
  local x, y = (point.x - area.x) / area.w, (point.y - area.y) / area.h
  local left, right = point.x <= area.x + EDGE, point.x >= area.x + area.w - EDGE
  local top, bottom = point.y <= area.y + EDGE, point.y >= area.y + area.h - EDGE
  if not (left or right or top or bottom) then
    return
  end
  if left or right then
    top, bottom = y < CORNER, y > 1 - CORNER
  else
    left, right = x < CORNER, x > 1 - CORNER
  end
  return {
    x = right and .5 or 0, y = bottom and .5 or 0,
    w = (left or right) and .5 or 1, h = (top or bottom) and .5 or 1,
  }
end

-- The island on a screen: its cards, each with the shares its parts stand for.
function M.island(monitor)
  local area = canvas.area_of(monitor)
  local upright = area.h > area.w
  local texts = { table.unpack(ARRANGEMENTS) }
  for _, name in ipairs(zones.ORDER) do
    if zones.SETS[name].own then
      table.insert(texts, zones.SETS[name].text)
    end
  end
  local card_w, card_h = upright and CARD_H or CARD_W, upright and CARD_W or CARD_H
  local count = math.min(#texts, MOST, math.floor((area.w * .92 - PAD * 2 + CARD_GAP) / (card_w + CARD_GAP)))
  local width = count * (card_w + CARD_GAP) - CARD_GAP + PAD * 2
  local island = { x = math.floor(area.x + (area.w - width) / 2), y = area.y + DROP, w = width, h = card_h + PAD * 2, cards = {} }
  for index = 1, count do
    local shares = {}
    for part in texts[index]:gmatch("%S+") do
      local x, y, w, h = part:match("^([%d.]+),([%d.]+),([%d.]+),([%d.]+)")
      x, y, w, h = tonumber(x), tonumber(y), tonumber(w), tonumber(h)
      if upright then
        x, y, w, h = y, x, h, w
      end
      table.insert(shares, { x = x, y = y, w = w, h = h })
    end
    island.cards[index] = { x = island.x + PAD + (index - 1) * (card_w + CARD_GAP), y = island.y + PAD, w = card_w, h = card_h, shares = shares }
  end
  return island
end

-- The part under a point. The last one there is on top. What is between two cards
-- goes to the nearer one.
function M.on_island(island, point)
  for number, card in ipairs(island.cards) do
    local x, y = (point.x - card.x) / card.w, (point.y - card.y) / card.h
    if math.abs(x - .5) * card.w <= (card.w + CARD_GAP) / 2 + 1 and math.abs(y - .5) * card.h <= card.h / 2 + PAD then
      x, y = math.max(0, math.min(x, .999)), math.max(0, math.min(y, .999))
      local found
      for index, share in ipairs(card.shares) do
        if x >= share.x and x < share.x + share.w and y >= share.y and y < share.y + share.h then
          found = index
        end
      end
      if found then
        return card.shares[found], number, found
      end
    end
  end
end

local function send_island(now, monitor)
  local island = now.island
  local function box(of)
    return string.format("%.0f:%.0f:%.0f:%.0f", of.x - monitor.x, of.y - monitor.y, of.w, of.h)
  end
  local pill = { x = island.x + (island.w - PILL_W) / 2, y = island.y, w = PILL_W, h = PILL_H }
  tell("begin", monitor.name, box(island), box(pill))
  -- One by one, as Hyprland cuts a long event short.
  for _, card in ipairs(island.cards) do
    local parts = {}
    for _, share in ipairs(card.shares) do
      table.insert(parts, string.format("%.4f:%.4f:%.4f:%.4f", share.x, share.y, share.w, share.h))
    end
    tell("card", box(card), table.concat(parts, " "))
  end
end

local function near(island, point)
  local out = drag.open and CLOSES or 0
  local below = drag.open and island.h + CLOSES or OPENS
  return point.x >= island.x - out and point.x < island.x + island.w + out and point.y < island.y + below
end

local function look(now)
  local monitor = hl.get_monitor_at_cursor()
  if not monitor or monitor.active_special_workspace or not takes(monitor.active_workspace) then
    if now.monitor then
      now.monitor, now.share, now.said = nil, nil, nil
      tell("end")
    end
    return
  end
  if now.monitor ~= monitor.name then
    now.monitor, now.island, now.open, now.said = monitor.name, M.island(monitor), false, nil
    now.taken = taken_on(monitor.active_workspace, now.address)
    send_island(now, monitor)
  end

  local point = hl.get_cursor_pos()
  now.open = near(now.island, point)
  local share, card, part = M.at_edge(point, canvas.area_of(monitor)), nil, nil
  share = share and M.fit(share, now.taken)
  if now.open and not share then
    share, card, part = M.on_island(now.island, point)
  end
  now.share, now.card = share, card and now.island.cards[card]
  local cell = share and M.cell(share, monitor)
  local said = table.concat({
    now.open and "open" or "closed", (card or 0) .. ":" .. (part or 0),
    cell and string.format("%d:%d:%d:%d", cell.x - monitor.x, cell.y - monitor.y, cell.w, cell.h) or "",
  }, ",")
  if said ~= now.said then
    now.said = said
    tell("show", said)
  end
end

-- Out of its place, a window has its own size again, still under the pointer.
local function lift(now)
  local address = plugin("dragged") and hl.plugin.hyprbars.dragged()
  local window = address and window_at(address)
  if not window or not window.floating or not takes(window.workspace) then
    return false
  end
  now.address = address
  now.own = own_box(window)
  if in_place(window) then
    M.forget(window)
    hl.plugin.hyprbars.resize_dragged(now.own.w, now.own.h)
  end
  return true
end

local function follow(now)
  if drag ~= now then
    return
  end
  if not now.address then
    local point = hl.get_cursor_pos()
    if math.abs(point.x - now.from.x) + math.abs(point.y - now.from.y) >= MOVED and not lift(now) then
      drag = nil
      return
    end
  end
  if now.address then
    look(now)
  end
  hl.timer(function() follow(now) end, { type = "oneshot", timeout = CHECK_MS })
end

-- What a place is one of: the two halves, or the four quarters.
function M.parts(share)
  if share.w < .999 and share.h < .999 then
    return {
      { x = 0, y = 0, w = .5, h = .5 }, { x = .5, y = 0, w = .5, h = .5 },
      { x = 0, y = .5, w = .5, h = .5 }, { x = .5, y = .5, w = .5, h = .5 },
    }
  elseif share.w < .999 then
    return { { x = 0, y = 0, w = .5, h = 1 }, { x = .5, y = 0, w = .5, h = 1 } }
  end
  return { { x = 0, y = 0, w = 1, h = .5 }, { x = 0, y = .5, w = 1, h = .5 } }
end

-- Of those, the first that none of the places taken reaches into.
function M.free(parts, taken)
  for _, part in ipairs(parts) do
    local clear = true
    for _, other in ipairs(taken) do
      local across = math.min(part.x + part.w, other.x + other.w) - math.max(part.x, other.x)
      local down = math.min(part.y + part.h, other.y + other.h) - math.max(part.y, other.y)
      clear = clear and not (across > .01 and down > .01)
    end
    if clear then
      return part
    end
  end
end

local function withdraw()
  if not offer then
    return
  end
  if offer.box then
    tell("offered")
  end
  if offer.typing then
    offer.typing:remove()
  end
  offer = nil
end

local function has_tag(window, wanted)
  for _, tag in ipairs(window.tags or {}) do
    if tag == wanted then
      return true
    end
  end
end

M.withdraw = withdraw

-- Offers the windows that have no place for the next space left. A key or a click
-- anywhere else ends it, and does what it always does.
local function offer_next(now)
  if offer ~= now then
    return
  end
  local workspace = hl.get_active_workspace()
  if not workspace or workspace.id ~= now.workspace or not takes(workspace) then
    return withdraw()
  end
  local taken, others = {}, {}
  for _, window in ipairs(hl.get_workspace_windows(tostring(workspace.id))) do
    if window.mapped and window.floating and not window.pinned and not window.hidden then
      if (window.fullscreen or 0) ~= 0 then
        return withdraw()
      end
      local share = in_place(window)
      if share then
        table.insert(taken, share)
      elseif has_tag(window, FLOATED_TAG) then
        table.insert(others, window)
      end
    end
  end
  local parts = {}
  for index, part in ipairs(now.parts) do
    parts[index] = M.fit(part, taken)
  end
  local part = M.free(parts, taken)
  if not part or #others == 0 then
    return withdraw()
  end
  local function used(window)
    local id = window.focus_history_id or -1
    return id < 0 and math.huge or id
  end
  table.sort(others, function(a, b)
    if used(a) ~= used(b) then
      return used(a) < used(b)
    end
    return a.address < b.address
  end)
  now.list = {}
  local names = {}
  for index = 1, math.min(#others, MOST_OFFERED) do
    now.list[index] = others[index].address
    names[index] = others[index].address:gsub("^0x", "")
  end
  local monitor = workspace.monitor
  now.part, now.box = part, M.cell(part, monitor)
  now.typing = now.typing or hl.on("input.keyboard.key", withdraw)
  tell("offer", monitor.name, string.format("%d:%d:%d:%d", now.box.x - monitor.x, now.box.y - monitor.y, now.box.w, now.box.h), table.concat(names, ";"))
end

local function offer_after(now)
  offer = now
  hl.timer(function() offer_next(now) end, { type = "oneshot", timeout = SETTLED_MS })
end

-- Said by the shell for the one that was clicked.
function M.choose(index)
  local now = offer
  local window = now and now.list and window_at(now.list[index] or "")
  if not window then
    return withdraw()
  end
  M.place(window, now.part)
  local at = "address:" .. window.address
  hl.dispatch(hl.dsp.focus({ window = at }))
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = at }))
  tell("offered")
  now.list, now.box = nil, nil
  offer_after(now)
end

function M.offers(choice)
  offering = choice ~= "off"
  if not offering then
    withdraw()
  end
  return true
end

local watching = false

watch = function()
  if watching then
    return
  end
  watching = true
  hl.bind("mouse:272", function()
    local box, point = offer and offer.box, hl.get_cursor_pos()
    if box and not (point.x >= box.x and point.x < box.x + box.w and point.y >= box.y and point.y < box.y + box.h) then
      withdraw()
    end
    -- Away from the edges of the snapped windows, none of them is resized. Another
    -- may lie behind them.
    local workspace = hl.get_active_workspace()
    for _, window in ipairs(takes(workspace) and hl.get_workspace_windows(tostring(workspace.id)) or {}) do
      if snapped(window) and point.x >= window.at.x + GRIP and point.x < window.at.x + window.size.x - GRIP
        and point.y >= window.at.y + GRIP and point.y < window.at.y + window.size.y - GRIP then
        return
      end
    end
    M.hold(true)
  end, { non_consuming = true, ignore_mods = true })
  hl.bind("mouse:272", function()
    -- Hyprland hears of the button after this.
    if joined then
      hl.timer(M.let_go, { type = "oneshot", timeout = CHECK_MS })
    end
  end, { non_consuming = true, ignore_mods = true, release = true })
  for _, event in ipairs({ "window.open", "window.close", "window.fullscreen", "workspace.active", "workspace.special_active" }) do
    hl.on(event, withdraw)
  end
end

-- With Super held, a press alone may be only a click.
function M.pressed()
  local workspace = hl.get_active_workspace()
  if takes(workspace) then
    drag = { from = hl.get_cursor_pos() }
    follow(drag)
  end
end

-- By the titlebar, the pointer has already moved.
function M.dragged()
  withdraw()
  local now = {}
  drag = lift(now) and now or nil
  if drag then
    follow(drag)
  end
end

function M.dropped()
  local ended = drag
  drag = nil
  if not ended or not ended.address then
    session.changed()
    return
  end
  -- The pointer can have gone on since the last look.
  drag = ended
  look(ended)
  drag = nil
  tell("end")
  local window = window_at(ended.address)
  if window and ended.share then
    M.place(window, ended.share, ended.own)
    if offering and (ended.share.w < .999 or ended.share.h < .999) then
      offer_after({ workspace = window.workspace.id, parts = ended.card and ended.card.shares or M.parts(ended.share) })
    end
  end
end

-- Where an arrow takes a window. The screen has two columns and two rows, and a
-- window goes to one side of them, then along to both.
function M.step(share, direction)
  local across, down = "both", "both"
  if share then
    across = share.w > .999 and "both" or share.x < .001 and "first" or share.x + share.w > .999 and "last" or "both"
    down = share.h > .999 and "both" or share.y < .001 and "first" or share.y + share.h > .999 and "last" or "both"
  end
  local to = (direction == "l" or direction == "u") and "first" or "last"
  if direction == "l" or direction == "r" then
    if across == to then
      down = "both"
    end
    across = to
  elseif down == to and across == "both" then
    -- Up from the top half is the whole screen.
    down = to == "first" and "both" or to
  else
    if down == to then
      across = "both"
    end
    down = to
  end
  return {
    x = across == "last" and .5 or 0, y = down == "last" and .5 or 0,
    w = across == "both" and 1 or .5, h = down == "both" and 1 or .5,
  }
end

-- Super + Shift + an arrow. There is no other window to trade places with here.
function M.move(direction)
  local window = hl.get_active_window()
  if not window or not window.floating or not takes(window.workspace) then
    return false
  end
  local state = window.fullscreen or 0
  if state == 1 then
    -- Back to what it was, which is its own size or a place.
    maximize(window, "unset")
    if direction == "u" or direction == "d" then
      return true
    end
    window = window_at(window.address)
  elseif state ~= 0 then
    return true
  end
  M.place(window, M.fit(M.step(in_place(window), direction), taken_on(window.workspace, window.address)))
  return true
end

-- Super + T, which has nothing to tile here: out of its place, or into the half
-- the window is mostly in.
function M.toggle()
  local window = hl.get_active_window()
  if not window or not window.workspace or (window.workspace.id or 0) < 1 or not floats(window.workspace) then
    return false
  end
  if canvas.is(window.workspace.id) or not window.floating or (window.fullscreen or 0) ~= 0 then
    return window.floating
  end
  if not loosen(window) then
    local area = canvas.area_of(window.monitor)
    local half = M.step(nil, window.at.x + window.size.x / 2 < area.x + area.w / 2 and "l" or "r")
    M.place(window, M.fit(half, taken_on(window.workspace, window.address)))
  end
  return true
end

function M.set_up(check)
  floats = check
  local file = io.open(OFFER_FILE, "r")
  if file then
    M.offers(file:read("l"))
    file:close()
  end
  o.snap = M
  for _, window in ipairs(hl.get_windows()) do
    if snapped(window) then
      return watch()
    end
  end
end

return M
