-- Has the apps of a session back where they were, out of sight.
--
-- anarchy-session starts the apps, and gives each a number that its windows are
-- known by. This sends them to their workspaces as they open and puts them in
-- their places, and says how far it is in a file, which the startup cover of the
-- shell shows (shell/services/BackgroundIntro.qml).

local paths = require("default.hypr.paths")
local session = require("default.hypr.session")
local tiles = require("default.hypr.tiles")

local M = {}

o = o or {}
o.session = M

local PROGRESS = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/anarchy-session.json"
local CHOICE = paths.config_home .. "/anarchy/defaults/session"
local RULE = "anarchy-reopen-"
-- An app that had several windows may well open fewer. How long after one another
-- is waited for.
local ANOTHER_MS = 2500
-- How long the last window has to settle in.
local SETTLE_MS = 200
-- How many logins in a row may end halfway before the next one opens nothing.
local TRIES = 2

-- Each window that is to come back, in the order they were used.
local coming = {}
local monitors = {}
-- By workspace: how far the desk of a Canvas had moved.
local desks = {}
-- By class: the rule that sends its next window to its workspace.
local rules, rule_count = {}, 0
local state, helper = nil, nil
-- Whether this is the startup cover's to show.
local at_login = false

local function quoted(text)
  return '"' .. tostring(text):gsub('[%c"\\]', function(byte) return string.format("\\u%04x", byte:byte()) end) .. '"'
end

-- One entry for each app that is started, and ready once all of its windows are.
local function tell()
  local apps, by_launch = {}, {}
  for _, entry in ipairs(coming) do
    if entry.launch and not entry.quiet then
      local app = by_launch[entry.launch]
      if not app then
        app = { name = entry.name or entry.class, icon = entry.icon or "", state = "open" }
        by_launch[entry.launch] = app
        table.insert(apps, app)
      end
      if entry.state == "waiting" then
        app.state = "waiting"
      elseif entry.state == "failed" and app.state == "open" then
        app.state = "failed"
      end
    end
  end
  local list = {}
  for _, app in ipairs(apps) do
    table.insert(list, string.format('{"name":%s,"icon":%s,"state":%s}', quoted(app.name), quoted(app.icon), quoted(app.state)))
  end
  local file = io.open(PROGRESS .. ".new", "w")
  if file then
    file:write(string.format('{"state":%s,"login":%s,"apps":[%s]}\n', quoted(state), tostring(at_login), table.concat(list, ",")))
    file:close()
    os.rename(PROGRESS .. ".new", PROGRESS)
  end
end

local function to_workspace(entry)
  local id = entry.workspace
  return (id:match("^%d+$") or id:match("^special:")) and id or "name:" .. id
end

local function next_of(class)
  for _, entry in ipairs(coming) do
    if entry.state == "waiting" and entry.class == class then
      return entry
    end
  end
end

-- Windows of one app open one after another, so the rule goes from one place to the
-- next. After the wait a window someone opens is their own, and only gets a place
-- if it turns out to be one of these.
local function follow(class)
  local entry = state == "opening" and next_of(class)
  local rule = rules[class]
  if not entry then
    if rule and rule.on then
      hl.window_rule({ name = rule.name, enabled = false })
      rule.on = false
    end
    return
  end
  if not rule then
    rule_count = rule_count + 1
    rule = { name = RULE .. rule_count }
    rules[class] = rule
  end
  rule.on = true
  hl.window_rule({
    name = rule.name,
    enabled = true,
    match = { initial_class = "^" .. class:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?{}|\\]", "\\%0") .. "$" },
    workspace = to_workspace(entry) .. " silent",
    no_initial_focus = true,
  })
end

-- The number anarchy-session started a window's app with.
local function launch_of(window)
  local file = io.open("/proc/" .. (window.pid or 0) .. "/environ", "r")
  local text = file and file:read("a")
  if file then
    file:close()
  end
  return text and text:match("ANARCHY_SESSION_LAUNCH=(%d+)")
end

local function entry_for(window)
  local class, launch = session.class_of(window), launch_of(window)
  local fallback
  for _, entry in ipairs(coming) do
    if entry.state == "waiting" then
      if launch and entry.launch == launch and (entry.class == class or not next_of(class)) then
        return entry
      end
      if entry.class == class then
        fallback = fallback or entry
      end
    end
  end
  return state == "opening" and fallback or nil
end

