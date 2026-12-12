-- The session entry point when the user runs Anarchy's image defaults.
dofile(os.getenv("ANARCHY_PATH") .. "/default/hypr/bootstrap.lua")
local optional = require("default.hypr.require_optional")

-- In a reload, removing an early override restores the default.
anarchy_default_bindings = nil
anarchy_default_gestures = nil
optional.module("hypr.early")

require("default.hypr.anarchy")
optional.module("hypr.monitors")
optional.module("hypr.input")
optional.module("hypr.bindings")
optional.module("hypr.looknfeel")
optional.module("hypr.autostart")
require("default.hypr.toggles")
