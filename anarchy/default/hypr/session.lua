-- What is open and where, kept as it changes, so that the next session can have it
-- again. Only what was open is remembered: a window closed by hand is not waited
-- for.
--
-- A layout that keeps more of a window than its place says so with M.describe, and
-- asks for it with M.take as the app opens again. Each line of the file is a kind
-- and then key=value, with tabs between.

local paths = require("default.hypr.paths")

local M = {}

local FILE = paths.state_home .. "/anarchy/session"
-- How many earlier sessions are kept beside it, so a bad one never costs a good one.
local EARLIER = 3
local WRITE_MS = 1000
-- How many logins a window is waited for.
local LOGINS = 3
-- An app asking about unsaved work as everything closes is not a session going on.
local LEAVING_MS = 10000

local session = os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""
local describers = {}
-- What layouts are waiting for, from earlier sessions.
local waiting = {}
-- What was open before the config was loaded again.
local here = {}
-- By workspace: how far the desk of a Canvas has moved.
local desks = {}
local loaded, pending = false, false
-- While logging out closes every window, what was saved stays as it is.
local leaving, staying = false, false
local written

local function line_of(kind, fields)
  local keys, parts = {}, { kind }
  for key in pairs(fields) do
    table.insert(keys, key)
  end
  table.sort(keys)
  for _, key in ipairs(keys) do
    local value = fields[key]
    value = type(value) == "number" and string.format("%.0f", value) or tostring(value):gsub("[\t\n]", " ")
    table.insert(parts, key .. "=" .. value)
  end
  return table.concat(parts, "\t")
end

local function fields_of(line)
  local kind, rest = line:match("^(%a+)\t(.*)$")
  local fields = {}
  for key, value in (rest or ""):gmatch("([%w_]+)=([^\t]*)") do
    fields[key] = value
  end
  return kind, fields
end

local function put(path, text)
  -- Renamed into place, so a full disk leaves the old one, not half a file.
  local file = io.open(path .. ".new", "w")
  if not file then
    return false
  end
  local done = file:write(text)
  return file:close() and done and os.rename(path .. ".new", path) or false
end

local function save(windows)
  local lines = { "session\tid=" .. session }
  local ids = {}
  for id in pairs(desks) do
    table.insert(ids, id)
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    table.insert(lines, line_of("desk", { workspace = id, x = desks[id].x, y = desks[id].y }))
  end
  for _, fields in ipairs(windows) do
    table.insert(lines, line_of("window", fields))
  end
  for _, fields in ipairs(waiting) do
    table.insert(lines, line_of("waiting", fields))
  end
  local text = table.concat(lines, "\n") .. "\n"
  if text ~= written and put(FILE, text) then
    written = text
  end
end

