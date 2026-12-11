-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/

-- Anarchy's bootstrap keeps path setup out of this user config.
dofile((os.getenv("ANARCHY_PATH") or "/usr/share/anarchy") .. "/default/hypr/bootstrap.lua")

-- Disable all Anarchy default bindings. Add your own in hypr/bindings.lua.
-- anarchy_default_bindings = false
--
-- Disable Anarchy's default touchpad gestures. Add your own in hypr/input.lua.
-- anarchy_default_gestures = false

-- Load Anarchy defaults.
require("default.hypr.anarchy")

-- Put your personal overrides in these files. They're loaded after Anarchy's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })
