-- Anarchy Hyprland setup: helpers, defaults, and current theme overrides.

require("default.hypr.helpers")
local tiny = require("default.hypr.tiny")
local require_optional = require("default.hypr.require_optional")
-- Before any binding, as it has a say in what some of them do.
require("default.hypr.scatter").set_up()
require("default.hypr.layout-picker").set_up()
require("default.hypr.overview").set_up()
require("default.hypr.scrolling").set_up()
require("default.hypr.tiling").set_up()

-- Use Anarchy defaults, but don't edit these directly.
if not o.tiny() then
  require("default.hypr.autostart")
end
-- Before any monitor rule, so every one of them passes through it.
require("default.hypr.monitors")
require("default.hypr.monitor-workspaces")
if _G.anarchy_default_bindings ~= false then
  require("default.hypr.bindings.media")
  require("default.hypr.bindings.clipboard")
  require("default.hypr.bindings.input-method")
  require("default.hypr.bindings.jis")
  require("default.hypr.bindings.tiling")
  require("default.hypr.bindings.views")
  require("default.hypr.bindings.utilities")
  require("default.hypr.bindings.dictation")
  require("default.hypr.bindings.jill")
  require_optional.module("default.hypr.bindings.applications")
end
if _G.anarchy_default_gestures ~= false then
  require("default.hypr.gestures")
end
require("default.hypr.envs")
require("default.hypr.looknfeel")
require("default.hypr.qconsole")
require("default.hypr.dock-dodge")
require("default.hypr.input")
require("default.hypr.windows")
require("default.hypr.pop")

-- Current theme overrides.
require_optional.module("anarchy.current.theme.hyprland")

-- Lighter defaults for a session that renders on the CPU, over the theme's.
require("default.hypr.software-rendering")

-- Tiny's lean look, over the theme's.
tiny.apply()
