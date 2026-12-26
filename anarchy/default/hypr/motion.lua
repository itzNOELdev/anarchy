-- How long Hyprland fades the shell's overlays in and out, so they keep time
-- with everything else: Anarchy's own default/anarchy/motion.toml, then
-- [motion] in the theme's shell.toml and in the user's, as `anarchy motion`
-- sets it and Style.qml reads it.
local paths = require("default.hypr.paths")

local motion = { open = 0, close = 0 }

for _, path in ipairs({
  paths.anarchy_path .. "/default/anarchy/motion.toml",
  paths.home .. "/.local/state/anarchy/current/theme/shell.toml",
  paths.home .. "/.config/anarchy/shell.toml",
}) do
  local file = io.open(path, "r")
  if file then
    local section
    for line in file:lines() do
      section = line:match("^%s*%[(.-)%]") or section
      local key, value = line:match("^%s*(%a+)%s*=%s*([%d.]+)")
      if section == "motion" and motion[key] and tonumber(value) then
        motion[key] = math.max(0, math.min(500, tonumber(value)))
      end
    end
    file:close()
  end
end

-- Hyprland counts in tenths of a second.
local function fade(leaf, ms)
  hl.animation({ leaf = leaf, enabled = ms > 0, speed = math.max(ms, 1) / 100, bezier = "almostLinear" })
end

fade("fadeLayersIn", motion.open)
fade("fadeLayersOut", motion.close)