local function put_floating(entry, window)
  local monitor = window.workspace and window.workspace.monitor or window.monitor
  local x, y, w, h = tonumber(entry.x), tonumber(entry.y), tonumber(entry.w), tonumber(entry.h)
  if not monitor or not (x and y and w and h) then
    return
  end
  local at = "address:" .. window.address
  if not window.floating then
    hl.dispatch(hl.dsp.window.float({ action = "on", window = at }))
  end
  -- A Canvas has no edges to stay within.
  if entry.on == "canvas" then
    local was, now = desks[entry.workspace] or {}, session.desk(entry.workspace)
    hl.dispatch(hl.dsp.window.resize({ x = w, y = h, relative = false, window = at }))
    hl.dispatch(hl.dsp.window.move({
      x = x + (tonumber(was.x) or 0) + now.x, y = y + (tonumber(was.y) or 0) + now.y, relative = false, window = at,
    }))
    return
  end
  -- A smaller screen than last time still shows all of it.
  local turned = (monitor.transform or 0) % 2 == 1
  local width = (turned and monitor.height or monitor.width) / monitor.scale
  local height = (turned and monitor.width or monitor.height) / monitor.scale
  w, h = math.min(w, width), math.min(h, height)
  hl.dispatch(hl.dsp.window.resize({ x = w, y = h, relative = false, window = at }))
  hl.dispatch(hl.dsp.window.move({
    x = monitor.x + math.max(0, math.min(x, width - w)), y = monitor.y + math.max(0, math.min(y, height - h)),
    relative = false, window = at,
  }))
  if entry.pinned then
    hl.dispatch(hl.dsp.window.pin({ action = "on", window = at }))
  end
end

local function put_group(members)
  local first = members[1]
  hl.dispatch(hl.dsp.group.toggle({ window = "address:" .. first.window }))
  local window = hl.get_window("address:" .. first.window)
  local group = window and window.group
  for index = 2, #members do
    local other = group and hl.get_window("address:" .. members[index].window)
    if other then
      group:add(other)
    end
  end
end

local function lies_tiled(window, id)
  return window.workspace and window.workspace.id == id and not window.floating and (window.fullscreen or 0) == 0
end

local function scrolls_down(id)
  return o.scrolling and o.scrolling.way(id) == "down" or false
end

-- What follows whatever is focused goes last.
local function view_back(id)
  local workspace = hl.get_workspace(id)
  local there, used = {}, nil
  for _, entry in ipairs(coming) do
    local window = entry.window and hl.get_window("address:" .. entry.window)
    local x, y = tonumber(entry.x), tonumber(entry.y)
    if window and not used and window.workspace and workspace and window.workspace.id == workspace.id then
      used = window
      hl.dispatch(hl.dsp.focus({ window = "address:" .. used.address }))
    end
    if workspace and window and x and y and not entry.fullscreen and not entry.group and lies_tiled(window, workspace.id) then
      table.insert(there, { window = window.address, x = x + workspace.monitor.x, y = y + workspace.monitor.y })
    end
  end
  if #there > 0 then
    tiles.view_back(workspace, there, scrolls_down(id))
  end
end

local function put_tiled(id)
  local workspace = hl.get_workspace(id)
  if not workspace then
    return
  end
  local boxes, groups, known = {}, {}, {}
  for _, entry in ipairs(coming) do
    local window = entry.window and hl.get_window("address:" .. entry.window)
    if window and lies_tiled(window, workspace.id) then
      known[window.address] = true
      if entry.group and groups[entry.group] then
        table.insert(groups[entry.group], entry)
      else
        if entry.group then
          groups[entry.group] = { entry }
        end
        local monitor = workspace.monitor
        local x, y, w, h = tonumber(entry.x), tonumber(entry.y), tonumber(entry.w), tonumber(entry.h)
        if x and y and w and h and not entry.fullscreen then
          table.insert(boxes, { window = window.address, x = x + monitor.x, y = y + monitor.y, w = w, h = h })
        end
      end
    end
  end
  for _, members in pairs(groups) do
    table.sort(members, function(a, b) return (tonumber(a.tab) or 0) < (tonumber(b.tab) or 0) end)
    if #members > 1 then
      put_group(members)
    end
  end
  -- Something else among them has a place of its own.
  for _, window in ipairs(hl.get_workspace_windows(id)) do
    if not window.floating and not known[window.address] then
      return
    end
  end
  local monitor = workspace.monitor
  local turned = (monitor.transform or 0) % 2 == 1
  local function gap_of(name)
    local gap = hl.get_config("general." .. name)
    return type(gap) == "table" and (gap.left or gap[1]) or tonumber(gap) or 0
  end
  local outer = 2 * gap_of("gaps_out")
  local reserved = type(monitor.reserved) == "table" and monitor.reserved or {}
  tiles.put_back(workspace, boxes, {
    w = (turned and monitor.height or monitor.width) / monitor.scale - (reserved.left or 0) - (reserved.right or 0) - outer,
    h = (turned and monitor.width or monitor.height) / monitor.scale - (reserved.top or 0) - (reserved.bottom or 0) - outer,
    gap = 2 * (gap_of("gaps_in") + gap_of("border_size")),
  }, scrolls_down(id))
