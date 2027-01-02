-- Has the apps of a session back where they were, out of sight.
--
-- reynard-session starts the apps, and gives each a number that its windows are
-- known by. This sends them to their workspaces as they open and puts them in
-- their places, and says how far it is in a file, which the startup cover of the
-- shell shows (shell/services/BackgroundIntro.qml).

local paths = require("default.hypr.paths")
local session = require("default.hypr.session")
local tiles = require("default.hypr.tiles")

local M = {}

o = o or {}
o.session = M

local RUNTIME = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local PROGRESS = RUNTIME .. "/reynard-session.json"
local SESSION = os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""
-- What reynard-session is about to start, with what came to nothing added.
local PLAN = RUNTIME .. "/reynard-session-plan"
local CHOICE = paths.config_home .. "/reynard/defaults/session"
-- The saved session to open instead of the last one, and that the next login opens none.
local PICKED = CHOICE .. "-name"
local FRESH = CHOICE .. "-fresh"
local SAVED = paths.state_home .. "/reynard/sessions/saved/"
local RULE = "reynard-reopen-"
-- An app that had several windows may well open fewer. How long after one another
-- is waited for.
local ANOTHER_MS = 2500
-- How long the last window has to settle in.
local SETTLE_MS = 200
-- How much of a window has to be on a screen for it to be taken hold of.
local REACH = 40
-- An app that starts with every session may have no window, as one that sits in the
-- tray. How long it is waited for.
local BRIEF_MS = 5000
-- How long after the user went ahead a late window still goes to its place.
local LATE_MS = 120000
-- How long windows wait for the startup cover before they show without it.
local COVER_MS = 5000
-- How long a window has to show what it showed before, when others could be it.
local TITLE_MS = 2000
-- The keys of the startup cover. Everything else typed there goes nowhere.
local SUBMAPS = { opening = "reynard-startup", ask = "reynard-startup-ask" }
-- How many logins in a row may end halfway before the next one opens nothing.
local TRIES = 2

-- Each window that is to come back, in the order they were used.
local coming = {}
local monitors = {}
-- By workspace: how far the desk of a Canvas had moved.
local desks = {}
-- By class: the rule that sends its next window to its workspace.
local rules, rule_count = {}, 0
local state, helper, plan = nil, nil, {}
-- While it asks: the apps in the order they show, by the number of their start, which of
-- them the user leaves out, and the one the keys are on.
local asked, left, at = {}, {}, 0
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
        app = { name = entry.name or entry.class, icon = entry.icon or "", state = "open", launch = entry.launch }
        by_launch[entry.launch] = app
        table.insert(apps, app)
      end
      if entry.state == "waiting" and not entry.excused then
        app.state = "waiting"
      elseif entry.state == "failed" and app.state == "open" then
        app.state = "failed"
      end
    end
  end
  local list = {}
  asked = {}
  for _, app in ipairs(apps) do
    table.insert(asked, app.launch)
    table.insert(list, string.format('{"name":%s,"icon":%s,"state":%s,"launch":%d,"left":%s}', quoted(app.name), quoted(app.icon), quoted(app.state), tonumber(app.launch) or 0,
      tostring(left[app.launch] == true)))
  end
  local workspaces, count, late = {}, 0, false
  for _, entry in ipairs(coming) do
    late = late or entry.state == "waiting"
    if entry.workspace and not workspaces[entry.workspace] and not left[entry.launch or ""] then
      workspaces[entry.workspace] = true
      count = count + 1
    end
  end
  local file = io.open(PROGRESS .. ".new", "w")
  if file then
    file:write(string.format('{"state":%s,"of":%s,"late":%s,"login":%s,"saved":%d,"workspaces":%d,"at":%d,"apps":[%s]}\n', quoted(state), quoted(SESSION), tostring(late), tostring(at_login),
      tonumber(plan.saved) or 0, count, at, table.concat(list, ",")))
    file:close()
    os.rename(PROGRESS .. ".new", PROGRESS)
  end
end

local free

