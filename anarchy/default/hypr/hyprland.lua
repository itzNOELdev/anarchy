-- The session entry point when the user runs Anarchy's image defaults.
dofile(os.getenv("ANARCHY_PATH") .. "/default/hypr/bootstrap.lua")
require("default.hypr.anarchy")
require("default.hypr.toggles")
