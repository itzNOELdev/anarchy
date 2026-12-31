-- A session that renders on the CPU (llvmpipe or softpipe) draws nothing just
-- for show: no animations, blur or shadows. How see-through windows are is left
-- to Appearance > Windows > Window Opacity.
-- reynard-hyprland-software-rendering marks the session once Hyprland is up
-- and has picked its renderer, then reloads. This loads after the theme and
-- before ~/.config/hypr, so the user's own looknfeel.lua still has the last
-- word. Turning animations on in Settings (reynard-toggle-animations) lifts
-- them and the shadows, and turning blur on (reynard-toggle-blur) lifts that,
-- in later sessions too. The Glassy toggles load after that and check
-- o.software_rendering_defaults() themselves (default/hypr/glass.lua).

if o.software_rendering_defaults("animations") then
  require("default.hypr.toggles.no-animations")
  hl.config({ decoration = { shadow = { enabled = false } } })
end
if o.software_rendering_defaults("blur") then
  require("default.hypr.toggles.no-blur")
end