-- The cover has the keys as long as it waits for the apps. The windows behind it get
-- the focus as they are put in order, so it can't be the shell that has them.
local function hold_keys()
  for of, name in pairs(SUBMAPS) do
    free = free or {}
    if not free[of] then
      free[of] = true
      hl.define_submap(name, function()
        for _, key in ipairs(of == "opening" and { "space", "Return", "KP_Enter" } or { "Return", "KP_Enter" }) do
          hl.bind(key, function()
            if of == "opening" then
              M.skip()
            else
              M.answer(true)
            end
          end, { ignore_mods = true })
        end
        if of == "ask" then
          hl.bind("Escape", function()
            M.answer(false)
          end, { ignore_mods = true })
          for key, by in pairs({ Left = -1, Right = 1, Up = -1, Down = 1, Tab = 1 }) do
            hl.bind(key, function()
              M.step(by)
            end, { ignore_mods = true, repeating = true })
          end
          hl.bind("space", function()
            M.pick()
          end, { ignore_mods = true })
        end
        hl.bind("catchall", function() end, { ignore_mods = true })
      end)
    end
  end
  hl.dispatch(hl.dsp.submap(SUBMAPS[state]))
end

local function free_keys()
  local held = hl.get_current_submap()
  if held == SUBMAPS.opening or held == SUBMAPS.ask then
    hl.dispatch(hl.dsp.submap("reset"))
  end
end

local function to_workspace(entry)
  local id = entry.workspace
  return (id:match("^%d+$") or id:match("^special:")) and id or "name:" .. id
end

-- A workspace opens on the monitor that has the focus. One that has only windows that
-- came back goes to the monitor it was on, if that is there.
local function to_monitor(entry)
  local workspace = entry.workspace and entry.workspace:match("^%d+$") and hl.get_workspace(entry.workspace)
  if not workspace or not workspace.monitor or not entry.monitor or workspace.monitor.name == entry.monitor or not hl.get_monitor(entry.monitor) then
    return
  end
  local back = {}
  for _, other in ipairs(coming) do
    back[other.window or ""] = true
  end
  for _, window in ipairs(hl.get_windows()) do
    if window.workspace and window.workspace.id == workspace.id and not back[window.address] then
      return
    end
  end
  hl.dispatch(hl.dsp.workspace.move({ workspace = entry.workspace, monitor = entry.monitor }))
end

local function next_of(class)
  for _, entry in ipairs(coming) do
    if entry.state == "waiting" and entry.workspace and entry.class == class then
      return entry
    end
  end
end

-- Windows of one app open one after another, so the rule goes from one place to the
-- next.
local function follow(class)
  local entry = next_of(class)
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

-- The number reynard-session started a window's app with.
local function launch_of(window)
  local file = io.open("/proc/" .. (window.pid or 0) .. "/environ", "r")
  local text = file and file:read("a")
  if file then
    file:close()
  end
  return text and text:match("REYNARD_SESSION_LAUNCH=(%d+)")
end

-- The start whose window is next, of those that one process opens all the windows of.
local turn

function M.turn(launch)
  turn = tostring(launch)
end

-- Several windows of one start are told apart by what they show.
local function entry_for(window)
  local class, launch = session.class_of(window), launch_of(window)
  local started, fallback, best, better
  for _, entry in ipairs(coming) do
    if entry.state == "waiting" then
      local same = entry.class == class
      if launch and entry.launch == launch and (same or not next_of(class)) then
        local alike = session.alike(entry, window.title)
        if not best or alike > best then
          started, best = entry, alike
        end
      end
      if same and entry.launch == turn then
        started = started or entry
      elseif same then
        local alike = session.alike(entry, window.title)
        if not better or alike > better then
          fallback, better = entry, alike
        end
      end
    end
  end
  return started or state == "opening" and fallback or nil
end

-- With nothing on its way any more, reynard-session can tell of what failed.
local function settle()
  if state == "done" then
    tell()
  end
  for _, entry in ipairs(coming) do
    if entry.state == "waiting" and not entry.excused then
      return
    end
  end
  if helper then
    hl.exec_cmd("kill -USR1 " .. helper)
    helper = nil
  end
end

