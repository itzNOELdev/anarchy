-- The one place that knows about a monitor's scale: which scales its mode can
-- take, which ones are offered as buttons, and which one suits it best.
-- default/hypr/monitors.lua starts a new monitor at that one, and
-- reynard-hyprland-monitor-scales prints all of it for the display panels,
-- Settings and the scaling command. It needs nothing of Hyprland's.

local M = {}

-- Hyprland takes no scale under 0.25. It has no highest one, but past 15 the
-- desktop is a handful of letters, so that is where Reynard stops.
M.SMALLEST = 0.25
M.LARGEST = 15

-- Where between 1x and 4x the buttons should fall. These are targets and not the
-- buttons: a mode can take dozens of scales, and M.buttons finds the one nearest
-- to each target that it really can, such as 3.2 where it can't do 3.
local TARGETS = { 1.25, 1.5, 1.6, 2, 2.5, 3 }

-- The room the desktop was checked in. A scale that leaves less is warned about.
local LEAST_LONG, LEAST_SHORT = 640, 360

-- A scale that leaves fewer points than this on the short side counts as
-- cramped when picking the one to start with.
local ROOMY_SHORT = 900

-- Viewing distances in centimeters, by the kind of screen. CSS's reference
-- pixel, a 96th of an inch seen from 28 inches, is what a point should look
-- like from there.
local HANDHELD, LAPTOP, MONITOR, TV = 40, 53, 63, 250
local REFERENCE_DENSITY, REFERENCE_DISTANCE = 96, 71.12

local function log2(x)
  return math.log(x) / math.log(2)
end

local function gcd(a, b)
  while b ~= 0 do
    a, b = b, a % b
  end
  return a
end

-- Every scale the mode can take, smallest first. Hyprland works in 120ths, and
-- refuses one that doesn't divide both sides into whole points.
function M.all(width, height)
  local list = {}
  if not (width > 0 and height > 0) then
    return list
  end
  local divisor = gcd(math.floor(width) * 120, math.floor(height) * 120)
  for units = math.floor(M.SMALLEST * 120), M.LARGEST * 120 do
    if divisor % units == 0 then
      list[#list + 1] = units / 120
    end
  end
  return list
end

-- The scales to offer as buttons: 1x, 4x, and between them the one nearest to
-- each target that the mode can take, unless that is far from it or hard to tell
-- from one already there.
function M.buttons(width, height)
  local all = M.all(width, height)
  local can, out, missing = {}, {}, {}
  for _, scale in ipairs(all) do
    can[scale] = true
  end

  for _, scale in ipairs({ 1, 4 }) do
    if can[scale] then
      out[#out + 1] = scale
    end
  end
  for _, scale in ipairs(TARGETS) do
    if can[scale] then
      out[#out + 1] = scale
    else
      missing[#missing + 1] = scale
    end
  end

  for _, target in ipairs(missing) do
    local best
    for _, scale in ipairs(all) do
      local apart = scale > 1 and scale < 4 and math.abs(log2(scale / target)) < 0.25
      for _, taken in ipairs(out) do
        apart = apart and math.abs(log2(scale / taken)) > 0.08
      end
      -- Of two equally near, the smaller, which leaves more room.
      if apart and (not best or math.abs(scale - target) < math.abs(best - target) - 1e-6) then
        best = scale
      end
    end
    out[#out + 1] = best
  end

  table.sort(out)
  return out
end

-- The screen's density and height, in points per inch and centimeters, or nil
-- where the size it reports can't be right: none, one of another shape than
-- the mode, or a few inches on a cable, which is an aspect ratio written where
-- the size belongs.
local function physical(width, height, mm_width, mm_height, built_in)
  if not (mm_width and mm_height and mm_width > 0 and mm_height > 0) then
    return nil
  end
  local across, down = width / (mm_width / 25.4), height / (mm_height / 25.4)
  if math.abs(across - down) / math.max(across, down) > 0.1 then
    return nil
  end
  local diagonal = math.sqrt(mm_width ^ 2 + mm_height ^ 2) / 25.4
  if diagonal < (built_in and 4 or 10) then
    return nil
  end
  return (across + down) / 2, math.min(mm_width, mm_height) / 10, diagonal
end

-- The scale at which a point looks the size it should from where the screen is
-- seen, whatever the mode can take. Distance goes by height rather than
-- diagonal, since an ultrawide is no further away than the monitor it is two of.
function M.ideal(width, height, mm_width, mm_height, built_in)
  local density, tall, diagonal = physical(width, height, mm_width, mm_height, built_in)
  if not density then
    -- Nothing but the resolution to go by.
    return math.min(width, height) / (built_in and 1080 or 1440)
  end
  local distance = MONITOR
  if built_in then
    distance = diagonal < 10 and HANDHELD or LAPTOP
  elseif tall >= 60 then
    distance = TV
  end
  return density / REFERENCE_DENSITY * distance / REFERENCE_DISTANCE
end

-- The button that comes closest to it without leaving the desktop cramped.
function M.recommended(width, height, mm_width, mm_height, built_in)
  local ideal = M.ideal(width, height, mm_width, mm_height, built_in)
  local best, best_cost = 1, math.huge
  for _, scale in ipairs(M.buttons(width, height)) do
    local cost = math.abs(log2(scale / ideal))
    local short = math.min(width, height) / scale
    if short < ROOMY_SHORT then
      cost = cost + 2 * log2(ROOMY_SHORT / short)
    end
    if cost < best_cost then
      best, best_cost = scale, cost
    end
  end
  return best
end

-- The smallest and largest scale that need no warning: under the first
-- everything is half the size it should be, over the second things stop fitting.
function M.comfortable(width, height, mm_width, mm_height, built_in)
  local long, short = math.max(width, height), math.min(width, height)
  return math.min(1, M.ideal(width, height, mm_width, mm_height, built_in) / 2),
    math.max(1, math.min(long / LEAST_LONG, short / LEAST_SHORT))
end

function M.built_in(name)
  return name:match("^eDP%-") ~= nil or name:match("^LVDS%-") ~= nil or name:match("^DSI%-") ~= nil
end

return M
