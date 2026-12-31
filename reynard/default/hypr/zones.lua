-- Zones: areas that stay where they are, whatever is open. A new window takes
-- the first empty one, and shares the one in use once all are taken, as tabs.
-- layouts.lua puts it on the hotkeys, tabs.lua shows who shares an area, and the
-- shell lights up the areas while a window is dragged (shell/plugins/zones/).

local paths = require("default.hypr.paths")
local session = require("default.hypr.session")
local tabs = require("default.hypr.tabs")

local M = {}

local SETS_FILE = paths.state_home .. "/reynard/zones"
local FULL_FILE = paths.state_home .. "/reynard/zones-when-full"
-- On a window that floats because every area was taken as it opened.
local LOOSE_TAG = "reynard-zone-loose"
-- Its size, in shares of the screen, and how far each steps on from the last.
local LOOSE_W, LOOSE_H, LOOSE_STEP = .6, .65, 28
-- How near a border between two areas a window takes both.
local BORDER = 40
local CHECK_MS = 16
-- How long a workspace's windows may still be coming back after a reload.
local NEW_MS = 1000
-- On a window that floats because its area lies on another, so it is known again
-- after a reload.
local OVER_TAG = "reynard-zone-over"
-- The areas a window is on, as 1+2, for finding it there after a reload.
local AT_TAG = "reynard-zone-at-"

-- Each area as x, y, width and height in shares of the screen. One marked
-- `over` lies on another, so its window floats: Hyprland draws the tiled window
-- in use over every other. By name in small letters, as they are in the
-- ready-made ones and then your own.
M.SETS = {}
local READY_MADE = paths.reynard_path .. "/default/reynard/zones"
local OWN = paths.config_home .. "/reynard/zones"
local first_set
-- Their names, in that order.
M.ORDER = {}

-- A set that is as it was stays the same table, so its windows stay put.
local function load_sets()
  local before = M.SETS
  M.SETS, M.ORDER, first_set = {}, {}, nil
  for _, path in ipairs({ READY_MADE, OWN }) do
    local file = io.open(path, "r")
    for line in file and file:lines() or function() end do
      local name, text = line:match("^([^|]+)|([^|]+)")
      local key = name and name:lower()
      if key and not M.SETS[key] then
        local set = { text = text, own = path == OWN }
        for area in text:gmatch("%S+") do
          local x, y, w, h, rest = area:match("^([%d.]+),([%d.]+),([%d.]+),([%d.]+)(.*)$")
          x, y, w, h = tonumber(x), tonumber(y), tonumber(w), tonumber(h)
          if x and y and w and h and w > 0 and h > 0 then
            table.insert(set, { x, y, w, h, over = rest == ",over" })
          end
        end
        -- The first can't lie on another: it is where windows go back to.
        if #set > 0 and not set[1].over then
          M.SETS[key] = before[key] and before[key].text == text and before[key] or set
          first_set = first_set or key
          table.insert(M.ORDER, key)
        end
      end
    end
    if file then
      file:close()
    end
  end
end

load_sets()

-- By workspace: its set, where its areas are, and the places taken. A place has
-- the areas it covers, the windows in it, and the one in front.
local workspaces = {}
-- Those that have gone on to another layout. Hyprland still asks for them to be
-- laid out until it has too, and always does under Floating.
local gone = {}
-- By monitor.
local chosen = {}
local drag
local button_down = false

-- The areas on a screen. On an upright one the set lies on its side.
function M.boxes(set, area)
  local upright = area.h > area.w
  local boxes = {}
  for index, share in ipairs(set) do
    local x, y, w, h = share[1], share[2], share[3], share[4]
    if upright then
      x, y, w, h = y, x, h, w
    end
    boxes[index] = { x = area.x + area.w * x, y = area.y + area.h * y, w = area.w * w, h = area.h * h, over = share.over }
  end
  return boxes
end