-- How much larger a monitor is than the one a window was on, which may not be there
-- any more.
local function grown(entry, monitor)
  for _, was in ipairs(monitors) do
    local w, h = tonumber(was.w), tonumber(was.h)
    if (was.measured or was.name) == (entry.measured or entry.monitor) and w and h and w > 0 and h > 0 then
      local turned = (monitor.transform or 0) % 2 == 1
      return (turned and monitor.height or monitor.width) / monitor.scale / w, (turned and monitor.width or monitor.height) / monitor.scale / h
    end
  end
  return 1, 1
end

local function put_floating(entry, window)
  local monitor = window.workspace and window.workspace.monitor or window.monitor
  local x, y, w, h = tonumber(entry.x), tonumber(entry.y), tonumber(entry.w), tonumber(entry.h)
  if not monitor or not (x and y and w and h) then
    return
  end
  local at = "address:" .. window.address
  entry.floated = true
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
  -- One left partly over an edge goes back there. A smaller screen than last time, or
  -- one it was out of reach on, shows all of it.
  local turned = (monitor.transform or 0) % 2 == 1
  local width = (turned and monitor.height or monitor.width) / monitor.scale
  local height = (turned and monitor.width or monitor.height) / monitor.scale
  local across, down = grown(entry, monitor)
  local reaches = across > 0.99 and down > 0.99 and x + w >= REACH and x <= width - REACH and y + h >= REACH and y <= height - REACH
  if not reaches then
    w, h = math.min(w, width), math.min(h, height)
    x, y = math.max(0, math.min(x, width - w)), math.max(0, math.min(y, height - h))
  end
  hl.dispatch(hl.dsp.window.resize({ x = w, y = h, relative = false, window = at }))
  hl.dispatch(hl.dsp.window.move({
    x = monitor.x + x, y = monitor.y + y, relative = false, window = at,
  }))
  -- One that is not late is pinned once everything is in its place (put_right).
  if entry.pinned and state == "done" then
    hl.dispatch(hl.dsp.window.pin({ action = "on", window = at }))
  end
end

local function put_group(members)
  local first = members[1]
  -- One that is still there is taken apart first, as a tab can only be added at its end.
  for _, member in ipairs(members) do
    local there = member.here and hl.get_window("address:" .. member.window)
    if there and there.group then
      hl.dispatch(hl.dsp.group.toggle({ window = "address:" .. member.window }))
    end
  end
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
  local first = coming[1]
  if workspace.tiled_layout == "lua:atlas" and first and first.reopened and first.workspace == id then
    require("default.hypr.atlas").put_back(id, coming, first.window)
  end
  local full
  local boxes, groups = {}, {}
  for _, entry in ipairs(coming) do
    local window = entry.window and hl.get_window("address:" .. entry.window)
    if window and lies_tiled(window, workspace.id) then
      if entry.group and groups[entry.group] then
        table.insert(groups[entry.group], entry)
      else
        if entry.group then
          groups[entry.group] = { entry }
        end
        local monitor = workspace.monitor
        local x, y, w, h = tonumber(entry.x), tonumber(entry.y), tonumber(entry.w), tonumber(entry.h)
        if entry.fullscreen then
          full = window.address
        elseif x and y and w and h then
          local across, down = grown(entry, monitor)
          table.insert(boxes, { window = window.address, x = x * across + monitor.x, y = y * down + monitor.y, w = w * across, h = h * down, grouped = entry.group ~= nil })
        end
      end
    end
  end
  for _, members in pairs(groups) do
    table.sort(members, function(a, b) return (tonumber(a.tab) or 0) < (tonumber(b.tab) or 0) end)
    local alone = true
    for _, entry in ipairs(coming) do
      alone = alone and (entry == members[1] or entry.group ~= members[1].group)
    end
    if #members > 1 or alone then
      put_group(members)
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
  local area = {
    x = monitor.x + (reserved.left or 0) + outer / 2,
    y = monitor.y + (reserved.top or 0) + outer / 2,
    w = (turned and monitor.height or monitor.width) / monitor.scale - (reserved.left or 0) - (reserved.right or 0) - outer,
    h = (turned and monitor.width or monitor.height) / monitor.scale - (reserved.top or 0) - (reserved.bottom or 0) - outer,
    gap = 2 * (gap_of("gaps_in") + gap_of("border_size")),
  }
  -- What a fullscreen window leaves open is its place.
  local place = full and #boxes > 0 and tiles.hole(workspace, boxes, area)
  if place then
    place.window = full
    table.insert(boxes, place)
  end
  tiles.put_back(workspace, boxes, area, scrolls_down(id))
