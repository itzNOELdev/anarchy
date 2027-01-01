-- The scale a monitor starts at until someone chooses one: the best for its
-- resolution, size and distance (default/hypr/monitor-scale.lua), rather than
-- Hyprland's "auto", which goes by density alone. Choosing one anywhere, in the
-- display panel, Settings or a rule in hypr/monitors.lua, is choosing one:
-- monitor-settings asks here only for a monitor without one saved, and a rule
-- naming a scale is never touched.

local scales = require("default.hypr.monitor-scale")

local M = {}

-- What the rules read so far say, by the output they name. Hyprland has no way
-- to ask for a monitor's rule back.
local rules = {}
local order = {}

local hl_monitor = hl.monitor

-- The latest rule written for this monitor, by connector or description, which
-- is the one Hyprland follows.
local function own_rule(monitor)
  for i = #order, 1, -1 do
    local output = order[i]
    local description = output:match("^desc:(.+)$")
    if output == monitor.name
      or (description and (monitor.description or ""):sub(1, #description) == description) then
      return rules[output]
    end
  end
end

local function note(spec)
  for i, output in ipairs(order) do
    if output == spec.output then
      table.remove(order, i)
      break
    end
  end
  order[#order + 1] = spec.output
  rules[spec.output] = rules[spec.output] or {}
  for field, value in pairs(spec) do
    rules[spec.output][field] = value
  end
end

-- From here on, note every rule made. Called after Reynard's own catch-all.
--
-- One naming a connector, as the display panel's do, would also hide a rule the
-- monitor has by description, 10-bit color and all, since Hyprland follows only
-- the latest. So it goes on from that one.
function M.watch()
  hl.monitor = function(spec)
    if type(spec) ~= "table" or type(spec.output) ~= "string" then
      return hl_monitor(spec)
    end
    local whole = {}
    for _, monitor in ipairs(hl.get_monitors()) do
      if monitor.name == spec.output then
        for field, value in pairs(own_rule(monitor) or {}) do
          whole[field] = value
        end
      end
    end
    for field, value in pairs(spec) do
      whole[field] = value
    end
    note(whole)
    return hl_monitor(whole)
  end
end

-- What to ask of hl.monitor for it to start at its best scale, or nil where a
-- rule already names one.
function M.rule(monitor)
  local own, catch_all = own_rule(monitor), rules[""]
  if (own and tonumber(own.scale)) or (not own and catch_all and tonumber(catch_all.scale)) then
    return nil
  end
  if not ((monitor.width or 0) > 0 and (monitor.height or 0) > 0) then
    return nil
  end

  -- Added to the rule it has, since Hyprland follows only one. Without one,
  -- what the user's catch-all says goes along.
  local rule = {}
  if not own then
    for field, value in pairs(catch_all or {}) do
      rule[field] = value
    end
  end
  rule.output = own and own.output or monitor.name
  rule.scale = scales.recommended(monitor.width, monitor.height,
    monitor.physical_width, monitor.physical_height, scales.built_in(monitor.name))
  return rule
end

-- Past the note-taking: a scale set here isn't one somebody chose.
function M.apply(rule)
  hl_monitor(rule)
end

return M
