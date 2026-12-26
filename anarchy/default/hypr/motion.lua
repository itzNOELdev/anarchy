-- How long Hyprland takes to open and close app windows, and to fade the
-- shell's overlays in and out, so they keep time with everything else: as
-- default/anarchy/motion.toml, the theme and `anarchy motion` say, which
-- Style.qml reads too.
local motion = require("default.hypr.shell-toml")("motion", {
  open = { 0, 500 },
  close = { 0, 500 },
  ["window-open"] = { 0, 1000 },
  ["window-close"] = { 0, 1000 },
})

-- Hyprland counts in tenths of a second.
local function animate(leaf, ms, bezier, style)
  hl.animation({ leaf = leaf, enabled = ms > 0, speed = math.max(math.floor(ms + 0.5), 1) / 100, bezier = bezier, style = style })
end

animate("fadeLayersIn", motion.open or 0, "almostLinear")
animate("fadeLayersOut", motion.close or 0, "almostLinear")

-- A window is all there well before it stops growing.
local window_open, window_close = motion["window-open"] or 0, motion["window-close"] or 0
animate("windowsIn", window_open, "easeOutQuint", "popin 87%")
animate("fadeIn", window_open * 0.42, "almostLinear")
animate("windowsOut", window_close, "linear", "popin 87%")
animate("fadeOut", window_close * 0.98, "almostLinear")