end

-- With everything there, the last touches, which would only be undone by a window
-- that opens after them.
local function put_right()
  local animated, warps = hl.get_config("animations.enabled"), hl.get_config("cursor.no_warps")
  hl.config({ animations = { enabled = false }, cursor = { no_warps = true } })
  local seen = {}
  for _, entry in ipairs(coming) do
    if entry.window and entry.workspace and entry.workspace:match("^%d+$") and not seen[entry.workspace] then
      seen[entry.workspace] = true
      to_monitor(entry)
      hl.dispatch(hl.dsp.focus({ workspace = entry.workspace }))
      put_tiled(entry.workspace)
    elseif entry.window and entry.workspace and entry.workspace:match("^special:") and not seen[entry.workspace] then
      seen[entry.workspace] = true
      -- One that is hidden has to be out for its windows to be put back.
      local toggle = hl.dsp.workspace.toggle_special((entry.workspace:gsub("^special:", "")))
      hl.dispatch(toggle)
      put_tiled(entry.workspace)
      hl.dispatch(toggle)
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
  -- After that, and focused: a window focused under a fullscreen one takes its place.
  for _, entry in ipairs(coming) do
    if entry.window and entry.fullscreen then
      hl.dispatch(hl.dsp.window.fullscreen({
        mode = entry.fullscreen == "1" and "maximized" or "fullscreen", action = "set", window = "address:" .. entry.window,
      }))
      hl.dispatch(hl.dsp.focus({ window = "address:" .. entry.window }))
    end
  end
  for id in pairs(seen) do
    local workspace = hl.get_workspace(id)
    if workspace and (workspace.tiled_layout == "scrolling" or workspace.tiled_layout == "lua:deck") then
      hl.dispatch(hl.dsp.focus({ workspace = id }))
      view_back(id)
    end
  end
  -- The pointer goes along, or it would take the focus back to where it lies.
  hl.config({ cursor = { no_warps = false } })
  local focused, away
  for _, monitor in ipairs(monitors) do
    if monitor.name and hl.get_monitor(monitor.name) and monitor.workspace then
      hl.dispatch(hl.dsp.focus({ monitor = monitor.name }))
      hl.dispatch(hl.dsp.focus({ workspace = to_workspace(monitor) }))
      focused = monitor.focused and monitor or focused
    elseif monitor.focused and monitor.workspace then
      away = monitor
    end
  end
  if focused then
    hl.dispatch(hl.dsp.focus({ monitor = focused.name }))
  elseif away then
    -- The monitor used last is not there: what was on it shows on one that is.
    hl.dispatch(hl.dsp.focus({ workspace = to_workspace(away) }))
  end
  -- A pinned window goes with what its monitor shows, so that comes first. Until then a
  -- Canvas has moved it along with the rest.
  for _, entry in ipairs(coming) do
    local window = entry.window and entry.pinned and hl.get_window("address:" .. entry.window)
    if window then
      put_floating(entry, window)
      hl.dispatch(hl.dsp.window.pin({ action = "on", window = "address:" .. entry.window }))
    end
  end
  -- The one used last, if it is on show.
  local shown = hl.get_active_workspace()
  for _, entry in ipairs(coming) do
    local window = entry.window and hl.get_window("address:" .. entry.window)
    if window and shown and window.workspace and window.workspace.id == shown.id and (not shown.has_fullscreen or window.floating or (window.fullscreen or 0) > 0) then
      hl.dispatch(hl.dsp.focus({ window = "address:" .. window.address }))
      -- One behind others in its zone can't be focused until those are laid out.
      hl.timer(function()
        local now, on = hl.get_active_window(), hl.get_active_workspace()
        if on and on.id == shown.id and (not now or now.address ~= entry.window) and hl.get_window("address:" .. entry.window) then
          hl.dispatch(hl.dsp.focus({ window = "address:" .. entry.window }))
        end
      end, { type = "oneshot", timeout = SETTLE_MS })
      break
    end
  end
  local first = coming[1]
  if first and first.reopened and first.window and first.workspace:match("^special:") then
    -- It was asked for, so it is not put back out of sight.
    local monitor = hl.get_active_monitor()
    local shows = monitor and monitor.active_special_workspace
    if not shows or shows.name ~= first.workspace then
      hl.dispatch(hl.dsp.workspace.toggle_special((first.workspace:gsub("^special:", ""))))
    end
    hl.dispatch(hl.dsp.focus({ window = "address:" .. first.window }))
  end
  hl.config({ animations = { enabled = animated }, cursor = { no_warps = warps } })
  -- Its view went along with every window that had the focus on the way.
  hl.timer(function()
    local back = {}
    for _, entry in ipairs(coming) do
      if entry.on == "canvas" and entry.window and not back[entry.workspace] then
        back[entry.workspace] = true
        require("default.hypr.canvas").look_back(entry.workspace, tonumber(entry.desk_x), tonumber(entry.desk_y))
      end
    end
  end, { type = "oneshot", timeout = SETTLE_MS })
