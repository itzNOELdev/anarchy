-- Each monitor's mode, position, scale and rotation as chosen in the display
-- panel, kept by the physical monitor rather than the port it's plugged into.
--
-- They live in a state file, one line per monitor ever set: its mode, position,
-- scale and transform, any of them empty when never chosen, then its identity (make,
-- model and serial, as monitor-workspaces names it). A dock renames its
-- connectors between plugs, so a rule naming DP-1 would hand one monitor's
-- mode to whatever turns up on that port next. reynard-hyprland-monitor-persist
-- writes the file; nothing here writes it.
--
-- The rest of what can be chosen for a monitor, such as its color and whether it
-- is off, comes from monitor-options and goes into the same rule, as Hyprland
-- follows only the latest one that matches.
--
-- Applied while the config loads, after hypr/monitors.lua, so a choice made in
-- the panel wins over a rule there for every monitor, and a reload settles on it
-- in one go. What a rule there sets for this monitor by name wins over the panel,
-- and monitors/from-files tells the panel and Settings so. Applied again when a monitor arrives, skipping one that already runs as
-- saved, so plugging it back in doesn't reconfigure it for nothing.
--
-- Setting reynard_monitor_panel_settings = false in hypr/monitors.lua leaves
-- that file alone in charge, GDK_SCALE and the starting scale included.

local paths = require("default.hypr.paths")
local start = require("default.hypr.monitor-start")
local options = require("default.hypr.monitor-options")

local STATE_FILE = paths.state_home .. "/reynard/monitors/settings"
local FROM_FILES = paths.state_home .. "/reynard/monitors/from-files"

local M = {}

local function load()
  local settings = {}
  if _G.reynard_monitor_panel_settings == false then
    return settings
  end

  local file = io.open(STATE_FILE, "r")
  if not file then
    return settings
  end

  -- Mode, position, scale and transform, then the identity; lines saved before
  -- rotation was saved lack the transform.
  for line in file:lines() do
    local mode, position, scale, transform, identity = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]+)$")
    if not identity then
      mode, position, scale, identity = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]+)$")
    end
    if identity then
      settings[identity] = {
        mode = mode ~= "" and mode or nil,
        position = position ~= "" and position or nil,
        scale = tonumber(scale),
        transform = tonumber(transform),
      }
    end
  end

  file:close()
  return settings
end

-- Whether a monitor already runs at its saved mode, position and scale.
local function matches(monitor, saved)
  if saved.scale and math.abs((monitor.scale or 0) - saved.scale) > 0.001 then
    return false
  end

  if saved.position then
    local x, y = saved.position:match("^(-?%d+)x(-?%d+)$")
    if tonumber(x) ~= monitor.x or tonumber(y) ~= monitor.y then
      return false
    end
  end

  if saved.mode then
    local width, height, rate = saved.mode:match("^(%d+)x(%d+)@?([%d.]*)$")
    if tonumber(width) ~= monitor.width or tonumber(height) ~= monitor.height then
      return false
    end
    if rate ~= "" and math.abs((monitor.refresh_rate or 0) - tonumber(rate)) > 0.5 then
      return false
    end
  end

  if saved.transform and saved.transform ~= (monitor.transform or 0) then
    return false
  end

  return true
end

-- The options each connector was last given, to take back one no longer chosen,
-- or one chosen for the monitor that was there before.
local given = {}

-- Monitors that are off but shown anyway, as no other is on.
local lit = {}

-- Only what was chosen: hl.monitor updates the connector's existing rule, so
-- anything never set in the panel keeps what hypr/monitors.lua gives it. Nil
-- when it already runs that way.
local function rule(monitor, saved, chosen, identities, loading)
  local theirs = start.theirs(monitor)
  local placed = {}
  for field, value in pairs(saved or {}) do
    if theirs[field] == nil then
      placed[field] = value
    end
  end

  local now, before = {}, given[monitor.name] or {}
  for field, value in pairs(chosen or {}) do
    if field ~= "off" and theirs[field] == nil then
      now[field] = value
    end
  end
  if (now.cm or ""):match("^hdr") then
    for field, value in pairs(options.in_hdr) do
      if theirs[field] == nil and now[field] == nil then
        now[field] = value
      end
    end
  end
  -- Shown by its connector, which only a connected one has.
  if now.mirror then
    local target = nil
    for name, identity in pairs(identities) do
      target = identity == now.mirror and name ~= monitor.name and name or target
    end
    now.mirror = target
    if target then
      placed.position = "auto"
    end
  end
  given[monitor.name] = now

  local changed = not now.mirror and not matches(monitor, placed)
  for field, value in pairs(now) do
    changed = changed or before[field] ~= value
    placed[field] = value
  end
  for field in pairs(before) do
    if now[field] == nil then
      changed = true
      placed[field] = theirs[field] ~= nil and theirs[field] or options.defaults[field]
    end
  end

  placed.output = monitor.name
  return (changed or (loading and next(placed, next(placed)) ~= nil)) and placed or nil
end

