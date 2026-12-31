-- How the Tiling layout arranges windows: as Hyprland's dwindle, where each splits
-- the space of the last, or its master, where one is large and the rest share the
-- side. Every workspace can have its own, and the others follow the default.
-- reynard-hyprland-workspace-tiling changes it.
local paths = require("default.hypr.paths")

local M = {}

local FILE = paths.state_home .. "/reynard/tiling"
local KNOWN = { dwindle = true, master = true }
local MASTER_FILE = paths.state_home .. "/reynard/master"
-- What can be chosen for master, and Hyprland's names for that.
local MASTER = {
  side = { key = "orientation", left = "left", right = "right" },
  new = { key = "new_status", large = "master", stack = "slave" },
}

local ways = {}
-- Who had the main place before Super + J, and the window that took it.
local traded = {}
local master = {}
local changed

local function save()
  local lines = {}
  for id, way in pairs(ways) do
    table.insert(lines, id .. "\t" .. way .. "\n")
  end
  table.sort(lines)
  local file = io.open(FILE .. ".new", "w")
  if not file then
    return
  end
  local written = file:write(table.concat(lines))
  if file:close() and written then
    os.rename(FILE .. ".new", FILE)
  end
end

-- With none chosen, it is the one a config of the user's own asks for.
function M.way(workspace)
  return ways[tostring(workspace)] or ways.default
    or (hl.get_config("general.layout") == "master" and "master" or "dwindle")
end

function M.own(workspace)
  return ways[tostring(workspace)]
end

-- No way is for following the default again.
function M.set(workspace, way)
  assert(KNOWN[way] or way == nil and workspace ~= "default", "ways to tile are dwindle and master")
  ways[tostring(workspace)] = way
  changed(tostring(workspace))
end

function M.choose(workspace, way)
  M.set(workspace, way)
  save()
end

-- Two workspaces trade numbers.
function M.trade(a, b)
  if ways[a] or ways[b] then
    ways[a], ways[b] = ways[b], ways[a]
    save()
  end
end

-- The workspaces with a way of their own.
function M.owners()
  local ids = {}
  for id in pairs(ways) do
    if id ~= "default" then
      table.insert(ids, id)
    end
  end
  return ids
end

-- Super + J: the window in use trades places with the main one, and back.
function M.swap_with_main()
  local window = hl.get_active_window()
  local workspace = window and window.workspace
  if not workspace or workspace.tiled_layout ~= "master" then
    return false
  end
  if window.floating or workspace.has_fullscreen then
    return true
  end
  local last = traded[workspace.id]
  if last and last.main == window.address and last.x == window.at.x and last.y == window.at.y then
    for _, other in ipairs(hl.get_workspace_windows(tostring(workspace.id))) do
      if other.address == last.other and not other.floating then
        traded[workspace.id] = nil
        hl.dispatch(hl.dsp.window.swap({ window = "address:" .. window.address, target = "address:" .. other.address }))
        return true
      end
    end
  end
  local x, y, address = window.at.x, window.at.y, window.address
  hl.dispatch(hl.dsp.layout("swapwithmaster"))
  -- Hyprland doesn't say which window is the main one, but it is where this was.
  hl.timer(function()
    local main = hl.get_window("address:" .. address)
    for _, other in ipairs(main and hl.get_workspace_windows(tostring(workspace.id)) or {}) do
      if other.address ~= address and not other.floating and other.at.x == x and other.at.y == y then
        traded[workspace.id] = { main = address, other = other.address, x = main.at.x, y = main.at.y }
      end
    end
  end, { type = "oneshot", timeout = 1 })
  return true
end

-- Which side master has the large window on, and where a new one goes.
function M.master(key, value)
  local choice = MASTER[key]
  if not choice or value == "key" or not choice[value] then
    return false
  end
  master[key] = value
  M.apply()
  local file = io.open(MASTER_FILE .. ".new", "w")
  if not file then
    return false
  end
  local written = true
  for name, chosen in pairs(master) do
    written = file:write(name .. "\t" .. chosen .. "\n") and written
  end
  return file:close() and written and os.rename(MASTER_FILE .. ".new", MASTER_FILE) or false
end

-- Run once the config has loaded, which has its own.
function M.apply()
  for key, value in pairs(master) do
    hl.config({ master = { [MASTER[key].key] = MASTER[key][value] } })
  end
end

-- Told of every change, with the workspace or "default" (workspace-modes.lua).
function M.on_change(callback)
  changed = callback
end

function M.set_up()
  o.tiling = M
  local file = io.open(FILE, "r")
  if file then
    for line in file:lines() do
      local id, way = line:match("^(%w+)\t(%a+)$")
      if id and KNOWN[way] then
        ways[id] = way
      end
    end
    file:close()
  end
  file = io.open(MASTER_FILE, "r")
  for line in file and file:lines() or function() end do
    local key, value = line:match("^(%a+)\t(%a+)$")
    if MASTER[key] and value ~= "key" and MASTER[key][value] then
      master[key] = value
    end
  end
  if file then
    file:close()
  end
end

return M