end

-- An app opened by hand after a while is not one that is late.
local function give_up_late()
  hl.timer(function()
    if state ~= "done" then
      return
    end
    for _, entry in ipairs(coming) do
      if entry.state == "waiting" then
        entry.state = "missing"
        follow(entry.class)
      end
    end
    if o.workspaces then
      o.workspaces.arrived()
    end
    settle()
  end, { type = "oneshot", timeout = LATE_MS })
end

-- Either all are back, or the user would rather not wait. What is late still goes to
-- its place.
local function finish()
  if state ~= "opening" then
    return
  end
  state = "done"
  free_keys()
  if #coming > 0 then
    -- Whatever goes wrong in there, the desktop is not to stay covered.
    local done, problem = pcall(put_right)
    if not done then
      hl.exec_cmd("logger -t reynard-session 'putting windows back: " .. tostring(problem):gsub("'", "") .. "'")
    end
  end
  session.reopening(false)
  settle()
  give_up_late()
end

local function is_all_there()
  for _, entry in ipairs(coming) do
    if entry.state == "waiting" and not entry.quiet and not entry.excused or entry.unsure then
      return false
    end
  end
  return true
end

local function check()
  if state ~= "opening" then
    settle()
    return
  end
  tell()
  if is_all_there() then
    hl.timer(function()
      if is_all_there() then
        finish()
      end
    end, { type = "oneshot", timeout = SETTLE_MS })
  end
end

local function shares_start(entry)
  for _, other in ipairs(coming) do
    if other ~= entry and other.launch == entry.launch and other.shows ~= entry.shows then
      return true
    end
  end
  return false
end

local function arrived(entry, window)
  entry.state, entry.window = "open", window.address
  if entry.address then
    session.claim(window, entry)
  end
  follow(entry.class)
  local opened = entry.launch
  entry.last = true
  for _, other in ipairs(coming) do
    if other ~= entry and other.launch == opened then
      other.last = nil
    end
  end
  -- Until it shows what one of them showed, or has had the time to.
  if entry.shows ~= session.mark(window.title) and shares_start(entry) then
    entry.unsure = true
    hl.timer(function()
      if entry.unsure then
        entry.unsure = nil
        check()
      end
    end, { type = "oneshot", timeout = TITLE_MS })
  end
  -- Another session can have begun by then, whose starts have the same numbers.
  local of = coming
  hl.timer(function()
    if not entry.last or coming ~= of then
      return
    end
    for _, other in ipairs(coming) do
      if other.launch == opened and other.state == "waiting" then
        other.state = "missing"
        follow(other.class)
      end
    end
    check()
  end, { type = "oneshot", timeout = ANOTHER_MS })
end

local TRADE, NEARLY = 0.3, 0.5

