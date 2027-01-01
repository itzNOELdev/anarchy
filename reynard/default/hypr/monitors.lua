-- Reynard's monitor defaults: every monitor at its preferred mode, placed
-- automatically. The display panel's choices for a monitor
-- (default/hypr/monitor-settings.lua) and anything in hypr/monitors.lua load
-- after these and win; a monitor nobody chose a scale for starts at the one
-- that suits it best (default/hypr/monitor-start.lua), which takes over from
-- "auto" as soon as the monitor is there to measure.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
require("default.hypr.monitor-start").watch()

-- GDK_SCALE is the factor GTK draws its own UI at, which sizes X11/XWayland
-- windows: Reynard leaves those unscaled by the compositor so they stay crisp.
-- 2 suits the high-density displays Reynard assumes; a scale chosen in the
-- display panel replaces it with one following the lowest monitor scale.
hl.env("GDK_SCALE", "2")

-- The main display, chosen in Settings, is where the pointer starts.
local main = require("default.hypr.monitor-options").main()
if main then
  hl.config({ cursor = { default_monitor = main } })
end
