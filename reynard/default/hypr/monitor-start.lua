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

-- From here on, note every rule made. Called after Reynard's own catch-all.
function M.watch()
  hl.monitor = function(spec)
    if type(spec) == "table" and type(spec.output) == "string" then
      if not rules[spec.output] then
        rules[spec.output] = {}
        order[#order + 1] = spec.output
      end
      for field, value in pairs(spec) do
        rules[spec.output][field] = value
      end
    end
    return hl_monitor(spec)
  end
end

-- The rule written for this monitor, by connector or description.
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