-- One that came up in the place of another trades with it, once they show what they had.
local function titled(window)
  if state ~= "opening" or not window or not window.workspace then
    return
  end
  local shows, mine = session.mark(window.title), nil
  for _, entry in ipairs(coming) do
    if entry.window == window.address then
      mine = entry
    end
  end
  if not mine then
    return
  end
  if mine.shows == shows then
    mine.unsure = nil
    check()
    return
  end
  -- Only for a trade that both are clearly better off with, so they don't go back and
  -- forth.
  local theirs, other
  local gain, now = TRADE, session.alike(mine, window.title)
  for _, entry in ipairs(mine.workspace and coming or {}) do
    if entry ~= mine and entry.class == mine.class and entry.window and entry.workspace then
      local there = hl.get_window("address:" .. entry.window)
      local more = there and session.alike(entry, window.title) + session.alike(mine, there.title) - now - session.alike(entry, there.title) or 0
      if more > gain then
        theirs, other, gain = entry, there, more
      end
    end
  end
  if not theirs then
    if now >= NEARLY then
      mine.unsure = nil
      check()
    end
    return
  end
  mine.window, theirs.window = theirs.window, mine.window
  theirs.unsure = nil
  if session.mark(other.title) == mine.shows then
    mine.unsure = nil
  end
  for _, entry in ipairs(mine.workspace ~= theirs.workspace and { theirs, mine } or {}) do
    hl.dispatch(hl.dsp.window.move({ workspace = to_workspace(entry), follow = false, window = "address:" .. entry.window }))
  end
  for _, entry in ipairs({ theirs, mine }) do
    local now = hl.get_window("address:" .. entry.window)
    if now and entry.floating then
      put_floating(entry, now)
    end
  end
  check()
end

local function opened(window)
  local entry
  for _, other in ipairs(coming) do
    entry = other.window == window.address and other or entry
  end
  local at = "address:" .. window.address
  if not entry then
    -- Someone opened one more of an app that is still late: it is not to be sent off.
    local rule = rules[session.class_of(window)]
    if state == "done" and rule and rule.on then
      hl.dispatch(hl.dsp.window.move({ workspace = session.id_of(hl.get_active_workspace()), follow = false, window = at }))
      hl.dispatch(hl.dsp.focus({ window = at }))
    end
    return
  end
  if window.workspace and entry.workspace and entry.workspace ~= session.id_of(window.workspace) then
    hl.dispatch(hl.dsp.window.move({ workspace = to_workspace(entry), follow = false, window = at }))
  end
  to_monitor(entry)
  -- Once the floating mode has had its say (workspace-modes.lua).
  hl.timer(function()
    local now = hl.get_window(at)
    if now and entry.floating then
      put_floating(entry, now)
    elseif now and now.floating then
      -- It opened over a floating workspace, on its way to a tiled one.
      hl.dispatch(hl.dsp.window.float({ action = "off", window = at }))
    end
    if now then
      titled(now)
    end
    check()
  end, { type = "oneshot", timeout = 2 })
end

local function running(pid)
  if not pid then
    return false
  end
  -- One that was killed starts nothing any more, and must not keep the next from it.
  local file = io.open("/proc/" .. pid .. "/cmdline", "r")
  local runs = file and file:read("a") or ""
  if file then
    file:close()
  end
  -- The command wrapper execs Spoor, so only its name remains in argv[0].
  local command = (runs:match("^[^%z]+") or ""):match("[^/]+$")
  return command == "spoor" or runs:find("reynard-session", 1, true) ~= nil
end

-- Whether a session is still opening, so that another isn't opened on top of it.
function M.busy()
  return state == "opening" and running(helper)
end

local function read_plan(path, placed)
  local lines = session.read(path)
  if placed and o.workspaces then
    o.workspaces.translate(lines)
  end
  plan = lines.plan and lines.plan[1] or {}
  -- One that only waits for something late has nothing to wait for any more.
  if helper and helper ~= tonumber(plan.helper) then
    hl.exec_cmd("kill -TERM " .. helper)
  end
  helper, coming, monitors, desks = tonumber(plan.helper), lines.window or {}, lines.monitor or {}, {}
  for _, desk in ipairs(lines.desk or {}) do
    desks[desk.workspace] = desk
  end
  table.sort(coming, function(a, b) return (tonumber(a.order) or 0) < (tonumber(b.order) or 0) end)
  return lines
end

