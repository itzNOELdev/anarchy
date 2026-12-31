-- Puts the tiled windows of a workspace back as they were, from the boxes they had.
--
-- Finding the splits of a Dwindle in its boxes is after
-- asmyshlyaev177/omarchy-last-session (MIT, Copyright (c) 2026 Aleksandr
-- Smyshliaev). Layouts that go by the order of their windows only need them traded
-- until each is where it was.

local deck = require("default.hypr.deck")

local M = {}

-- Boxes are whole pixels, so one that is back can still be a little off.
local SLACK = 4
-- What Dwindle keeps a split's share within, where 1 is half and half.
local LEAST, MOST = 0.1, 1.9
-- Zones and Atlas know where their own windows go (session.lua), and a Deck only has
-- an order.
local KNOWS = { ["lua:atlas"] = true, ["lua:zones"] = true, ["lua:deck"] = true }

local function run(dispatcher)
  return hl.dispatch(dispatcher)
end

local function at(address)
  return "address:" .. address
end

local function box_of(address)
  local window = hl.get_window(at(address))
  return window and { x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y }
end

local function near(a, b)
  return a and b and math.abs(a.x - b.x) <= 1 and math.abs(a.y - b.y) <= 1
    and math.abs(a.w - b.w) <= 1 and math.abs(a.h - b.h) <= 1
end

local function all_there(tiles)
  for _, tile in ipairs(tiles) do
    if not near(box_of(tile.window), tile) then
      return false
    end
  end
  return true
end

local function border()
  return tonumber(hl.get_config("general.border_size")) or 0
end

local function around(tiles)
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  for _, tile in ipairs(tiles) do
    left, top = math.min(left, tile.x), math.min(top, tile.y)
    right, bottom = math.max(right, tile.x + tile.w), math.max(bottom, tile.y + tile.h)
  end
  return { x = left, y = top, w = right - left, h = bottom - top }
end