local function around(boxes, areas)
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  for _, index in ipairs(areas) do
    local box = boxes[index]
    x0, y0 = math.min(x0, box.x), math.min(y0, box.y)
    x1, y1 = math.max(x1, box.x + box.w), math.max(y1, box.y + box.h)
  end
  return { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
end

local function covers(place, area)
  for _, index in ipairs(place.areas) do
    if index == area then
      return true
    end
  end
  return false
end

local function place_on(state, area)
  for _, place in ipairs(state.places) do
    if covers(place, area) then
      return place
    end
  end
end

local function place_of(state, address)
  for _, place in ipairs(state.places) do
    for index, other in ipairs(place.windows) do
      if other == address then
        return place, index
      end
    end
  end
end

local function first_empty(state)
  for area in ipairs(state.boxes) do
    if not place_on(state, area) then
      return area
    end
  end
end

local function remove(state, address)
  local place, index = place_of(state, address)
  if place then
    table.remove(place.windows, index)
    if place.front == address then
      place.front = nil
    end
  end
  return place
end

local function prune(state)
  for index = #state.places, 1, -1 do
    if #state.places[index].windows == 0 then
      table.remove(state.places, index)
    end
  end
end

local function add(state, areas, address)
  local place = place_on(state, areas[1])
  if not place then
    place = { areas = areas, windows = {} }
    table.insert(state.places, place)
  end
  local at = #place.windows + 1
  for index, other in ipairs(place.windows) do
    at = other == place.front and index + 1 or at
  end
  table.insert(place.windows, at, address)
  place.front = address
  return place
end

-- Where a window without a place goes.
local function settle(state, address)
  local empty = first_empty(state)
  if empty then
    return add(state, { empty }, address)
  end
  local used = place_of(state, state.used) or state.places[1]
  if state.boxes[used.areas[1]].over then
    used = place_on(state, 1)
  end
  return add(state, used.areas, address)
end

-- Puts a window on the given areas. It trades with one that has them already;
-- the windows of several smaller places go where it came from, or where there is
-- room, and share its place otherwise.
function M.put(state, address, areas)
  local from = place_of(state, address)
  local met = {}
  for _, place in ipairs(state.places) do
    for _, area in ipairs(areas) do
      if covers(place, area) then
        table.insert(met, place)
        break
      end
    end
  end

  if #met == 1 and #areas <= #met[1].areas then
    local place = met[1]
    if place == from then
      place.areas = areas
      return
    end
    local other = place.front or place.windows[1]
    if not from then
      add(state, place.areas, address)
      return
    end
    local _, at = place_of(state, address)
    local _, there = place_of(state, other)
    from.windows[at], place.windows[there] = other, address
    from.front, place.front = other, address
    return
  end

  remove(state, address)
  local moved = {}
  for _, place in ipairs(met) do
    for _, window in ipairs(place.windows) do
      table.insert(moved, window)
    end
    place.windows = {}
  end
  prune(state)
  local place = add(state, areas, address)
  local back = from and #from.windows > 0 and from.areas
  if not back and from then
    back = from.areas
    for _, area in ipairs(from.areas) do
      back = not place_on(state, area) and back
    end
  end
  for _, window in ipairs(moved) do
    local empty = first_empty(state)
    add(state, back or empty and { empty } or areas, window)
  end
  place.front = address
end

-- The areas under a point: the one there, or two that share a whole border next
-- to it. One lying on another comes first.
function M.under(boxes, point)
  local here
  for index, box in ipairs(boxes) do
    if point.x >= box.x and point.x < box.x + box.w and point.y >= box.y and point.y < box.y + box.h
      and (not here or box.over) then
      here = index
    end
  end
  if not here or boxes[here].over then
    return here and { here }
  end

  local box, best, nearest = boxes[here], nil, BORDER
  local function same(a, b)
    return math.abs(a - b) < 2
  end
  for index, other in ipairs(boxes) do
    if index ~= here and not other.over then
      local distance
      if same(box.y, other.y) and same(box.h, other.h) then
        distance = same(box.x + box.w, other.x) and other.x - point.x or same(other.x + other.w, box.x) and point.x - box.x
      elseif same(box.x, other.x) and same(box.w, other.w) then
        distance = same(box.y + box.h, other.y) and other.y - point.y or same(other.y + other.h, box.y) and point.y - box.y
      end
      if distance and distance < nearest then
        best, nearest = index, distance
      end
    end
  end
  return best and { math.min(here, best), math.max(here, best) } or { here }
end

-- The box an arrow leads to: the nearest one that way, and of those the one
-- most beside this one.
function M.beside(boxes, from, direction)
  local axis, size = "x", "w"
  local across, across_size = "y", "h"
  if direction == "u" or direction == "d" then
    axis, size, across, across_size = across, across_size, axis, size
  end
  local forward = direction == "r" or direction == "d"
  local own = boxes[from]
  local best, best_distance, best_shared
  for index, box in pairs(boxes) do
    if index ~= from then
      local distance, shared
      if own.over or box.over then
        -- One lies on the other, so their middles are compared.
        distance = box[axis] + box[size] / 2 - own[axis] - own[size] / 2
        distance = forward and distance or -distance
        shared = distance > 1 and math.huge or 0
      else
        distance = forward and box[axis] - own[axis] - own[size] or own[axis] - box[axis] - box[size]
        shared = math.min(own[across] + own[across_size], box[across] + box[across_size]) - math.max(own[across], box[across])
      end
      if distance > -2 and shared > 1
        and (not best or distance < best_distance - 2 or (distance < best_distance + 2 and shared > best_shared)) then
        best, best_distance, best_shared = index, distance, shared
      end
    end
  end
  return best
end

-- What a new window does when every area is taken: "share" one, or "float".
local when_full = "share"

function M.when_full(choice)
  when_full = choice
  return true
end

local loaded = false

local function load_chosen()
  if loaded then
    return
  end
  loaded = true
  local file = io.open(FULL_FILE, "r")
  if file then
    when_full = file:read("l") or when_full
    file:close()
  end
  file = io.open(SETS_FILE, "r")
  if not file then
    return
  end
  for line in file:lines() do
    local monitor, name = line:match("^([^\t]+)\t([^\t]+)$")
    if monitor then
      chosen[monitor] = name
    end
  end
  file:close()
end

local function save_chosen()
  local lines = {}
  for monitor, name in pairs(chosen) do
    table.insert(lines, monitor .. "\t" .. name .. "\n")
  end
  table.sort(lines)
  local file = io.open(SETS_FILE .. ".new", "w")
  if not file then
    return
  end
  local written = file:write(table.concat(lines))
  if file:close() and written then
    os.rename(SETS_FILE .. ".new", SETS_FILE)
  end
end

function M.chosen(monitor)
  load_chosen()
  local name = monitor and chosen[monitor.name]
  return M.SETS[name] and name or first_set
end

-- Lays the workspace in use out again. Other layouts don't know the message.
local function refresh()
  local monitor = hl.get_active_monitor()
  local workspace = monitor and (monitor.active_special_workspace or monitor.active_workspace)
  if workspace and workspace.tiled_layout == "lua:zones" then
    hl.dispatch(hl.dsp.layout("refresh"))
  end
end

-- Another set for the screen in use, or for the one named. One only being looked
-- at isn't saved.
function M.choose(name, monitor_name, looking)
  local monitor = monitor_name and hl.get_monitor(monitor_name) or hl.get_active_monitor()
  name = name:lower()
  if not M.SETS[name] or not monitor then
    return false
  end
  load_chosen()
  chosen[monitor.name] = name
  if not looking then
    save_chosen()
  end
  refresh()
  return true
end

-- Your own sets were changed.
function M.reload()
  load_sets()
  refresh()
  return true
end

local function window_at(address)
  return hl.get_window("address:" .. address)
end

local function put_back(address)
  local window = window_at(address)
  if window then
    for _, tag in ipairs({ OVER_TAG, LOOSE_TAG }) do
      if tabs.has_tag(window, tag) then
        hl.dispatch(hl.dsp.window.tag({ tag = "-" .. tag, window = "address:" .. address }))
      end
    end
    if window.floating then
      hl.dispatch(hl.dsp.window.float({ action = "off", window = "address:" .. address }))
    end
  end
end

-- A window over the others floats, and one that no longer is goes back. Done
-- after the layout, which either would run again.
local function float_over(id, state)
  local wanted = {}
  for _, place in ipairs(state.places) do
    if state.boxes[place.areas[1]].over then
      for _, address in ipairs(place.windows) do
        wanted[address] = state.boxes[place.areas[1]]
      end
    end
  end
  for address in pairs(state.over) do
    if not wanted[address] then
      state.over[address] = nil
      state.back[address] = true
      hl.timer(function() put_back(address) end, { type = "oneshot", timeout = 1 })
    end
  end
  for address, box in pairs(wanted) do
    local at = string.format("%.0f %.0f %.0f %.0f", box.x, box.y, box.w, box.h)
    if state.over[address] ~= at and not (drag and drag.address == address) then
      state.over[address] = at
      hl.timer(function()
        if workspaces[id] ~= state or state.over[address] ~= at or not window_at(address) then
          return
        end
        local window = "address:" .. address
        hl.dispatch(hl.dsp.window.tag({ tag = "+" .. OVER_TAG, window = window }))
        hl.dispatch(hl.dsp.window.float({ action = "on", window = window }))
        hl.dispatch(hl.dsp.window.resize({ x = math.floor(box.w), y = math.floor(box.h), window = window }))
        hl.dispatch(hl.dsp.window.move({ x = math.floor(box.x), y = math.floor(box.y), window = window }))
      end, { type = "oneshot", timeout = 1 })
    end
  end
end

local function show(id, state)
  local told = {}
  for _, place in ipairs(state.places) do
    if not state.boxes[place.areas[1]].over then
      local key = "zones-" .. id .. "-" .. place.areas[1]
      told[key] = true
      tabs.show(key, place.windows, place.front)
    end
  end
  for key in pairs(state.told) do
    if not told[key] then
      tabs.forget(key)
    end
  end
  state.told = told
end

local function tell(...)
  hl.dispatch(hl.dsp.event(table.concat({ "reynard-zones", ... }, ",")))
end

-- Opens the editor (shell/plugins/zones/) on the screen in use, with the room
-- that windows have on it.
function M.edit()
  local monitor = hl.get_active_monitor()
  if not monitor then
    return false
  end
  local gaps, reserved = hl.get_config("general.gaps_out"), monitor.reserved
  local function edge(side)
    return string.format("%.0f", reserved[side] + (type(gaps) == "table" and gaps[side] or tonumber(gaps) or 0))
  end
  tell("edit", monitor.name, table.concat({ edge("left"), edge("top"), edge("right"), edge("bottom") }, ":"), M.chosen(monitor))
  return true
end

local function state_at_pointer()
  local monitor = hl.get_monitor_at_cursor()
  local workspace = monitor and (monitor.active_special_workspace or monitor.active_workspace)
  local state = workspace and workspace.tiled_layout == "lua:zones" and workspaces[tostring(workspace.id)]
  return state, monitor, workspace
end

local function follow_drag(now)
  if drag ~= now then
    return
  end
  local state, monitor = state_at_pointer()
  local areas = state and M.under(state.boxes, hl.get_cursor_pos())
  local lit = areas and monitor.name .. ":" .. table.concat(areas, "+") or ""
  if lit ~= now.lit then
    now.lit, now.areas, now.state = lit, areas, state
    if areas then
      local list = {}
      for _, box in ipairs(state.boxes) do
        table.insert(list, string.format("%.0f:%.0f:%.0f:%.0f", box.x - monitor.x, box.y - monitor.y, box.w, box.h))
      end
      tell("show", monitor.name, table.concat(list, ";"), table.concat(areas, "+"))
    else
      tell("hide")
    end
  end
  hl.timer(function() follow_drag(now) end, { type = "oneshot", timeout = CHECK_MS })
end

-- Hyprland takes a tiled window out of the layout as it is dragged, by its
-- titlebar as well, and puts it back as the button is let go.
local function lifted(address)
  if button_down and not drag then
    drag = { address = address }
    follow_drag(drag)
  end
  return drag and drag.address == address
end

function M.press()
  button_down = true
end

local function let_go()
  button_down = false
  local ended = drag
  if not ended then
    return
  end
  -- Hyprland hears of the button after this.
  hl.timer(function()
    if drag ~= ended then
      return
    end
    drag = nil
    tell("hide")
    local window = window_at(ended.address)
    local state = ended.state
    if window and state and ended.areas and state == workspaces[tostring(window.workspace and window.workspace.id)] then
      M.put(state, ended.address, ended.areas)
      state.used = ended.address
    end
    refresh()
  end, { type = "oneshot", timeout = 10 })
end

local function at_tag(window)
  for _, tag in ipairs(window.tags or {}) do
    if tag:sub(1, #AT_TAG) == AT_TAG then
      return tag
    end
  end
end

local function tagged_areas(window)
  local tag = at_tag(window)
  local areas = {}
  for area in (tag and tag:sub(#AT_TAG + 1) or ""):gmatch("%d+") do
    table.insert(areas, tonumber(area))
  end
  return #areas > 0 and areas or nil
end

local function untag(window)
  local tag = at_tag(window)
  if tag then
    hl.dispatch(hl.dsp.window.tag({ tag = "-" .. tag, window = window }))
  end
end

-- A window that has gone to another layout is as it was before this one.
function M.unmark(window)
  untag(window)
  if tabs.has_tag(window, OVER_TAG) or tabs.has_tag(window, LOOSE_TAG) then
    put_back(window.address)
  end
end

-- After a reload the windows are still where they were, and say so. Hyprland
-- hands them back one by one.
local function take_back(state, window)
  local areas = tagged_areas(window)
  if not areas then
    return false
  end
  for _, area in ipairs(areas) do
    local box, place = state.boxes[area], place_on(state, area)
    if not box or box.over or place and table.concat(place.areas, "+") ~= table.concat(areas, "+") then
      return false
    end
  end
  add(state, areas, window.address)
  return true
end

-- One that was here as the last session ended goes back to its areas, unless
-- something else has them now that it didn't share them with.
local function take_remembered(state, id, set, window)
  local areas
  local kept = session.take("zones", id, window, function(was)
    if was.set ~= set then
      return false
    end
    areas = {}
    for area in (was.areas or ""):gmatch("%d+") do
      table.insert(areas, tonumber(area))
    end
    for _, area in ipairs(areas) do
      local place = place_on(state, area)
      if not state.boxes[area] or place and not (was.shared and table.concat(place.areas, "+") == was.areas) then
        return false
      end
    end
    return #areas > 0
  end)
  if kept then
    add(state, areas, window.address)
  end
  return kept ~= nil
end

-- For the next session: the areas a window is on.
local function remember(window, id)
  local state = workspaces[id]
  local place = state and state.name and place_of(state, window.address)
  if place then
    return { on = "zones", set = state.name, areas = table.concat(place.areas, "+"), shared = #place.windows > 1 and 1 or nil }
  end
end

-- Has each window say where it is.
local function tag_places(state)
  for _, place in ipairs(state.places) do
    local wanted = AT_TAG .. table.concat(place.areas, "+")
    for _, address in ipairs(place.windows) do
      local window = window_at(address)
      if window and at_tag(window) ~= wanted then
        untag(window)
        hl.dispatch(hl.dsp.window.tag({ tag = "+" .. wanted, window = window }))
      end
    end
  end
end

local function recalculate(ctx)
  if #ctx.targets == 0 then
    return
  end
  local first = ctx.targets[1].window
  local workspace = first and first.workspace
  local id = workspace and tostring(workspace.id) or ""
  if gone[id] then
    for _, target in ipairs(ctx.targets) do
      target:place(ctx.area)
    end
    return
  end
  local name = M.chosen(first and first.monitor)
  local boxes = M.boxes(M.SETS[name], ctx.area)
  local state = workspaces[id]
  local fresh = not state
  if fresh then
    state = { places = {}, over = {}, back = {}, told = {}, new = true }
    workspaces[id] = state
    hl.timer(function() state.new = false end, { type = "oneshot", timeout = NEW_MS })
  end

  local windows, active = {}, nil
  for _, target in ipairs(ctx.targets) do
    local window = target.window
    if window then
      windows[window.address] = window
      state.back[window.address] = nil
      active = window.active and window.address or active
    end
  end

  -- Another set: every window again, in the order of the areas they had.
  local again = {}
  if state.set ~= M.SETS[name] and not fresh then
    table.sort(state.places, function(a, b) return a.areas[1] < b.areas[1] end)
    for _, place in ipairs(state.places) do
      if place.front then
        table.insert(again, place.front)
      end
    end
    for _, place in ipairs(state.places) do
      for _, address in ipairs(place.windows) do
        if address ~= place.front then
          table.insert(again, address)
        end
      end
    end
    state.places = {}
  end
  state.set, state.name, state.boxes = M.SETS[name], name, boxes

  local function present(address)
    if windows[address] then
      return true
    end
    local window = window_at(address)
    if not window then
      return false
    end
    local here = window.workspace and tostring(window.workspace.id) == id
    return lifted(address) or here and (state.over[address] ~= nil or state.back[address] ~= nil)
  end

  for _, place in ipairs(state.places) do
    for index = #place.windows, 1, -1 do
      if not present(place.windows[index]) then
        state.over[place.windows[index]] = nil
        table.remove(place.windows, index)
      end
    end
  end
  prune(state)
  for _, address in ipairs(again) do
    if present(address) then
      settle(state, address)
    end
  end

  -- One that floats isn't among the windows to lay out.
  if fresh then
    for _, window in ipairs(hl.get_workspace_windows(workspace)) do
      if window.floating and tabs.has_tag(window, OVER_TAG) then
        for area, box in ipairs(boxes) do
          if box.over and not place_on(state, area) then
            state.over[window.address] = ""
            add(state, { area }, window.address)
          end
        end
        if not state.over[window.address] then
          hl.timer(function() put_back(window.address) end, { type = "oneshot", timeout = 1 })
        end
      end
    end
  end
  for _, target in ipairs(ctx.targets) do
    local window = target.window
    -- One of the last session that floated takes no area in the moment before it does.
    local was = window and session.claimed(window)
    if window and not (was and was.floating and not was.floated) and not place_of(state, window.address) and not (state.new and take_back(state, window))
      and not take_remembered(state, id, name, window) then
      settle(state, window.address)
    end
  end

  if active then
    state.used = active
  end
  for _, place in ipairs(state.places) do
    local has, last, least = false, nil, math.huge
    for _, address in ipairs(place.windows) do
      if address == active then
        place.front = address
      end
      has = has or address == place.front
      local used = windows[address] and windows[address].focus_history_id or -1
      if not last or used >= 0 and used < least then
        last, least = address, used >= 0 and used or math.huge
      end
    end
    place.front = has and place.front or last
  end

  for _, target in ipairs(ctx.targets) do
    local place = target.window and place_of(state, target.window.address)
    target:place(around(boxes, place and place.areas or { 1 }))
  end
  float_over(id, state)
  show(id, state)
  tag_places(state)
  session.changed()
end

local function in_use()
  local window = hl.get_active_window()
  local workspace = window and (window.fullscreen or 0) == 0 and window.workspace
  local state = workspace and workspace.tiled_layout == "lua:zones" and workspaces[tostring(workspace.id)]
  if state then
    local place, index = place_of(state, window.address)
    if place then
      return state, window, place, index
    end
  end
end

-- Through the tabs that share a place. Past the last is the first, unless
-- another screen is that way.
function M.next_tab(index, count, direction, other_screens)
  local forward = direction == "r" or direction == "d"
  local to = index + (forward and 1 or -1)
  if to >= 1 and to <= count then
    return to
  end
  if count > 1 and not other_screens then
    return forward and 1 or count
  end
end

function M.focus(direction)
  local state, window, place, index = in_use()
  if not state then
    return false
  end
  local boxes, from = {}, nil
  for at, other in ipairs(state.places) do
    boxes[at] = around(state.boxes, other.areas)
    boxes[at].over = state.boxes[other.areas[1]].over
    from = other == place and at or from
  end
  local to = M.beside(boxes, from, direction)
  local address = to and state.places[to].front
  if not address then
    local tab = M.next_tab(index, #place.windows, direction, #hl.get_monitors() > 1)
    address = tab and place.windows[tab]
  end
  if address then
    hl.dispatch(hl.dsp.focus({ window = "address:" .. address }))
    return true
  end
  -- Nothing that way here. Hyprland would go to a tab that lies behind.
  return #hl.get_monitors() == 1
end

function M.move(direction)
  local state, window, place, index = in_use()
  if not state then
    return false
  end
  -- What it can go to: the other places, whole, and the empty areas.
  local boxes, areas, from = {}, {}, nil
  local function list(which)
    local box = around(state.boxes, which)
    box.over = state.boxes[which[1]].over
    table.insert(boxes, box)
    table.insert(areas, which)
    return #boxes
  end
  for _, other in ipairs(state.places) do
    local at = list(other.areas)
    from = other == place and at or from
  end
  for area in ipairs(state.boxes) do
    if not place_on(state, area) then
      list({ area })
    end
  end
  local to = M.beside(boxes, from, direction)
  if to then
    M.put(state, window.address, areas[to])
    prune(state)
  else
    local tab = M.next_tab(index, #place.windows, direction, #hl.get_monitors() > 1)
    if not tab then
      return #hl.get_monitors() == 1
    end
    place.windows[index], place.windows[tab] = place.windows[tab], place.windows[index]
  end
  refresh()
  return true
end

-- A workspace that has gone on to another layout, or come to this one.
function M.left(id)
  local state = workspaces[id]
  workspaces[id] = nil
  gone[id] = true
  for key in pairs(state and state.told or {}) do
    tabs.forget(key)
  end
  for _, window in ipairs(hl.get_windows()) do
    if window.workspace and tostring(window.workspace.id) == id then
      M.unmark(window)
    end
  end
end

function M.entered(id)
  gone[id] = nil
end

-- Two workspaces trade numbers. Tabs are known by them, and are shown again.
function M.trade(a, b)
  for _, id in ipairs({ a, b }) do
    for key in pairs(workspaces[id] and workspaces[id].told or {}) do
      tabs.forget(key)
    end
    if workspaces[id] then
      workspaces[id].told = {}
    end
  end
  workspaces[a], workspaces[b] = workspaces[b], workspaces[a]
  gone[a], gone[b] = gone[b], gone[a]
end

function M.set_up()
  session.describe(remember)
  hl.layout.register("zones", {
    recalculate = recalculate,
    layout_msg = function()
      return true
    end,
  })
  hl.bind("mouse:272", M.press, { non_consuming = true, ignore_mods = true })
  hl.bind("mouse:272", let_go, { non_consuming = true, ignore_mods = true, release = true })
  hl.on("window.active", function(window)
    local workspace = window and window.workspace
    local state = workspace and workspaces[tostring(workspace.id)]
    local place = state and place_of(state, window.address)
    if place then
      state.used = window.address
      if place.front ~= window.address then
        place.front = window.address
        show(tostring(workspace.id), state)
      end
    end
  end)
  -- A window that shares an area as it opens floats over them instead, when that
  -- is what was chosen.
  hl.on("window.open", function(window)
    local id = window.workspace and tostring(window.workspace.id)
    local state = id and workspaces[id]
    local place = when_full == "float" and state and not window.floating and place_of(state, window.address)
    if not place or #place.windows < 2 then
      return
    end
    remove(state, window.address)
    untag(window)
    local loose = 0
    for _, other in ipairs(hl.get_workspace_windows(window.workspace)) do
      loose = loose + (tabs.has_tag(other, LOOSE_TAG) and 1 or 0)
    end
    local every = {}
    for index in ipairs(state.boxes) do
      every[index] = index
    end
    local area = around(state.boxes, every)
    local step = (loose % 6) * LOOSE_STEP
    local at = "address:" .. window.address
    hl.dispatch(hl.dsp.window.tag({ tag = "+" .. LOOSE_TAG, window = at }))
    hl.dispatch(hl.dsp.window.float({ action = "on", window = at }))
    hl.dispatch(hl.dsp.window.resize({ x = math.floor(area.w * LOOSE_W), y = math.floor(area.h * LOOSE_H), window = at }))
    hl.dispatch(hl.dsp.window.move({ x = math.floor(area.x + area.w * (1 - LOOSE_W) / 2 + step), y = math.floor(area.y + area.h * (1 - LOOSE_H) / 2 + step), window = at }))
  end)
  -- One that opens is laid out before it can be made to float.
  hl.on("window.open", function(window)
    local id = window.workspace and tostring(window.workspace.id)
    local state = id and workspaces[id]
    if state and state.over[window.address] and not window.floating then
      state.over[window.address] = nil
      float_over(id, state)
    end
  end)
  -- A set chosen while another workspace was shown.
  hl.on("workspace.active", function(workspace)
    local state = workspace and workspaces[tostring(workspace.id)]
    if state and workspace.tiled_layout == "lua:zones" and state.set ~= M.SETS[M.chosen(workspace.monitor)] then
      refresh()
    end
  end)
end

return M