local function take_plan()
  local lines = read_plan(PLAN, true)
  local awaited = {}
  for _, entry in ipairs(coming) do
    if not entry.here then
      table.insert(awaited, entry)
    end
  end
  session.expect(awaited)
  local gone = {}
  for _, app in ipairs(lines.gone or {}) do
    gone[app.launch] = true
  end
  for _, entry in ipairs(coming) do
    entry.state = gone[entry.launch or ""] and "failed" or "waiting"
    if entry.here then
      -- Already open, and only there so that the one that comes back finds its place.
      entry.state, entry.window = "open", hl.get_window("address:" .. entry.here) and entry.here or nil
    end
  end
  for _, entry in ipairs(coming) do
    follow(entry.class)
  end
end

-- From reynard-session: what is about to be started. The plan is a session, with the
-- number, name and icon of the app of every window.
function M.expect()
  if state ~= "opening" then
    at_login = false
  end
  state = "opening"
  take_plan()
  local of = coming
  hl.timer(function()
    if coming ~= of then
      return
    end
    for _, entry in ipairs(coming) do
      entry.excused = entry.brief and entry.state == "waiting" or nil
    end
    check()
  end, { type = "oneshot", timeout = BRIEF_MS })
  check()
end

-- From reynard-session as well: what there is to ask about.
function M.asked()
  if state == "ask" then
    read_plan(PLAN)
    tell()
  end
end

-- An app that closed, or never started.
function M.gone(launch)
  local file = io.open(PLAN, "a")
  if file then
    file:write("gone\tlaunch=" .. launch .. "\n")
    file:close()
  end
  for _, entry in ipairs(coming) do
    if entry.launch == tostring(launch) and entry.state == "waiting" then
      entry.state = "failed"
      follow(entry.class)
    end
  end
  check()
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

-- Whether an app that ended is still to have a window.
function M.waits(launch)
  for _, entry in ipairs(coming) do
    if entry.launch == tostring(launch) and entry.state == "waiting" then
      return true
    end
  end
  return false
end

-- From the startup cover.
function M.skip()
  finish()
end

-- reynard-session has ended, whatever came of it.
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
  return (text == "never" or text == "ask" or text == "offer") and text or "always"
end

-- `fresh` is without the last session: only what starts with every one.
-- An app can be faster than the shell. Its window stays unseen until the startup cover
-- is over it, so nothing shows up on a bare desktop.
local UNSEEN = "reynard-startup-unseen"
local unseen = false

local function show_windows()
  if unseen then
    unseen = false
    hl.window_rule({ name = UNSEEN, enabled = false })
  end
end

local function is_cover(layer)
  return layer and layer.namespace == "reynard-background" and layer.layer == 3
end

local function hide_windows()
  for _, layer in ipairs(hl.get_layers()) do
    if is_cover(layer) then
      return
    end
  end
  unseen = true
  hl.window_rule({ name = UNSEEN, match = { class = ".*" }, opacity = "0 override 0 override 0 override", no_anim = true, enabled = true })
  -- Without a cover, as when the shell doesn't start, they show all the same.
  hl.timer(show_windows, { type = "oneshot", timeout = COVER_MS })
end

local function start(fresh)
  hide_windows()
  state, coming = "opening", {}
  os.remove(PLAN)
  hold_keys()
  tell()
  session.reopening(true)
  local command = "reynard-session open --login" .. (fresh and " --fresh" or "")
  local without = {}
  for launch in pairs(left) do
    table.insert(without, launch)
  end
  if #without > 0 and not fresh then
    command = command .. " --without=" .. table.concat(without, ",")
  end
  for _, name in ipairs(o.starts or {}) do
    if o.starts.taken[name] then
      command = command .. " " .. o.shell_quote(name)
    end
  end
  hl.exec_cmd(command .. "; hyprctl eval 'o.session.ended()'")
end

