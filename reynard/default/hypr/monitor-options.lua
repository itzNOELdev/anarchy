-- What was chosen for each monitor besides its mode, place, scale and rotation:
-- off, mirroring, adaptive sync and color. bin/reynard-display writes it, for
-- Settings, Hob and the command line alike, as one line per choice: the field of
-- hl.monitor, its value, and the monitor's identity (see monitor-workspaces).

local paths = require("default.hypr.paths")

local DIR = paths.state_home .. "/reynard/monitors/"

local M = {}

-- What each field is when nobody chose it, so taking a choice back undoes it.
M.defaults = {
  vrr = -1,
  bitdepth = 8,
  cm = "srgb",
  sdrbrightness = 1,
  sdrsaturation = 1,
  sdr_min_luminance = 0.2,
  sdr_max_luminance = 80,
  sdr_eotf = "default",
  mirror = "",
}

-- What suits regular content while in HDR, where Hyprland's own leave it dim and
-- its blacks gray.
M.in_hdr = {
  sdr_max_luminance = 220,
  sdr_min_luminance = 0.005,
  sdr_eotf = "gamma22",
}

local function ignored()
  return _G.reynard_monitor_panel_settings == false
end

local function first_line(name)
  local file = io.open(DIR .. name, "r")
  local line = file and file:read("l")
  if file then
    file:close()
  end
  return line ~= "" and line or nil
end

-- By identity: the fields chosen, and "off" with the connector it was on.
function M.load()
  local options = {}
  local file = not ignored() and io.open(DIR .. "options", "r")
  if not file then
    return options
  end
  for line in file:lines() do
    local field, value, identity = line:match("^([^\t]+)\t([^\t]+)\t([^\t]+)$")
    if field == "off" or M.defaults[field] ~= nil then
      if type(M.defaults[field]) == "number" then
        value = tonumber(value)
      end
      options[identity] = options[identity] or {}
      options[identity][field] = value
    end
  end
  file:close()
  return options
end

-- How a rule names the monitor, wherever it is plugged in. One that only its
-- connector tells from its twin goes by that.
function M.selector(identity, connector)
  if identity == connector or identity:match(" #%d+$") then
    return connector
  end
  return "desc:" .. identity
end

function M.main()
  local identity = first_line("main")
  if not identity then
    return nil
  end
  -- A connector has no space in it, and a description always does.
  return identity:match("%s") and M.selector(identity) or identity
end

function M.auto_hdr()
  return tonumber(first_line("auto-hdr")) or 0
end

return M
