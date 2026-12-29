-- Which way the Scrolling layout goes: sideways, as Hyprland's does by itself, or
-- down. Every workspace can have its own, and the others follow the default.
-- anarchy-hyprland-workspace-scrolling and Super + J change it.
local paths = require("default.hypr.paths")

local M = {}

local FILE = paths.state_home .. "/anarchy/scrolling"
local HYPRLAND = { sideways = "right", down = "down" }
-- How long after a turn the windows are where they will be.
local TURNED_MS = 30
-- And how long after that the pointer has been told what is under it.
local SETTLED_MS = 60

local ways = {}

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

function M.way(workspace)
  return ways[tostring(workspace)] or ways.default or "sideways"
end

local function scrolls(workspace)
  return workspace and workspace.tiled_layout == "scrolling"
end

-- The view keeps its distance in pixels, so after a turn the last window can be
-- in the middle of the screen with nothing below it.
local function close_the_gap()
  local window = hl.get_active_window()
  local workspace = window and window.workspace
  if window and window.floating or not scrolls(workspace) or workspace.has_fullscreen then
    return
  end
  local monitor, down = workspace.monitor, M.way(workspace.id) == "down"
  local axis = down and "y" or "x"
  local turned = (monitor.transform or 0) % 2 == 1
  local length = ((down ~= turned) and monitor.height or monitor.width) / monitor.scale
  local start, finish = math.huge, -math.huge
  for _, other in ipairs(hl.get_workspace_windows(tostring(workspace.id))) do
    if not other.floating then
      start = math.min(start, other.at[axis] - monitor[axis])
      finish = math.max(finish, other.at[axis] - monitor[axis] + other.size[axis])
    end
  end
  local reserved = type(monitor.reserved) == "table" and monitor.reserved or {}
  local first = down and (reserved.top or reserved[2] or 0) or (reserved.left or reserved[1] or 0)
  local last = length - (down and (reserved.bottom or reserved[4] or 0) or (reserved.right or reserved[3] or 0))
  local gap = hl.get_config("general.gaps_out")
  gap = type(gap) == "table" and (gap.top or gap[1]) or tonumber(gap) or 0
  local by = math.min(last - gap - finish, first + gap - start)
  if by >= 1 then
    hl.dispatch(hl.dsp.layout(string.format("move +%d", math.floor(by))))
  end
end

-- Tells Hyprland. A workspace without a way of its own is told the default, as
-- it can't be told to forget what it was told before.
local function apply(workspace)
  hl.workspace_rule({ workspace = workspace, layout_opts = { direction = HYPRLAND[M.way(workspace)] } })
end

function M.own(workspace)
  return ways[tostring(workspace)]
end

-- No way is for following the default again.
function M.set(workspace, way)
  assert(HYPRLAND[way] or way == nil and workspace ~= "default", "ways to scroll are sideways and down")
  ways[tostring(workspace)] = way
  if workspace == "default" then
    hl.config({ scrolling = { direction = HYPRLAND[way] } })
    for _, other in ipairs(hl.get_workspaces()) do
      if other.id > 0 and not ways[tostring(other.id)] then
        apply(tostring(other.id))
      end
    end
  else
    apply(tostring(workspace))
  end
  hl.timer(close_the_gap, { type = "oneshot", timeout = TURNED_MS })
end

function M.choose(workspace, way)
  local window = hl.get_active_window()
  M.set(workspace, way)
  save()
  -- With focus following the mouse, a window that came under it has it now.
  if window then
    hl.timer(function()
      hl.dispatch(hl.dsp.focus({ window = "address:" .. window.address }))
    end, { type = "oneshot", timeout = TURNED_MS + SETTLED_MS })
  end
end

-- Two workspaces trade numbers.
function M.trade(a, b)
  if ways[a] or ways[b] then
    ways[a], ways[b] = ways[b], ways[a]
    save()
    apply(a)
    apply(b)
  end
end

-- Super + J. Answers whether this workspace scrolls.
function M.turn()
  local workspace = hl.get_active_workspace()
  if not scrolls(workspace) then
    return false
  end
  M.choose(tostring(workspace.id), M.way(workspace.id) == "down" and "sideways" or "down")
  return true
end

-- Hyprland resizes a window along the way it scrolls only when that is sideways.
function M.resize(_, y)
  local window = hl.get_active_window()
  local workspace = window and window.workspace
  if y == 0 or not scrolls(workspace) or window.floating or M.way(workspace.id) ~= "down" then
    return false
  end
  local monitor = workspace.monitor
  local height = ((monitor.transform or 0) % 2 == 1 and monitor.width or monitor.height) / monitor.scale
  hl.dispatch(hl.dsp.layout(string.format("colresize %+.3f", y / height)))
  return true
end

function M.set_up()
  o.scrolling = M
  local file = io.open(FILE, "r")
  if file then
    for line in file:lines() do
      local id, way = line:match("^(%w+)\t(%a+)$")
      if id and HYPRLAND[way] then
        ways[id] = way
      end
    end
    file:close()
  end
  if ways.default then
    hl.config({ scrolling = { direction = HYPRLAND[ways.default] } })
  end
  for id in pairs(ways) do
    if id ~= "default" then
      apply(id)
    end
  end
end

return M