-- The splits that give these boxes: a tile, or an axis with the share before it and
-- the two sides. Nil if no straight line parts them. The line nearest the middle
-- is tried first, as a grid can be split either way. The area reaches halfway into the
-- gap to a neighbour.
function M.splits(tiles, area)
  if #tiles == 1 then
    return tiles[1]
  end
  local lines = {}
  if not area then
    local edge = border()
    area = around(tiles)
    area = { x = area.x - edge, y = area.y - edge, w = area.w + 2 * edge, h = area.h + 2 * edge }
  end
  for _, axis in ipairs({ "x", "y" }) do
    local size = axis == "x" and "w" or "h"
    local sorted = table.move(tiles, 1, #tiles, 1, {})
    table.sort(sorted, function(a, b) return a[axis] < b[axis] end)
    local reach = -math.huge
    for count = 1, #sorted - 1 do
      reach = math.max(reach, sorted[count][axis] + sorted[count][size])
      local start = sorted[count + 1][axis]
      if start >= reach - SLACK then
        local cut = (reach + start) / 2 - area[axis]
        table.insert(lines, { axis = axis, size = size, cut = cut, share = 2 * cut / area[size], count = count, sorted = sorted })
      end
    end
  end
  table.sort(lines, function(a, b) return math.abs(a.share - 1) < math.abs(b.share - 1) end)
  for _, line in ipairs(lines) do
    local before = { x = area.x, y = area.y, w = area.w, h = area.h }
    local after = { x = area.x, y = area.y, w = area.w, h = area.h }
    before[line.size] = line.cut
    after[line.axis], after[line.size] = area[line.axis] + line.cut, area[line.size] - line.cut
    local first = M.splits(table.move(line.sorted, 1, line.count, 1, {}), before)
    local second = first and M.splits(table.move(line.sorted, line.count + 1, #line.sorted, 1, {}), after)
    if second then
      return { axis = line.axis, share = math.max(LEAST, math.min(MOST, line.share)), first = first, second = second }
    end
  end
end

local function first_of(tree)
  while tree.axis do
    tree = tree.first
  end
  return tree.window
end

-- Dwindle splits the window in use, so each split is made by tiling the first window
-- of its second side on the first of its first.
local function split(tree)
  if not tree.axis then
    return
  end
  local first, second = first_of(tree.first), first_of(tree.second)
  run(hl.dsp.focus({ window = at(first) }))
  run(hl.dsp.layout("preselect " .. (tree.axis == "x" and "r" or "d")))
  run(hl.dsp.window.float({ action = "off", window = at(second) }))
  run(hl.dsp.focus({ window = at(first) }))
  run(hl.dsp.layout(string.format("splitratio %.4f exact", tree.share)))
  split(tree.first)
  split(tree.second)
end

-- With the bar of tabs above a group, which is of its tile and not of its window.
local function with_bars(tiles, area)
  local out = {}
  for index, tile in ipairs(tiles) do
    local top = tile.y
    if tile.grouped then
      top = area.y + border()
      for _, other in ipairs(tiles) do
        if other ~= tile and other.x < tile.x + tile.w and other.x + other.w > tile.x and other.y + other.h <= tile.y then
          top = math.max(top, other.y + other.h + area.gap)
        end
      end
      top = math.min(top, tile.y)
    end
    out[index] = { window = tile.window, x = tile.x, y = top, w = tile.w, h = tile.h + tile.y - top }
  end
  return out
end

local function dwindle(tiles, area)
  local tree = M.splits(with_bars(tiles, area))
  if not tree or not tree.axis then
    return
  end
  local first = first_of(tree)
  for _, tile in ipairs(tiles) do
    if tile.window ~= first then
      run(hl.dsp.window.float({ action = "on", window = at(tile.window) }))
    end
  end
  split(tree)
end

-- Trades windows until each is where it was. A place is known by the box nearest it.
local function trade(tiles)
  for index, tile in ipairs(tiles) do
    local nearest, least = nil, math.huge
    for other = index, #tiles do
      local box = box_of(tiles[other].window)
      local distance = box and math.abs(box.x - tile.x) + math.abs(box.y - tile.y) or math.huge
      if distance < least then
        nearest, least = tiles[other].window, distance
      end
    end
    if nearest and nearest ~= tile.window then
      run(hl.dsp.window.swap({ window = at(tile.window), target = at(nearest) }))
    end
  end
end

-- The windows beside Master's main one, in order and at their own heights, or widths
-- with the main one on top. A window gives and takes from the one after it.
local function stack(tiles, wide)
  local across, size = wide and "y" or "x", wide and "h" or "w"
  table.sort(tiles, function(a, b) return a[across] < b[across] end)
  local now = table.move(tiles, 1, #tiles, 1, {})
  local boxes = {}
  for _, tile in ipairs(tiles) do
    boxes[tile.window] = box_of(tile.window)
    if not boxes[tile.window] then
      return
    end
  end
  table.sort(now, function(a, b) return boxes[a.window][across] < boxes[b.window][across] end)
  for index, tile in ipairs(tiles) do
    if now[index] ~= tile then
      run(hl.dsp.window.swap({ window = at(tile.window), target = at(now[index].window) }))
      for other = index + 1, #now do
        if now[other] == tile then
          now[index], now[other] = tile, now[index]
          break
        end
      end
    end
  end
  -- What one takes is not always all from the next, so it is gone over again.
  for _ = 1, 3 do
    local moved = false
    for index = 1, #tiles - 1 do
      local box = box_of(tiles[index].window)
      local more = box and tiles[index][size] - box[size] or 0
      if math.abs(more) > 1 then
        moved = true
        run(hl.dsp.window.resize({ x = wide and 0 or more, y = wide and more or 0, relative = true, window = at(tiles[index].window) }))
      end
    end
    if not moved then
      break
    end
  end
end

-- Master's main window is the largest that has its side of the area to itself. One of the
-- others can be larger still.
local function main_of(boxes)
  local area, most = around(boxes), nil
  for _, box in ipairs(boxes) do
    local alone = box.w > area.w - SLACK or box.h > area.h - SLACK
    if not most or alone and not most.alone or alone == most.alone and box.w * box.h > most.box.w * most.box.h then
      most = { box = box, alone = alone }
    end
  end
  return most and most.box
end

-- The side Master's main window is on.
local function side_of(main, area)
  local left, top = main.x <= area.x + SLACK, main.y <= area.y + SLACK
  local right = main.x + main.w >= area.x + area.w - SLACK
  if main.h > area.h - SLACK then
    return left and "left" or right and "right" or "center"
  end
  return top and "top" or "bottom"
end

local function master(tiles, on)
  local whole = with_bars(tiles, on)
  local area, main = around(whole), main_of(whole)
  local boxes = {}
  for _, tile in ipairs(tiles) do
    local box = box_of(tile.window)
    table.insert(boxes, box and { x = box.x, y = box.y, w = box.w, h = box.h, grouped = tile.grouped })
  end
  boxes = with_bars(boxes, on)
  local side = side_of(main, area)
  if #tiles > 1 and #boxes == #tiles and side_of(main_of(boxes), around(boxes)) ~= side then
    run(hl.dsp.focus({ window = at(main.window) }))
    run(hl.dsp.layout("orientation" .. side))
  end
  trade(tiles)
  -- Half of the space between it and the others is its own, on each side with others.
  local wide = main.h > area.h - SLACK
  local from, size = wide and "x" or "y", wide and "w" or "h"
  local before, after = math.huge, math.huge
  for _, tile in ipairs(whole) do
    if tile ~= main and tile[from] < main[from] then
      before = math.min(before, main[from] - tile[from] - tile[size])
    elseif tile ~= main then
      after = math.min(after, tile[from] - main[from] - main[size])
    end
  end
  local edge = border()
  local own = main[size] + (before < math.huge and before / 2 or edge) + (after < math.huge and after / 2 or edge)
  local share = own / (area[size] + 2 * edge)
  if share < 1 then
    run(hl.dsp.focus({ window = at(main.window) }))
    run(hl.dsp.layout(string.format("mfact exact %.4f", share)))
  end
  local sides = {}
  for _, tile in ipairs(tiles) do
    if tile.window ~= main.window then
      local side = (wide and tile.x or tile.y) < (wide and main.x or main.y) and "before" or "after"
      sides[side] = sides[side] or {}
      table.insert(sides[side], tile)
    end
  end
  for _, side in pairs(sides) do
    stack(side, wide)
  end
end

-- One column after another, and in each the windows below the first are taken in
-- from the next.
local function scrolling(tiles, down, area)
  local along, across = down and "y" or "x", down and "x" or "y"
  local length = down and "h" or "w"
  local columns = {}
  table.sort(tiles, function(a, b)
    if math.abs(a[along] - b[along]) > SLACK then
      return a[along] < b[along]
    end
    return a[across] < b[across]
  end)
  for _, tile in ipairs(tiles) do
    local column = columns[#columns]
    if column and math.abs(column[1][along] - tile[along]) <= SLACK then
      table.insert(column, tile)
    else
      table.insert(columns, { tile })
    end
  end
  -- Tiled again one by one, they are a column each, in this order.
  for index, tile in ipairs(tiles) do
    if index > 1 then
      run(hl.dsp.window.float({ action = "on", window = at(tile.window) }))
    end
  end
  for index, tile in ipairs(tiles) do
    if index > 1 then
      run(hl.dsp.focus({ window = at(tiles[index - 1].window) }))
      run(hl.dsp.window.float({ action = "off", window = at(tile.window) }))
    end
  end
  for _, column in ipairs(columns) do
    for index = 2, #column do
      run(hl.dsp.focus({ window = at(column[1].window) }))
      run(hl.dsp.layout("consume"))
    end
    run(hl.dsp.focus({ window = at(column[1].window) }))
    run(hl.dsp.layout(string.format("colresize %.4f", math.min(1, (column[1][length] + area.gap) / area[length]))))
  end
end

-- What focusing windows changes: how far a Scrolling is scrolled, and the order of the
-- cards of a Deck, which the ones in front reach further to the side. The workspace
-- has to be the one shown.
function M.view_back(workspace, tiles, down)
  if workspace.tiled_layout == "lua:deck" then
    local cards = {}
    for index, tile in ipairs(tiles) do
      cards[index] = { window = tile.window, x = tile.x, used = index }
    end
    table.sort(cards, function(a, b)
      return a.x == b.x and a.used < b.used or a.x < b.x
    end)
    for index, card in ipairs(cards) do
      cards[index] = card.window
    end
    deck.order(workspace.id, cards)
    return
  end
  local axis = down and "y" or "x"
  local tile = tiles[1]
  local box = workspace.tiled_layout == "scrolling" and tile and box_of(tile.window)
  local by = box and tile[axis] - box[axis] or 0
  if math.abs(by) >= 1 then
    run(hl.dsp.layout(string.format("move %+d", by // 1)))
  end
end

-- The largest box the others leave free, in the layouts that fill their area.
function M.hole(workspace, tiles, area)
  if workspace.tiled_layout ~= "dwindle" and workspace.tiled_layout ~= "master" then
    return
  end
  tiles = with_bars(tiles, area)
  local edge = border()
  local left, top = area.x + edge, area.y + edge
  local right, bottom = area.x + area.w - edge, area.y + area.h - edge
  local xs, ys, x2s, y2s = { left }, { top }, { right }, { bottom }
  for _, tile in ipairs(tiles) do
    table.insert(xs, tile.x + tile.w + area.gap)
    table.insert(ys, tile.y + tile.h + area.gap)
    table.insert(x2s, tile.x - area.gap)
    table.insert(y2s, tile.y - area.gap)
  end
  local function is_free(x, y, x2, y2)
    for _, tile in ipairs(tiles) do
      if x < tile.x + tile.w and x2 > tile.x and y < tile.y + tile.h and y2 > tile.y then
        return false
      end
    end
    return true
  end
  local best
  for _, x in ipairs(xs) do
    for _, y in ipairs(ys) do
      for _, x2 in ipairs(x2s) do
        for _, y2 in ipairs(y2s) do
          local w, h = x2 - x, y2 - y
          if w > 3 and h > 3 and (not best or w * h > best.w * best.h) and is_free(x, y, x2, y2) then
            best = { x = x, y = y, w = w, h = h }
          end
        end
      end
    end
  end
  return best
end

-- `tiles` have the box each window had, and its address now. The workspace has to be
-- the one shown.
function M.put_back(workspace, tiles, area, down)
  local layout = workspace.tiled_layout
  if #tiles < 2 or KNOWS[layout] or all_there(tiles) then
    return
  end
  if layout == "dwindle" then
    dwindle(tiles, area)
  elseif layout == "scrolling" then
    scrolling(tiles, down, area)
  elseif layout == "master" then
    master(tiles, area)
  else
    trade(tiles)
  end
end

return M
