-- The cursor grows while the mouse is shaken, and can lean as it moves, as
-- default/reynard/cursor.toml, the theme and `reynard cursors` say. Kite's
-- resize arrow turns with the window's edge, with one head where the edge can't
-- be moved, and its shapes melt into each other unless that is off. That only
-- works for a set whose arrows are one drawing. Perk draws it all. It reloads
-- the config once it is in, which is the pass that finds its options here, and
-- without it the cursor is Hyprland's own.
local PERK = "/usr/lib64/perk/perk.so"

local cursor = require("default.hypr.shell-toml")("cursor", {
  shake = { ["true"] = true, ["false"] = true },
  size = { 2, 6 },
  effort = { light = true, medium = true, hard = true },
  effect = { none = true, tilt = true, rotate = true, stretch = true },
  melt = { ["true"] = true, ["false"] = true },
})
local shake, effect = cursor.shake ~= "false", cursor.effect or "none"

-- The set in use, which `reynard cursors` keeps up to date in Perk as well.
local set = io.open(os.getenv("HOME") .. "/.local/state/reynard/current/cursors.name", "r")
local fluid = not set or set:read("l") == "kite"
if set then
  set:close()
end

-- With all of them off there is nothing for it to do, so it is left out.
local file = (shake or fluid or effect ~= "none") and io.open(PERK, "r")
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
        fluid = fluid,
        melt = cursor.melt ~= "false",
      },
    },
  })
end