end

-- With everything there, the last touches, which would only be undone by a window
-- that opens after them.
local function put_right()
  local animated, warps = hl.get_config("animations.enabled"), hl.get_config("cursor.no_warps")
  hl.config({ animations = { enabled = false }, cursor = { no_warps = true } })
  local seen = {}
  for _, entry in ipairs(coming) do
    if entry.window and entry.workspace:match("^%d+$") and not seen[entry.workspace] then
      seen[entry.workspace] = true
      hl.dispatch(hl.dsp.focus({ workspace = entry.workspace }))
      put_tiled(entry.workspace)
    end
  end
  for _, entry in ipairs(coming) do
    if entry.window and entry.fullscreen then
      hl.dispatch(hl.dsp.window.fullscreen({
        mode = entry.fullscreen == "1" and "maximized" or "fullscreen", action = "set", window = "address:" .. entry.window,
      }))
    end
  end
  -- One after another as they were last used: Alt + Tab goes by it, and a Deck, an
  -- Atlas and the windows that float over each other do too.
  for index = #coming, 1, -1 do
    local window = coming[index].window and hl.get_window("address:" .. coming[index].window)
    if window and window.workspace and not window.workspace.special then
      hl.dispatch(hl.dsp.focus({ window = "address:" .. window.address }))
      if window.floating then
        hl.dispatch(hl.dsp.window.bring_to_top())
      end
    end
  end
  for id in pairs(seen) do
    local workspace = hl.get_workspace(id)
    if workspace and (workspace.tiled_layout == "scrolling" or workspace.tiled_layout == "lua:deck") then
      hl.dispatch(hl.dsp.focus({ workspace = id }))
      view_back(id)
    end
  end
  local focused
  for _, monitor in ipairs(monitors) do
    if hl.get_monitor(monitor.name) and monitor.workspace then
      hl.dispatch(hl.dsp.focus({ monitor = monitor.name }))
      hl.dispatch(hl.dsp.focus({ workspace = to_workspace(monitor) }))
      focused = monitor.focused and monitor or focused
    end
  end
  if focused then
    hl.dispatch(hl.dsp.focus({ monitor = focused.name }))
  end
  -- The one used last, if it is on show.
  local shown = hl.get_active_workspace()
  for _, entry in ipairs(coming) do
    local window = entry.window and hl.get_window("address:" .. entry.window)
    if window and shown and window.workspace and window.workspace.id == shown.id then
      hl.dispatch(hl.dsp.focus({ window = "address:" .. window.address }))
      break
    end
  end
  hl.config({ animations = { enabled = animated }, cursor = { no_warps = warps } })
end

-- Either all are back, or the user would rather not wait. What is late still goes to
-- its place.
local function finish()
  if state ~= "opening" then
    return
  end
  state = "done"
  for class in pairs(rules) do
    follow(class)
  end
  if #coming > 0 then
    -- Whatever goes wrong in there, the desktop is not to stay covered.
    local done, problem = pcall(put_right)
    if not done then
      hl.exec_cmd("logger -t anarchy-session 'putting windows back: " .. tostring(problem):gsub("'", "") .. "'")
    end
  end
  session.reopening(false)
  tell()
  if helper then
    hl.exec_cmd("kill -USR1 " .. helper)
    helper = nil
  end
end

local function check()
  tell()
  for _, entry in ipairs(coming) do
    if entry.state == "waiting" and not entry.quiet then
      return
    end
  end
  hl.timer(function()
    for _, entry in ipairs(coming) do
      if entry.state == "waiting" and not entry.quiet then
        return
      end
    end
    finish()
  end, { type = "oneshot", timeout = SETTLE_MS })
end

local function arrived(entry, window)
  entry.state, entry.window = "open", window.address
  session.claim(window, entry)
  follow(entry.class)
  local opened = entry.launch
  entry.last = true
  for _, other in ipairs(coming) do
    if other ~= entry and other.launch == opened then
      other.last = nil
    end
  end
  hl.timer(function()
    if not entry.last then
      return
    end
    for _, other in ipairs(coming) do
      if other.launch == opened and other.state == "waiting" then
        other.state = "missing"
        follow(other.class)
      end
    end
    if state == "opening" then
      check()
    end
  end, { type = "oneshot", timeout = ANOTHER_MS })
end

