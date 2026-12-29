-- Which areas the windows of a Zones workspace are on, so that an app opened after
-- logging out goes back to its own. Only what was open is remembered: a window
-- closed by hand has no area to go back to.

local paths = require("default.hypr.paths")

local M = {}

local FILE = paths.state_home .. "/anarchy/zones-windows"
-- How many logins a window is waited for.
local LOGINS = 3

local session = os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""
-- By workspace: what is there now, and what was in an earlier session.
local open, waiting = {}, {}
local written
-- While logging out closes every window, what was saved stays as it is.
local leaving = false
-- Unused in this session, it has not even been read.
local ready = false

function M.load()
  ready = true
  local file = io.open(FILE, "r")
  if not file then
    return
  end
  local same = file:read("l") == session
  for line in file:lines() do
    local kind, id, set, areas, shared, age, class = line:match("^(%a+)\t(%d+)\t([^\t]+)\t([%d+]+)\t(%a+)\t(%d+)\t(.+)$")
    age = kind and tonumber(age) + (same and 0 or 1)
    if kind and (kind == "waiting" or not same) and age <= LOGINS then
      waiting[id] = waiting[id] or {}
      table.insert(waiting[id], { set = set, areas = areas, shared = shared, age = age, class = class })
    end
  end
  file:close()
end

local function save()
  if leaving or not ready then
    return
  end
  local lines = {}
  for _, kind in ipairs({ "window", "waiting" }) do
    local all = kind == "window" and open or waiting
    local ids = {}
    for id in pairs(all) do
      if id:match("^%d+$") then
        table.insert(ids, id)
      end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
      for _, place in ipairs(all[id]) do
        table.insert(lines, table.concat({ kind, id, place.set, place.areas, place.shared, place.age, place.class }, "\t") .. "\n")
      end
    end
  end
  local text = session .. "\n" .. table.concat(lines)
  if text == written then
    return
  end
  local file = io.open(FILE .. ".new", "w")
  if not file then
    return
  end
  local done = file:write(text)
  if file:close() and done and os.rename(FILE .. ".new", FILE) then
    written = text
  end
end

function M.class_of(window)
  local class = window.initial_class or window.class or ""
  return class ~= "" and not class:find("[\t\n]") and class or nil
end

-- What a workspace has: each place's areas, and the class of every window there.
function M.keep(id, set, places)
  local list = {}
  for _, place in ipairs(places) do
    for _, class in ipairs(place.classes) do
      table.insert(list, { set = set, areas = place.areas, shared = #place.classes > 1 and "shared" or "alone", age = 0, class = class })
    end
  end
  open[id] = #list > 0 and list or nil
  save()
end

-- The areas a window that opens had, as 1+2. `fits` says whether they can be had,
-- given whether it shared them.
function M.take(id, set, class, fits)
  for index, place in ipairs(class and waiting[id] or {}) do
    if place.class == class and place.set == set and fits(place.areas, place.shared == "shared") then
      table.remove(waiting[id], index)
      return place.areas
    end
  end
end

function M.trade(a, b)
  open[a], open[b] = open[b], open[a]
  waiting[a], waiting[b] = waiting[b], waiting[a]
  save()
end

-- As logging out closes every window: what is open now is what was left.
function M.leave()
  save()
  leaving = true
end

function M.back()
  leaving = false
end

return M
