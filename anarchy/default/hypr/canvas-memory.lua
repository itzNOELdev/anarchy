-- Where the windows of a Canvas are, so that an app opened after logging out goes
-- back to where it was left. Only what was open is remembered: a window closed by
-- hand has no place to go back to.
--
-- The desk is moved under the camera, so places are kept from a point on the desk
-- that moves along with it.

local paths = require("default.hypr.paths")

local M = {}

local FILE = paths.state_home .. "/anarchy/canvas"
local FLOATED_TAG = "anarchy-mode-floated"
local WRITE_MS = 1000
-- How many logins a window is waited for.
local LOGINS = 3

-- By workspace.
local origins = {}
local waiting = {}
-- By window, for while it is fullscreen.
local known = {}
local session = os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""
local is_canvas
local written
local pending, held = false, false

local function origin(workspace)
  origins[workspace] = origins[workspace] or { x = 0, y = 0 }
  return origins[workspace]
end

local function load()
  local file = io.open(FILE, "r")
  if not file then
    return
  end
  local same = false
  local older = {}
  for line in file:lines() do
    local kind, rest = line:match("^(%a+)\t(.*)$")
    if kind == "session" then
      same = rest == session
    elseif kind == "origin" and same then
      local workspace, x, y = rest:match("^(%d+)\t(-?%d+)\t(-?%d+)$")
      if workspace then
        origins[workspace] = { x = tonumber(x), y = tonumber(y) }
      end
    elseif kind == "window" and not same or kind == "waiting" then
      local workspace, x, y, w, h, age, class = rest:match("^(%d+)\t(-?%d+)\t(-?%d+)\t(%d+)\t(%d+)\t(%d+)\t(.+)$")
      age = workspace and tonumber(age) + (same and 0 or 1)
      if workspace and age <= LOGINS then
        table.insert(kind == "window" and waiting or older, {
          workspace = workspace, x = tonumber(x), y = tonumber(y), w = tonumber(w), h = tonumber(h), age = age, class = class,
        })
      end
    end
  end
  file:close()
  for _, place in ipairs(older) do
    table.insert(waiting, place)
  end
end

local function floated(window)
  for _, tag in ipairs(window.tags or {}) do
    if tag == FLOATED_TAG then
      return true
    end
  end
end

local function class_of(window)
  local class = window.initial_class or window.class or ""
  return class ~= "" and not class:find("[\t\n]") and class
end

local function write()
  pending = false
  if held then
    return
  end
  local windows = {}
  for _, window in ipairs(hl.get_windows()) do
    local workspace = window.workspace and tostring(window.workspace.id)
    if workspace and is_canvas(window.workspace.id) and window.floating and floated(window) and class_of(window) then
      if (window.fullscreen or 0) == 0 then
        local from = origin(workspace)
        known[window.address] = { x = window.at.x - from.x, y = window.at.y - from.y, w = window.size.x, h = window.size.y }
      end
      local place = known[window.address]
      if place then
        table.insert(windows, { window = window, workspace = workspace, place = place })
      end
    end
  end
  -- The one used last is the first to go back, of several of one app.
  local function used(entry)
    local id = entry.window.focus_history_id or -1
    return id < 0 and math.huge or id
  end
  table.sort(windows, function(a, b)
    if used(a) ~= used(b) then
      return used(a) < used(b)
    end
    return a.window.address < b.window.address
  end)

  local lines = { "session\t" .. session }
  local listed = {}
  for workspace, at in pairs(origins) do
    table.insert(listed, string.format("origin\t%s\t%.0f\t%.0f", workspace, at.x, at.y))
  end
  table.sort(listed)
  table.move(listed, 1, #listed, #lines + 1, lines)
  local function add(kind, workspace, place, age, class)
    table.insert(lines, string.format("%s\t%s\t%.0f\t%.0f\t%.0f\t%.0f\t%d\t%s", kind, workspace, place.x, place.y, place.w, place.h, age, class))
  end
  for _, entry in ipairs(windows) do
    add("window", entry.workspace, entry.place, 0, class_of(entry.window))
  end
  for _, place in ipairs(waiting) do
    add("waiting", place.workspace, place, place.age, place.class)
  end

  local text = table.concat(lines, "\n") .. "\n"
  if text == written then
    return
  end
  local file = io.open(FILE .. ".new", "w")
  if not file then
    return
  end
  local done = file:write(text)
  if file:close() and done then
    os.rename(FILE .. ".new", FILE)
    written = text
  end
end

-- Something may have moved.
function M.changed()
  if is_canvas and not pending then
    pending = true
    hl.timer(write, { type = "oneshot", timeout = WRITE_MS })
  end
end

-- The whole desk has moved.
function M.shifted(workspace, x, y)
  local at = origin(tostring(workspace))
  at.x, at.y = at.x + x, at.y + y
  -- At once: a config reload before it would lose track of the desk.
  write()
end

M.write = write

-- Two workspaces trade numbers.
function M.trade(a, b)
  if not is_canvas then
    return
  end
  origins[a], origins[b] = origins[b], origins[a]
  for _, place in ipairs(waiting) do
    place.workspace = place.workspace == a and b or place.workspace == b and a or place.workspace
  end
  M.changed()
end

-- Where a window that opens was, if it was there as the last session ended.
function M.take(window)
  local workspace, class = tostring(window.workspace.id), class_of(window)
  for index, place in ipairs(waiting) do
    if place.workspace == workspace and place.class == class then
      table.remove(waiting, index)
      local from = origin(workspace)
      return { x = place.x + from.x, y = place.y + from.y, w = place.w, h = place.h }
    end
  end
end

-- As logging out closes every window: what is open now is what was left.
function M.hold()
  if is_canvas then
    write()
    held = true
  end
end

function M.set_up(check)
  is_canvas = check
  load()
  hl.on("window.open", function()
    held = false
    M.changed()
  end)
  hl.on("window.close", function(window)
    known[window.address] = nil
    M.changed()
  end)
  hl.on("window.active", M.changed)
  hl.on("window.move_to_workspace", M.changed)
end

return M
