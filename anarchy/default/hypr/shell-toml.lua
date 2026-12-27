-- Settings from one section of Anarchy's own default/anarchy/<name>.toml, then of
-- the theme's shell.toml and of the user's, a later one winning. `limits` gives
-- each key's lowest and highest value, or the words it takes.
local paths = require("default.hypr.paths")

return function(name, limits)
  local values = {}
  for _, path in ipairs({
    paths.anarchy_path .. "/default/anarchy/" .. name .. ".toml",
    paths.home .. "/.local/state/anarchy/current/theme/shell.toml",
    paths.home .. "/.config/anarchy/shell.toml",
  }) do
    local file = io.open(path, "r")
    if file then
      local section
      for line in file:lines() do
        section = line:match("^%s*%[(.-)%]") or section
        local key, value = line:match('^%s*([%a-]+)%s*=%s*"?([%w.]+)')
        local limit = section == name and limits[key]
        if limit and limit[1] and tonumber(value) then
          values[key] = math.max(limit[1], math.min(limit[2], tonumber(value)))
        elseif limit and limit[value] then
          values[key] = value
        end
      end
      file:close()
    end
  end
  return values
end
