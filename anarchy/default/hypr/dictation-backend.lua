-- Backends may supply their own desktop integration without editing the
-- user's Hyprland config. Recording bindings remain owned by Anarchy.
-- Not in Tiny: the integration may start a process of its own
-- for a daemon that Tiny keeps off.
if o.tiny() then
  return
end

local paths = require("default.hypr.paths")
local file = io.open(paths.config_home .. "/anarchy/defaults/dictation", "r")
local backend = nil
if file then
  backend = file:read("*l")
  file:close()
end

if (not backend or backend == "") and not o.cmd_missing("voxtype") then
  backend = "voxtype"
end

if not backend or not backend:match("^[a-z0-9][a-z0-9-]*$") or o.cmd_missing("anarchy-dictation-" .. backend) then
  return
end

local integration = paths.config_home .. "/" .. backend .. "/shortcuts.lua"
local file = io.open(integration, "r")
if file then
  file:close()
  local ok, error = pcall(dofile, integration)
  if not ok then
    print("Could not load dictation backend " .. backend .. ": " .. tostring(error))
  end
end
