-- What was chosen in Settings, or with reynard option, shortcut, login-item and
-- window-rule, all of which keep it in ~/.config/reynard/hyprland.json. Read after
-- Reynard's defaults and before the user's own Hyprland files, so those win, and
-- before the toggles, which win over both while they are on.
--
--   { "options": { "general:gaps_in": 4 },
--     "gestures": false,
--     "shortcuts": [{ "keys", "description", "kind", "value" }],
--     "shortcutsOff": ["SUPER + K"],
--     "loginItems": [{ "command", "name" }],
--     "windowRules": [{ "class", "title", "float", ..., "workspace", "display" }] }

local paths = require("default.hypr.paths")
local json = require("default.hypr.json")

local M = {}

-- One choice with a mistake in it, such as from editing the file by hand, leaves
-- the others and the user's own files as they are, and is told of at the end.
local problems = {}

local function read()
  local file = io.open(paths.config_home .. "/reynard/hyprland.json", "r")
  if not file then
    return {}
  end
  local text = file:read("a")
  file:close()
  local chosen = json.decode(text)
  if type(chosen) ~= "table" then
    problems[#problems + 1] = "not JSON, so nothing in it applies"
    return {}
  end
  return chosen
end

local function list(value)
  return type(value) == "table" and value or {}
end

-- Hyprland's tables spell names with underscores where hyprctl has hyphens.
local function options(chosen)
  local config = {}
  for name, value in pairs(list(chosen)) do
    local node, last = config, nil
    for part in tostring(name):gsub("-", "_"):gmatch("[^:]+") do
      if last then
        node[last] = type(node[last]) == "table" and node[last] or {}
        node = node[last]
      end
      last = part
    end
    if last and type(value) ~= "table" then
      node[last] = value
    end
  end
  if next(config) then
    hl.config(config)
  end
end

local function shortcut(chosen)
  local action = chosen.value
  if chosen.kind == "launch" or chosen.kind == "webapp" or chosen.kind == "menu" then
    action = { [chosen.kind] = chosen.value }
  elseif chosen.kind ~= "command" then
    error("no such kind of shortcut: " .. tostring(chosen.kind))
  end
  o.rebind(chosen.keys, chosen.description or chosen.value, action)
end

-- A workspace is the number the user sees, on the display the rule names or the
-- one in use, while Hyprland's rules know only its own numbers, ten for each
-- display. So there is a rule for each display's, and only the right one is on.
-- All are made at once, as one made later would come after the user's own.
local DISPLAYS, SLOTS = 8, 10
local placed = {}

local function place(focused)
  focused = focused or hl.get_active_monitor()
  for _, rule in ipairs(placed) do
    local monitor, named = focused and focused.name, nil
    for name, identity in pairs(rule.display and o.workspaces.identities() or {}) do
      if identity == rule.display and hl.get_monitor(name) then
        monitor, named = name, name
      end
    end
    local id = monitor and o.workspaces.workspace_id({ name = monitor }, rule.number) or rule.number
    if id ~= rule.id then
      hl.window_rule({ name = rule.name .. rule.id, enabled = false })
      hl.window_rule({ name = rule.name .. id, enabled = true })
      rule.id = id
    end
    -- A workspace that isn't there yet would open on the display in use. Told of
    -- again only when the connector changes, as Hyprland keeps all it was told.
    if named and rule.on[id] ~= named then
      hl.window_rule({ name = rule.name .. id, enabled = true, monitor = named })
      rule.on[id] = named
    end
  end
end

local function window_rule(chosen, index)
  local match, rules = { class = chosen.class, title = chosen.title }, {}
  if not next(match) then
    error("a window rule names a class or a title")
  end
  for _, effect in ipairs({ "float", "tile", "center", "fullscreen", "maximize", "pin" }) do
    if chosen[effect] == true then
      rules[effect] = true
    end
  end
  if chosen.opacity and chosen.opacity < 1 then
    rules.opacity = ("%.2f"):format(chosen.opacity)
  end
  if chosen.width and chosen.height then
    rules.size = { math.floor(chosen.width), math.floor(chosen.height) }
  end
  local number = math.tointeger(tonumber(chosen.workspace))
  if not number then
    rules.workspace = chosen.workspace
  end
  if next(rules) then
    o.window(match, rules)
  end
  if number then
    local rule = { name = "reynard-choice-" .. index .. "-", number = number, display = chosen.display, id = number, on = {} }
    for display = 0, DISPLAYS - 1 do
      local id = display * SLOTS + number
      hl.window_rule({
        name = rule.name .. id, enabled = id == number, workspace = tostring(id),
        match = { class = chosen.class, title = chosen.title },
      })
    end
    placed[#placed + 1] = rule
  end
end

local function each(chosen, apply)
  for index, item in ipairs(list(chosen)) do
    local ok, problem = pcall(apply, item, index)
    if not ok then
      problems[#problems + 1] = tostring(problem)
    end
  end
end

function M.apply()
  local chosen = read()
  each({ chosen.options }, options)
  if chosen.gestures == false then
    for _, fingers in ipairs({ 3, 4 }) do
      for _, direction in ipairs({ "left", "right", "up", "down" }) do
        hl.gesture({ fingers = fingers, direction = direction, action = "unset" })
      end
    end
  end
  each(chosen.shortcutsOff, hl.unbind)
  each(chosen.shortcuts, shortcut)
  each(chosen.loginItems, function(item) o.launch_on_start(item.command) end)
  each(chosen.windowRules, window_rule)
  if #placed > 0 then
    -- This comes before the display is the active one, so it is taken from there.
    hl.on("monitor.focused", place)
    for _, event in ipairs({ "monitor.added", "monitor.removed", "monitor.layout_changed", "config.reloaded" }) do
      hl.on(event, function() place() end)
    end
  end
end

function M.report()
  if #problems > 0 then
    error("~/.config/reynard/hyprland.json: " .. table.concat(problems, "; "), 0)
  end
end

return M