local function showing(except)
  for _, monitor in ipairs(hl.get_monitors()) do
    if not monitor.is_mirror and monitor.name ~= "FALLBACK" and not (except and except[monitor.name]) then
      return true
    end
  end
  return false
end

-- Turned off by make, model and serial, so one is off before it ever shows
-- something. Left on when nothing else is, such as with the other monitor
-- unplugged, until something else is again.
local function keep_off(chosen)
  local off, connectors, any = {}, {}, false
  for identity, fields in pairs(chosen) do
    if fields.off and start.theirs({ name = fields.off, description = identity }).disabled == nil then
      off[identity] = options.selector(identity, fields.off)
      any = true
    end
  end
  if not any then
    return
  end

  local plugged = hl.get_monitors({ all = true })
  for _, monitor in ipairs(plugged) do
    for identity in pairs(off) do
      if monitor.description == identity or (monitor.name == off[identity]) then
        connectors[monitor.name] = true
      end
    end
  end
  local alone = #plugged > 0 and not showing(connectors)
  for identity, output in pairs(off) do
    if lit[identity] ~= alone then
      lit[identity] = alone
      start.set({ output = output, disabled = not alone })
    end
  end
end

-- What the user's own files decide for each connected monitor, for the panel and
-- Settings to say so instead of offering a choice that wouldn't stay.
local function report()
  local lines = {}
  for _, monitor in ipairs(hl.get_monitors({ all = true })) do
    local fields = {}
    for field in pairs(start.theirs(monitor)) do
      fields[#fields + 1] = field
    end
    if _G.reynard_monitor_panel_settings == false then
      fields = { "all" }
    end
    if #fields > 0 then
      table.sort(fields)
      lines[#lines + 1] = monitor.name .. "\t" .. table.concat(fields, ",") .. "\n"
    end
  end
  table.sort(lines)
  local text = table.concat(lines)

  local file = io.open(FROM_FILES, "r")
  local before = file and file:read("a") or ""
  if file then
    file:close()
  end
  if text ~= before then
    file = io.open(FROM_FILES, "w")
    if file then
      file:write(text)
      file:close()
    end
  end
end

-- GDK_SCALE is one value for the whole session, so it follows the lowest
-- monitor scale: XWayland apps end up a little small on denser screens rather
-- than oversized on the others. GTK only honors integers, so round it. Left to
-- hypr/monitors.lua until a scale has been chosen here.
local function set_gdk_scale(settings, identities)
  local lowest = nil
  local chosen = false

  for _, monitor in ipairs(hl.get_monitors()) do
    if not monitor.is_mirror then
      local saved = settings[identities[monitor.name]]
      chosen = chosen or (saved ~= nil and saved.scale ~= nil)
      local scale = (saved and saved.scale) or monitor.scale
      if scale and (not lowest or scale < lowest) then
        lowest = scale
      end
    end
  end

  if chosen and lowest then
    hl.env("GDK_SCALE", tostring(math.max(1, math.floor(lowest + 0.5))))
  end
end

-- Apply the saved settings of the connected monitors, or just of `only`, and
-- start the rest at the scale that suits them. While the config loads every one
-- is applied, since the rules just read from hypr/monitors.lua would otherwise
-- win; afterwards one already running as it should is left alone.
function M.apply(loading, only)
  local settings = load()
  local chosen = options.load()
  local identities = o.workspaces.identities()

  keep_off(chosen)

  for _, monitor in ipairs(hl.get_monitors()) do
    -- A mirror has no workspaces, and so no identity there.
    local identity = identities[monitor.name] or monitor.description
    local off = chosen[identity] and chosen[identity].off and not lit[identity]
    if monitor.name ~= "FALLBACK" and not off and (not only or monitor.name == only) then
      local saved = settings[identity]
      local wanted = rule(monitor, saved, chosen[identity], identities, loading)
      if wanted then
        start.set(wanted)
      end
      if not monitor.is_mirror and not (saved and saved.scale) and _G.reynard_monitor_panel_settings ~= false then
        local first = start.rule(monitor)
        if first and (loading or not matches(monitor, { scale = first.scale })) then
          start.apply(first)
        end
      end
    end
  end

  set_gdk_scale(settings, identities)
end

-- Bring GDK_SCALE up to date after a save, without touching any monitor: the
-- command that saved has already applied the change, in the order it chose.
function M.update_gdk_scale()
  local settings = load()
  if next(settings) ~= nil then
    set_gdk_scale(settings, o.workspaces.identities())
  end
end

M.apply(true)

-- What follows is the end of the user's hyprland.lua.
start.reading_theirs(true)

local function loaded()
  start.reading_theirs(false)
  M.apply(false)
  report()
end

hl.on("hyprland.start", loaded)
hl.on("config.reloaded", loaded)

hl.on("monitor.added", function(monitor)
  start.reading_theirs(false)
  M.apply(false, monitor and monitor.name)
  report()
end)

-- Once Hyprland is done taking it down, as in monitor-workspaces.
hl.on("monitor.removed", function()
  hl.timer(function()
    keep_off(options.load())
  end, { type = "oneshot", timeout = 1 })
end)

o.monitor_settings = M

return M
