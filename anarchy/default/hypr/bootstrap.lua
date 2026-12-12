-- Hyprland bootstrap for Anarchy's Lua module path.

local paths = dofile(os.getenv("ANARCHY_PATH") .. "/default/hypr/paths.lua")
local reload_prefixes = {
  "default.hypr",
  "hypr",
  "anarchy.current.theme",
}

local function should_reload_module(module)
  for _, prefix in ipairs(reload_prefixes) do
    if module == prefix or module:sub(1, #prefix + 1) == prefix .. "." then
      return true
    end
  end

  return false
end

local modules_to_reload = {}
for module in pairs(package.loaded) do
  if should_reload_module(module) then
    table.insert(modules_to_reload, module)
  end
end

for _, module in ipairs(modules_to_reload) do
  package.loaded[module] = nil
end

-- Follow the same XDG paths as the session launcher and config commands.
package.path = table.concat({
  paths.state_home .. "/?.lua",
  paths.config_home .. "/?.lua",
  paths.anarchy_path .. "/?.lua",
  package.path,
}, ";")
