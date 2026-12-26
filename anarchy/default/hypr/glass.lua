-- Frosted glass from the glassy Starship (#14726), shared by Glassy windows and
-- the Glassy bar: whatever is behind a see-through surface is blurred.
local paths = require("default.hypr.paths")

return function()
  -- Blur costs every frame when the session renders on the CPU, so the Glassy
  -- toggles leave it as it is there: off, unless the user's own looknfeel.lua
  -- or Settings turned it on.
  if o.software_rendering_defaults("blur") then
    return
  end

  local no_blur = io.open(paths.state_home .. "/anarchy/toggles/hypr/no-blur.lua", "r")
  if no_blur then
    no_blur:close()
  end

  hl.config({
    decoration = {
      blur = {
        enabled = no_blur == nil,
        size = 4,
        passes = 2,
        new_optimizations = true,
        xray = false,
        contrast = 1.0,
        brightness = 0.75,
        noise = 0.01,
        vibrancy = 0.35,
        vibrancy_darkness = 0.35,
        popups = true,
      },
    },
  })
end