local function load()
  if loaded then
    return
  end
  loaded = true
  local file = session ~= "" and io.open(FILE, "r")
  if not file then
    return
  end
  local text = file:read("a")
  file:close()

  local same = false
  local older = {}
  for line in text:gmatch("[^\n]+") do
    local kind, fields = fields_of(line)
    if kind == "session" then
      same = fields.id == session
    elseif kind == "desk" and same then
      desks[fields.workspace] = { x = tonumber(fields.x) or 0, y = tonumber(fields.y) or 0 }
    elseif kind == "window" and same then
      table.insert(here, fields)
    elseif kind == "waiting" or kind == "window" and not same then
      fields.age = (tonumber(fields.age) or 0) + (same and 0 or 1)
      if fields.on and fields.workspace and fields.class and fields.age <= LOGINS then
        table.insert(kind == "window" and waiting or older, fields)
      end
    end
  end
  table.move(older, 1, #older, #waiting + 1, waiting)

  if not same then
    if text:find("\nwindow\t", 1, true) then
      for number = EARLIER - 1, 1, -1 do
        os.rename(FILE .. "." .. number, FILE .. "." .. number + 1)
      end
      put(FILE .. ".1", text)
    end
    -- At once: the config can load again before anything has changed.
    save({})
  end
end

function M.class_of(window)
  local class = window.initial_class or window.class or ""
  return class ~= "" and not class:find("[\t\n]") and class or nil
end

-- The number of a workspace, or the name of one that has none, as a scratchpad.
local function id_of(workspace)
  return workspace.id > 0 and tostring(workspace.id) or workspace.name
end

local function fields_for(window, order)
  local monitor, group = window.monitor, window.group
  local fields = {
    workspace = id_of(window.workspace),
    address = window.address,
    class = M.class_of(window),
    order = order,
    x = window.at.x - (monitor and monitor.x or 0),
    y = window.at.y - (monitor and monitor.y or 0),
    w = window.size.x,
    h = window.size.y,
  }
  if monitor then
    fields.monitor = monitor.name
  end
  if window.floating then
    fields.floating = 1
  end
  if window.pinned then
    fields.pinned = 1
  end
  if (window.fullscreen or 0) ~= 0 then
    fields.fullscreen = window.fullscreen
  end
  for index, member in ipairs(group and type(group.members) == "table" and group.members or {}) do
    if index == 1 then
      fields.group = member.address
    end
    if member.address == window.address then
      fields.tab = index
    end
  end
  for _, describe in ipairs(describers) do
    for key, value in pairs(describe(window, fields.workspace) or {}) do
      fields[key] = value
    end
  end
  return fields
end

local function write()
  if leaving or session == "" then
    return
  end
  load()
  local windows = {}
  for _, window in ipairs(hl.get_windows()) do
    if window.mapped and window.workspace and M.class_of(window) then
      table.insert(windows, window)
    end
  end
  -- The one used last is the first to go back, of several of one app.
  local function used(window)
    local id = window.focus_history_id or -1
    return id < 0 and math.huge or id
  end
  table.sort(windows, function(a, b)
    if used(a) ~= used(b) then
      return used(a) < used(b)
    end
    return a.address < b.address
  end)
  local all = {}
  for order, window in ipairs(windows) do
    table.insert(all, fields_for(window, order))
  end
  save(all)
end

M.write = write

-- Something may have moved.
function M.changed()
  if not pending then
    pending = true
    hl.timer(function()
      pending = false
      write()
    end, { type = "oneshot", timeout = WRITE_MS })
  end
end

-- `describe` answers what a layout keeps of a window on a workspace, with the
-- layout's name as `on`, or nil for one it doesn't have.
function M.describe(describe)
  table.insert(describers, describe)
  M.changed()
end

-- What a layout kept of a window that opens, if it was there as an earlier session
-- ended. `fits` can turn a place down.
function M.take(on, workspace, window, fits)
  load()
  local class = M.class_of(window)
  for index, fields in ipairs(waiting) do
    if class and fields.on == on and fields.workspace == tostring(workspace) and fields.class == class
      and (not fits or fits(fields)) then
      table.remove(waiting, index)
      M.changed()
      return fields
    end
  end
end

-- The windows of this session as they were before the config was loaded again.
function M.here()
  load()
  return here
end

-- How far the desk of a workspace has moved since the session began.
function M.desk(workspace)
  load()
  workspace = tostring(workspace)
  desks[workspace] = desks[workspace] or { x = 0, y = 0 }
  return desks[workspace]
end

function M.desk_moved(workspace, x, y)
  local desk = M.desk(workspace)
  desk.x, desk.y = desk.x + x, desk.y + y
  -- At once: a config reload before it would lose track of the desk.
  write()
end

-- Two workspaces trade numbers.
function M.trade(a, b)
  load()
  desks[a], desks[b] = desks[b], desks[a]
  for _, fields in ipairs(waiting) do
    fields.workspace = fields.workspace == a and b or fields.workspace == b and a or fields.workspace
  end
  M.changed()
end

-- As logging out closes every window: what is open now is what was left.
function M.leave()
  write()
  leaving = true
end

function M.set_up()
  hl.on("window.open", function()
    -- Logging out came to nothing after all, if this is still here in a while.
    if leaving and not staying then
      staying = true
      hl.timer(function()
        leaving, staying = false, false
        write()
      end, { type = "oneshot", timeout = LEAVING_MS })
    end
    M.changed()
  end)
  for _, event in ipairs({ "window.close", "window.active", "window.fullscreen", "window.pin", "window.move_to_workspace" }) do
    hl.on(event, M.changed)
  end
  M.changed()
end

return M
