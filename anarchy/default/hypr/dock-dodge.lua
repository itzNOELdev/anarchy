-- Smart hide for the dock: tells the shell when the active window is where the
-- dock stands. Hyprland has no event for a window being dragged or resized, so
-- someone has to look, and looking from in here is a few table reads, where
-- the shell would fetch and parse every window. The shell hears only changes.
--
-- The shell calls o.dodge_dock with where the dock stands on each monitor, in
-- layout coordinates, and again after a config reload, which forgets it.
-- Nothing runs until then, nor once it passes an empty table.

-- Waking up costs far more than the look itself, so a window at rest is looked
-- at seldom, and one found moving often, until it has been still a while.
local RESTING_MS = 400
local MOVING_MS = 50
local STILL_LOOKS = 10

local areas = {}
local reported = {}
local timer
local timeout = RESTING_MS
local last_box
local still = STILL_LOOKS

-- The window the dock on a monitor makes way for: the active one when it is on
-- the workspace shown there or the special one open over it, and otherwise the
-- one that workspace is about to focus. A window sent to a closed special
-- workspace can still be the active one.
local function window_to_dodge(monitor)
  local workspace = monitor.active_workspace
  local special = monitor.active_special_workspace
  local window = hl.get_active_window()
  local on = window and window.workspace
  if on and ((special and on.name == special.name) or (workspace and on.id == workspace.id)) then
    return window
  end
  return workspace and workspace.last_window
end

local function overlaps(window, area)
  local at, size = window.at, window.size
  return at.x < area.x + area.width
    and area.x < at.x + size.x
    and at.y < area.y + area.height
    and area.y < at.y + size.y
end

-- How long until the next look at the window.
local function next_look(window)
  local at, size = window.at, window.size
  local box = table.concat({ window.address, at.x, at.y, size.x, size.y }, " ")
  still = box == last_box and still + 1 or 0
  last_box = box
  return still < STILL_LOOKS and MOVING_MS or RESTING_MS
end

local function watch(ms)
  if not ms then
    if timer then
      timer:set_enabled(false)
    end
    return
  end
  if timer and timeout ~= ms then
    timer:set_timeout(ms)
  end
  timeout = ms
  timer:set_enabled(true)
end

local function check()
  local wait
  for name, area in pairs(areas) do
    local monitor = hl.get_monitor(name)
    local workspace = monitor and monitor.active_workspace
    if workspace then
      local window = monitor.focused and window_to_dodge(monitor)
      if window then
        wait = next_look(window)
      end
      local state = workspace.id .. "," .. (window and overlaps(window, area) and 1 or 0)
      if reported[name] ~= state then
        reported[name] = state
        hl.dispatch(hl.dsp.event("anarchy-dock-dodge," .. name .. "," .. state))
      end
    end
  end
  return wait
end

local function recheck()
  if next(areas) then
    watch(check())
  end
end

function o.dodge_dock(next_areas)
  areas = next_areas
  reported = {}
  if not next(areas) then
    watch(nil)
    return
  end
  timer = timer or hl.timer(recheck, { timeout = timeout, type = "repeat" })
  recheck()
end

for _, event in ipairs({
  "window.active",
  "window.open",
  "window.destroy",
  "window.move_to_workspace",
  "window.update_state",
  "window.fullscreen",
  "workspace.active",
  "workspace.special_active",
  "monitor.focused",
}) do
  hl.on(event, recheck)
end