-- Another app, for the keys.
function M.step(by)
  if state == "ask" and #asked > 0 then
    at = at == 0 and (by > 0 and 1 or #asked) or (at - 1 + by) % #asked + 1
    tell()
  end
end

-- Leaves an app out this time, or takes it back in.
function M.pick(launch)
  launch = launch and tostring(launch) or asked[at]
  if state == "ask" and launch then
    left[launch] = not left[launch] or nil
    tell()
  end
end

-- The answer to whether to open the last session, from the startup cover.
function M.answer(yes)
  if state ~= "ask" then
    return
  end
  state = "answered"
  -- The key that answered would skip the wait as well, if it changed what the keys do
  -- while it is still being handled.
  hl.timer(function()
    start(not yes)
  end, { type = "oneshot", timeout = 1 })
end

-- Before the shell starts, so its startup cover knows there is something to wait for.
function M.login()
  local last, tries = session.last()
  local chosen = choice()
  local tiny = os.getenv("REYNARD_TINY") == "1"
  -- One picked for every login goes before the last one, as long as it is there.
  local picked = io.open(PICKED, "r")
  if picked then
    local name = picked:read("l") or ""
    picked:close()
    local saved = name ~= "" and not name:find("/", 1, true) and session.read(SAVED .. name)
    last = saved and saved.window and saved or last
  end
  if session.saving() == "off" then
    last = {}
  end
  at_login = true
  local fresh = not tiny and os.remove(FRESH)
  if last.window and chosen == "offer" and not tiny and not fresh then
    -- Once the desktop is there to be looked at.
    hl.exec_cmd("sleep 5 && reynard-session offer")
  end
  -- An app comes with a window, a command may well not. Commands start by themselves.
  local taken = {}
  for _, command in ipairs(o.starts or {}) do
    taken[command] = not tiny and command:match("^[%w._-]+%.desktop$") and true or nil
  end
  if o.starts then
    o.starts.taken = taken
  end
  if tiny then
    state = "none"
  elseif fresh then
    start(true)
    return
  elseif last.window and (chosen == "always" or chosen == "ask") and tries >= TRIES then
    -- Twice in a row it was not finished: whatever it is, the desktop comes first.
    hl.exec_cmd("sleep 5 && reynard-session gave-up")
    start(true)
    return
  elseif last.window and chosen == "ask" then
    state = "ask"
    hold_keys()
    hl.exec_cmd("reynard-session ask")
  elseif last.window and chosen == "always" or next(taken) then
    start(chosen ~= "always" or not last.window)
    return
  else
    state = "none"
  end
  tell()
end

-- The config was loaded again in the middle of it.
local function resume()
  local file = io.open(PROGRESS, "r")
  local was = file and file:read("a") or ""
  if file then
    file:close()
  end
  if not was:find('"of":' .. quoted(SESSION), 1, true) then
    was = ""
  end
  local late = was:find('"state":"done"', 1, true) and was:find('"late":true', 1, true)
  -- A named restore can also span a config reload, without a login in progress.
  local opening = was:find('"state":"opening"', 1, true)
  local reopening = session.is_reopening()
  if opening and not reopening then
    -- A killed helper can leave its progress and plan behind.
    local plans = session.read(PLAN).plan
    opening = plans and plans[1] and running(tonumber(plans[1].helper))
  end
  if reopening or opening or late then
    state, at_login = late and "done" or "opening", was:find('"login":true', 1, true) ~= nil
    if at_login and not late then
      hold_keys()
      hide_windows()
    end
    -- Without a plan yet, reynard-session comes with it any moment.
    local planned = io.open(PLAN, "r")
    if not planned then
      return
    end
    planned:close()
    if late then
      take_plan()
      give_up_late()
    else
      M.expect()
    end
    for _, window in ipairs(hl.get_windows()) do
      local entry = window.mapped and entry_for(window)
      if entry then
        entry.state, entry.window = "open", window.address
        if entry.address then
          session.claim(window, entry)
        end
        follow(entry.class)
      end
    end
    check()
  elseif was:find('"state":"ask"', 1, true) and #hl.get_windows() == 0 then
    state, at_login = "ask", true
    hold_keys()
    M.asked()
  elseif was ~= "" then
    free_keys()
  end
end

function M.set_up()
  hl.on("layer.opened", function(layer)
    if unseen and is_cover(layer) then
      hl.timer(show_windows, { type = "oneshot", timeout = 200 })
    end
  end)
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
        end
        check()
      end
    end
  end)
  resume()
end

return M