local function opened(window)
  local entry
  for _, other in ipairs(coming) do
    entry = other.window == window.address and other or entry
  end
  if not entry then
    return
  end
  local at = "address:" .. window.address
  if window.workspace and entry.workspace ~= session.id_of(window.workspace) then
    hl.dispatch(hl.dsp.window.move({ workspace = to_workspace(entry), follow = false, window = at }))
  end
  -- Once the floating mode has had its say (workspace-modes.lua).
  hl.timer(function()
    local now = hl.get_window(at)
    if now and entry.floating then
      put_floating(entry, now)
    end
    if state == "opening" then
      check()
    end
  end, { type = "oneshot", timeout = 2 })
end

-- Several windows of one app are told apart by what they show, once they show it.
local function titled(window)
  if state ~= "opening" or not window or not window.workspace then
    return
  end
  local mine, theirs
  for _, entry in ipairs(coming) do
    if entry.window == window.address then
      mine = entry
    elseif entry.class == session.class_of(window) and entry.window and entry.title == window.title then
      theirs = entry
    end
  end
  if not mine or not theirs or mine.title == window.title or mine.workspace == theirs.workspace then
    return
  end
  local other = hl.get_window("address:" .. theirs.window)
  if other and other.title ~= theirs.title then
    mine.window, theirs.window = theirs.window, mine.window
    hl.dispatch(hl.dsp.window.move({ workspace = to_workspace(theirs), follow = false, window = "address:" .. theirs.window }))
    hl.dispatch(hl.dsp.window.move({ workspace = to_workspace(mine), follow = false, window = "address:" .. mine.window }))
  end
end

-- From anarchy-session: what is about to be started. `path` has a session, with the
-- number, name and icon of the app of every window.
function M.expect(path, pid)
  local plan = session.read(path)
  if state ~= "opening" then
    at_login = false
  end
  state, helper, coming, monitors, desks = "opening", pid, plan.window or {}, plan.monitor or {}, {}
  for _, desk in ipairs(plan.desk or {}) do
    desks[desk.workspace] = desk
  end
  table.sort(coming, function(a, b) return (tonumber(a.order) or 0) < (tonumber(b.order) or 0) end)
  session.expect(coming)
  for _, entry in ipairs(coming) do
    entry.state = "waiting"
  end
  for _, entry in ipairs(coming) do
    follow(entry.class)
  end
  check()
end

-- An app that closed, or never started.
function M.gone(launch)
  for _, entry in ipairs(coming) do
    if entry.launch == tostring(launch) and entry.state == "waiting" then
      entry.state = "failed"
      follow(entry.class)
    end
  end
  if state == "opening" then
    check()
  end
end

-- Whether an app that ended never had a window.
function M.failed(launch)
  for _, entry in ipairs(coming) do
    if entry.launch == tostring(launch) and entry.state ~= "failed" then
      return false
    end
  end
  return true
end

-- From the startup cover.
function M.skip()
  finish()
end

-- anarchy-session has ended, whatever came of it.
function M.ended()
  helper = nil
  finish()
end

local function choice()
  local file = io.open(CHOICE, "r")
  local text = file and file:read("l")
  if file then
    file:close()
  end
  return text == "never" and "never" or text == "ask" and "ask" or "always"
end

local function start()
  state = "opening"
  tell()
  session.reopening(true)
  hl.exec_cmd("anarchy-session open --login; hyprctl eval 'o.session.ended()'")
end

-- The answer to whether to open the last session, from the startup cover.
function M.answer(yes)
  if state ~= "ask" then
    return
  end
  if yes then
    start()
  else
    state = "done"
    tell()
  end
end

-- Before the shell starts, so its startup cover knows there is something to wait for.
function M.login()
  local last, tries = session.last()
  local chosen = choice()
  at_login = true
  if not last.window or chosen == "never" or os.getenv("ANARCHY_TINY") == "1" then
    state = "none"
  elseif tries >= TRIES then
    -- Twice in a row it was not finished: whatever it is, the desktop comes first.
    state = "given up"
    session.reopening(false)
  elseif chosen == "ask" then
    state = "ask"
  else
    start()
    return
  end
  tell()
end

function M.set_up()
  hl.on("window.open_early", function(window)
    if #coming > 0 and window then
      local entry = entry_for(window)
      if entry then
        arrived(entry, window)
      end
    end
  end)
  hl.on("window.open", opened)
  hl.on("window.title", titled)
  -- A window that shows for a moment before the real one, as while an app starts.
  hl.on("window.close", function(window)
    for _, entry in ipairs(coming) do
      if entry.window == window.address then
        entry.window = nil
        if state == "opening" then
          entry.state = "waiting"
          follow(entry.class)
          check()
        end
      end
    end
  end)
end

return M
