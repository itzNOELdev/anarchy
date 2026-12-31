-- The session entry point when the user runs Reynard's image defaults.
dofile(os.getenv("REYNARD_PATH") .. "/default/hypr/bootstrap.lua")
local optional = require("default.hypr.require_optional")

-- In a reload, removing an early override restores the default.
reynard_default_bindings = nil
reynard_default_gestures = nil
optional.module("hypr.early")

require("default.hypr.reynard")
optional.module("hypr.monitors")
optional.module("hypr.input")
optional.module("hypr.bindings")
optional.module("hypr.looknfeel")
optional.module("hypr.autostart")
require("default.hypr.toggles")
