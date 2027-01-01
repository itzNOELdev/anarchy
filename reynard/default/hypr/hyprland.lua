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

-- What the Settings app saved, last, so what was just chosen there shows. A user
-- with a hyprland.lua of their own has it loaded from there instead, where the
-- app put it after their additions.
local paths = require("default.hypr.paths")
local own = io.open(paths.config_home .. "/hypr/hyprland.lua", "r")
if own then
  own:close()
else
  optional.module("hypr.den")
end
