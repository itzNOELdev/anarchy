-- The cursor grows while the mouse is shaken, and can lean as it moves, as
-- default/anarchy/cursor.toml, the theme and `anarchy cursors` say. Perk draws
-- both. It reloads the config once it is in, which is the pass that finds its
-- options here, and without it the cursor is Hyprland's own.
local PERK = "/usr/lib/perk/perk.so"

local cursor = require("default.hypr.shell-toml")("cursor", {
  shake = { ["true"] = true, ["false"] = true },
  size = { 2, 6 },
  effort = { light = true, medium = true, hard = true },
  effect = { none = true, tilt = true, rotate = true, stretch = true },
})
local shake, effect = cursor.shake ~= "false", cursor.effect or "none"

-- With both off there is nothing for it to do, so it is left out.
local file = (shake or effect ~= "none") and io.open(PERK, "r")
if file then
  file:close()
  hl.plugin.load(PERK)
end

if hl.plugin and hl.plugin.perk then
  hl.config({
    plugin = {
      perk = {
        shake = shake,
        size = cursor.size,
        -- How many times over the pointer has to cross its own ground.
        needed = ({ light = 2.5, medium = 3.5, hard = 5 })[cursor.effort],
        effect = effect,
      },
    },
  })
end
