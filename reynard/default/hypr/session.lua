-- What is open and where, kept as it changes, so that the next session can have it
-- again. Only what was open is remembered: a window closed by hand is not waited
-- for.
--
-- A layout that keeps more of a window than its place says so with M.describe, and
-- asks for it with M.take as the app opens again. Each line of the file is a kind
-- and then key=value, with tabs between. reopen.lua has the apps back at login.

local paths = require("default.hypr.paths")

local M = {
  -- More than this is no session, and reading it would hold up the desktop.
  LARGEST = 1 << 20,
}
local LONGEST = 1 << 14

local DIR = paths.state_home .. "/reynard/sessions/"
local FILE = DIR .. "now"
-- What was open as the session before this one ended.
local LAST = DIR .. "last"
-- How many earlier sessions are kept beside it, so a bad one never costs a good one.
local EARLIER = 3
local WRITE_MS = 1000
-- How many logins a window is waited for.
local LOGINS = 3
-- An app asking about unsaved work as everything closes is not a session going on.
local LEAVING_MS = 10000
-- What runs in the windows, which reynard-session looks up now and then, as a crash or a
-- power cut leaves nobody to ask: soon after something changed, and not all the time.
local INSIDE = DIR .. "inside"
local LOOK_MS, LOOK_AGAIN_MS = 5000, 60000
-- What it finds out about a window.
local INSIDES = { "folder", "program", "agent", "conversation", "account", "tabs", "files", "command", "dared" }
-- There while whole commands are kept, and which (reynard session commands).
local REPLAY = paths.config_home .. "/reynard/defaults/session-commands"
-- Whether sessions are kept by themselves (reynard session saving). What is open now is
-- written down either way, for layouts as the config is loaded again.
local SAVING = paths.config_home .. "/reynard/defaults/session-saving"

-- The saved session that is in use, and may have to keep up.
local RUNTIME = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local IN_USE = RUNTIME .. "/reynard-session-in-use"
-- What was closed lately, newest last, for having it back. Gone with the session.
local CLOSED = RUNTIME .. "/reynard-session-closed"
local CLOSED_KEPT = 10

local session = os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""
local describers = {}
-- When each window was opened, and then the last times it was gone to: the tabs of a
-- terminal with several windows are told apart by which was in use as they began.
local uses = {}
local USES = 24
-- What layouts are waiting for, from earlier sessions.
local waiting = {}
-- What was open before the config was loaded again.
local here = {}
-- Which of the windows of an earlier session one is, by address.
local claims = {}
-- By process: how the app was started, for starting it again.
local started = {}
local STARTED_BYTES = 8192
-- Whether the apps of the last session are still coming back, and how many logins
-- in a row ended before they all had.
local reopening, tries = false, 0
-- By workspace: how far the desk of a Canvas has moved.
local desks = {}
local loaded, pending = false, false
-- By address: each window as it was last written down.
local latest = {}
-- A window of `closed` is its lines: itself, and then what it shared its workspace with.
local closed = {}
-- Whether everything is being closed for another session.
local switching = false
-- While logging out closes every window, what was saved stays as it is.
local leaving, staying = false, false
local written

local function line_of(kind, fields)
  local keys, parts = {}, { kind }
  for key in pairs(fields) do
    table.insert(keys, key)
  end
  table.sort(keys)
  for _, key in ipairs(keys) do
    local value = fields[key]
    value = type(value) == "number" and string.format("%.0f", value)
      or tostring(value):gsub("[%c%%]", function(byte) return string.format("%%%02X", byte:byte()) end)
    table.insert(parts, key .. "=" .. value)
  end
  return table.concat(parts, "\t")
end

local function fields_of(line)
  local kind, rest = line:match("^(%a+)\t(.*)$")
  local fields = {}
  for key, value in (rest or ""):gmatch("([%w_]+)=([^\t]*)") do
    fields[key] = value:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
  end
  return kind, fields
end

local function put(path, text)
  -- Renamed into place, so a full disk leaves the old one, not half a file.
  local file = io.open(path .. ".new", "w")
  if not file then
    return false
  end
  local done = file:write(text)
  return file:close() and done and os.rename(path .. ".new", path) or false
end

-- The number of a workspace, or the name of one that has none, as a scratchpad.
local function id_of(workspace)
  local id = workspace.id or 0
  return id > 0 and tostring(id) or workspace.name
end

M.id_of = id_of

local made = false

local function save(windows)
  local lines = { line_of("session", { id = session, reopening = reopening and 1 or nil, tries = tries > 0 and tries or nil }) }
  -- A connector can have another name next time, and a monitor another ten numbers.
  local spaces = o and o.workspaces
  local displays = spaces and spaces.identities() or {}
  for _, monitor in ipairs(hl and hl.get_monitors and hl.get_monitors() or {}) do
    local shown = monitor.active_workspace
    if shown then
      local turned = (monitor.transform or 0) % 2 == 1
      table.insert(lines, line_of("monitor", {
        name = monitor.name, display = displays[monitor.name], workspace = id_of(shown), focused = monitor.focused and 1 or nil,
        w = (turned and monitor.height or monitor.width) / monitor.scale, h = (turned and monitor.width or monitor.height) / monitor.scale,
      }))
    end
  end
  for _, visitor in ipairs(spaces and spaces.visitors() or {}) do
    table.insert(lines, line_of("visit", {
      workspace = visitor.workspace, display = visitor.display, slot = visitor.slot, lent = visitor.lent and 1 or nil,
    }))
  end
  local ids = {}
  for id in pairs(desks) do
    table.insert(ids, id)
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    table.insert(lines, line_of("desk", { workspace = id, x = desks[id].x, y = desks[id].y }))
  end
  for _, fields in ipairs(windows) do
    table.insert(lines, line_of("window", fields))
  end
  for _, fields in ipairs(waiting) do
    table.insert(lines, line_of("waiting", fields))
  end
  local text = table.concat(lines, "\n") .. "\n"
  if text ~= written then
    if put(FILE, text) then
      written = text
    elseif not made then
      -- Only for the user: it says what they have open.
      made = true
      hl.exec_cmd("mkdir -p -m 700 '" .. DIR .. "'")
      M.changed()
    end
  end
end

-- "automatic", "manual" or "off".
function M.saving()
  local file = io.open(SAVING, "r")
  local text = file and file:read("l")
  if file then
    file:close()
  end
  return (text == "manual" or text == "off") and text or "automatic"
end

local looking, look_due = false, false

local function look()
  if M.saving() ~= "automatic" then
    local used = io.open(IN_USE, "r")
    if not used then
      return
    end
    used:close()
  end
  if looking then
    look_due = true
    return
  end
  looking = true
  hl.timer(function()
    if not leaving and not reopening then
      hl.exec_cmd("nice -n 19 reynard-session look")
    end
    hl.timer(function()
      looking = false
      if look_due then
        look_due = false
        look()
      end
    end, { type = "oneshot", timeout = LOOK_AGAIN_MS })
  end, { type = "oneshot", timeout = LOOK_MS })
end

-- A session that was not ended in order has its windows, and beside them what was last
-- seen in each.
local function seen_inside()
  local file = io.open(INSIDE, "r")
  local seen, of = {}, nil
  for line in (file and file:read(M.LARGEST) or ""):gmatch("[^\n]+") do
    local kind, fields = fields_of(#line <= LONGEST and line or "")
    if kind == "session" then
      of = fields.id
    elseif kind == "window" and fields.address then
      seen[fields.address] = { pid = fields.pid, private = fields.private, rest = line:sub(#"window" + 1) }
    end
  end
  if file then
    file:close()
  end
  return seen, of
end

local function with_inside(text)
  local seen, of = seen_inside()
  local lines = {}
  for line in text:gmatch("[^\n]+") do
    local kind, fields = fields_of(#line <= LONGEST and line or "")
    -- One that ended in order has it from just then.
    if kind == "session" and (fields.id ~= of or fields.kept) then
      return text
    end
    local known = kind == "window" and seen[fields.address or ""]
    known = known and known.pid == fields.pid and known
    -- An app that never reopens is nobody's business.
    if not known or not known.private then
      table.insert(lines, known and line .. known.rest or line)
    end
  end
  return table.concat(lines, "\n") .. "\n"
end

local function load()
  if loaded then
    return
  end
  loaded = true
  local shut = io.open(CLOSED, "r")
  for line in (shut and shut:read(M.LARGEST) or ""):gmatch("[^\n]+") do
    local kind, fields = fields_of(line)
    if kind == "window" and fields.of == session then
      table.insert(closed, line)
    elseif kind == "beside" and #closed > 0 then
      closed[#closed] = closed[#closed] .. "\n" .. line
    end
  end
  if shut then
    shut:close()
  end
  local file = session ~= "" and io.open(FILE, "r")
  if not file then
    return
  end
  local text = file:read(M.LARGEST) or ""
  file:close()

  local same, unfinished = false, false
  local older = {}
  for line in text:gmatch("[^\n]+") do
    local kind, fields = fields_of(#line <= LONGEST and line or "")
    if kind == "session" then
      same, unfinished = fields.id == session, fields.reopening ~= nil
      reopening, tries = same and unfinished, tonumber(fields.tries) or 0
    elseif kind == "desk" and same then
      desks[fields.workspace] = { x = tonumber(fields.x) or 0, y = tonumber(fields.y) or 0 }
    elseif kind == "window" and same then
      table.insert(here, fields)
      for at in (fields.uses or ""):gmatch("%d+") do
        uses[fields.address] = uses[fields.address] or {}
        table.insert(uses[fields.address], at)
      end
    elseif kind == "waiting" or kind == "window" and not same then
      fields.age = (tonumber(fields.age) or 0) + (same and 0 or 1)
      if fields.on and fields.workspace and fields.class and fields.age <= LOGINS then
        table.insert(kind == "window" and waiting or older, fields)
      end
    end
  end
  table.move(older, 1, #older, #waiting + 1, waiting)

  if not same then
    -- One that ended before it was all back is not what the user left.
    tries = unfinished and tries + 1 or 0
    if M.saving() ~= "automatic" then
      -- Kept only while it lasted. What the user saved is theirs, and stays.
      waiting = {}
      os.remove(INSIDE)
      save({})
      return
    end
    text = with_inside(text)
    if not unfinished then
      put(LAST, text)
    end
    if text:find("\nwindow\t", 1, true) and not unfinished then
      for number = EARLIER - 1, 1, -1 do
        os.rename(DIR .. number, DIR .. number + 1)
      end
      put(DIR .. "1", text)
    end
    -- At once: the config can load again before anything has changed.
    save({})
  end
end

-- A private window is not written down at all.
local function is_private(window)
  local title = window.title or ""
  return title:find("[Ii]ncognito%)?$") or title:find("InPrivate") or title:find("Private Browsing%)?$")
    or title:find("Private Window%)?$")
end

function M.class_of(window)
  local class = window.initial_class or window.class or ""
  return class ~= "" and not class:find("[\t\n]") and class or nil
end

-- A title can have anything in it, a command with a password as well, and is only ever
-- compared. So a number made from it is kept (FNV-1a).
function M.mark(title)
  local mark = 0xcbf29ce484222325
  for index = 1, #(title or "") do
    mark = (mark ~ title:byte(index)) * 0x100000001b3
  end
  return string.format("%016x", mark)
end

-- Its words the same way, as a page's title is often a little different the next time.
-- Three digits are enough to compare by, and thousands of words have the same.
local WORDS = 16

function M.words(title)
  local list, known = {}, {}
  for word in (title or ""):sub(1, 512):lower():gmatch("[%w\128-\255]+") do
    local mark = M.mark(word):sub(-3)
    if not known[mark] and #list < WORDS then
      known[mark] = true
      table.insert(list, mark)
    end
  end
  return table.concat(list, " ")
end

-- How well a title goes with one that was kept: 3 if it is the same, and else the part
-- of the words that both have.
function M.alike(kept, title)
  if kept.shows == M.mark(title) then
    return 3
  end
  local of, both, all = {}, 0, 0
  for mark in (kept.words or ""):gmatch("%x+") do
    of[mark], all = true, all + 1
  end
  for mark in M.words(title):gmatch("%x+") do
    if of[mark] then
      both = both + 1
    else
      all = all + 1
    end
  end
  return all > 0 and both / all or 0
end

-- The program of a command and the address of a web app. The rest of it is not kept.
local function program_of(args)
  local program = args:match("^[^%z]+") or ""
  -- Chromium writes its own over with spaces between.
  if not args:find("%z.") then
    program = program:match("^%S+") or ""
  end
  local url = args:match("%-%-app=(https?://[^%z%s?#]+)")
  return program, url and url:gsub("//[^/]*@", "//") or nil
end

-- What /proc says of a window's app. A window comes with its process long started,
-- so once is enough.
local function start_of(window)
  local pid = window.pid or 0
  if pid > 0 and not started[pid] then
    local function read(name)
      local file = io.open("/proc/" .. pid .. "/" .. name, "r")
      local text = file and file:read(STARTED_BYTES)
      if file then
        file:close()
      end
      return text or ""
    end
    local exe, url = program_of(read("cmdline"))
    started[pid] = { exe = exe, url = url, scope = read("cgroup"):match("([^/\n]+)\n?$") or "" }
  end
  return started[pid] or {}
end

local function fields_for(window, order)
  local monitor, group = window.monitor, window.group
  local fields = {
    workspace = id_of(window.workspace),
    address = window.address,
    class = M.class_of(window),
    shows = M.mark(window.title),
    words = M.words(window.title),
    -- A shell often has its folder for a title.
    at = (window.title or ""):match("^([~/]%S*)$") or (window.title or ""):match(": ([~/]%S*)$"),
    born = window.stable_id,
    pid = window.pid,
    exe = start_of(window).exe,
    url = start_of(window).url,
    scope = start_of(window).scope,
    order = order,
    uses = uses[window.address] and table.concat(uses[window.address], " "),
    x = window.at.x - (monitor and monitor.x or 0),
    y = window.at.y - (monitor and monitor.y or 0),
    w = window.size.x,
    h = window.size.y,
  }
  if monitor then
    fields.monitor = monitor.name
  end
  if window.floating then
    fields.floating = 1
  end
  if window.pinned then
    fields.pinned = 1
  end
  if (window.fullscreen or 0) ~= 0 then
    fields.fullscreen = window.fullscreen
  end
  for index, member in ipairs(group and type(group.members) == "table" and group.members or {}) do
    if index == 1 then
      fields.group = member.address
    end
    if member.address == window.address then
      fields.tab = index
    end
  end
  -- What came back with it, until reynard-session sees what runs there: Ghostty begins
  -- only once a window is on show.
  local before = claims[window.address]
  if before then
    fields.was = before.address
    for _, key in ipairs(INSIDES) do
      fields[key] = before[key]
    end
    local tabs = before.tabs or ""
    if before.command or before.dared or tabs:find('"command"', 1, true) or tabs:find('"dared"', 1, true) then
      local kept = io.open(REPLAY, "r")
      local level = kept and (kept:read("l") or "on")
      if kept then
        kept:close()
      end
      if not kept then
        fields.command, fields.dared, fields.tabs = nil, nil, nil
      elseif level ~= "daredevil" then
        fields.dared = nil
        fields.tabs = not tabs:find('"dared"', 1, true) and before.tabs or nil
      end
    end
  end
  for _, describe in ipairs(describers) do
    for key, value in pairs(describe(window, fields.workspace) or {}) do
      fields[key] = value
    end
  end
  return fields
end

local function write()
  if leaving or session == "" then
    return
  end
  load()
  local windows = {}
  for _, window in ipairs(hl.get_windows()) do
    if window.mapped and window.workspace and M.class_of(window) and not is_private(window) then
      table.insert(windows, window)
    end
  end
  -- The one used last is the first to go back, of several of one app.
  local function used(window)
    local id = window.focus_history_id or -1
    return id < 0 and math.huge or id
  end
  table.sort(windows, function(a, b)
    if used(a) ~= used(b) then
      return used(a) < used(b)
    end
    return a.address < b.address
  end)
  local all, alive = {}, {}
  latest = {}
  for order, window in ipairs(windows) do
    latest[window.address] = fields_for(window, order)
    table.insert(all, latest[window.address])
    alive[window.pid or 0] = started[window.pid]
  end
  started = alive
  save(all)
end

M.write = write

-- The user, or its app, closed it. A dialog goes while its app stays.
local function remember(window)
  local fields = latest[window.address]
  latest[window.address] = nil
  if not fields or leaving or reopening or switching then
    return
  end
  for _, other in ipairs(fields.floating and hl.get_windows() or {}) do
    if other.pid == window.pid and other.address ~= window.address then
      return
    end
  end
  local seen = seen_inside()
  local inside = seen[fields.address]
  inside = inside and inside.pid == tostring(fields.pid) and inside
  if inside and inside.private then
    return
  end
  fields.of = session
  local desk = fields.on == "canvas" and desks[fields.workspace]
  if desk then
    fields.desk_x, fields.desk_y = desk.x, desk.y
  end
  local lines = { line_of("window", fields) .. (inside and inside.rest or "") }
  for _, other in pairs(latest) do
    if other.workspace == fields.workspace and other.monitor == fields.monitor and not other.floating and not other.fullscreen then
      table.insert(lines, line_of("beside", other))
    end
  end
  table.insert(closed, table.concat(lines, "\n"))
  if #closed > CLOSED_KEPT then
    table.remove(closed, 1)
  end
  put(CLOSED, table.concat(closed, "\n") .. "\n")
end

-- Takes the window that was closed last off the list, for reynard-session to open.
function M.reopen(path)
  load()
  local last = table.remove(closed)
  put(CLOSED, table.concat(closed, "\n") .. "\n")
  return put(path, last and last .. "\n" or "")
end

function M.switching(on)
  switching = on
end

-- Something may have moved.
function M.changed()
  look()
  if not pending then
    pending = true
    hl.timer(function()
      pending = false
      write()
    end, { type = "oneshot", timeout = WRITE_MS })
  end
end

-- `describe` answers what a layout keeps of a window on a workspace, with the
-- layout's name as `on`, or nil for one it doesn't have.
function M.describe(describe)
  table.insert(describers, describe)
  M.changed()
end

-- What a layout kept of a window that opens, if it was there as an earlier session
-- ended. `fits` can turn a place down.
function M.take(on, workspace, window, fits)
  load()
  local class, known = M.class_of(window), claims[window.address]
  for index, fields in ipairs(waiting) do
    if class and (not known or fields.address == known.address) and fields.on == on and fields.workspace == tostring(workspace) and fields.class == class
      and (not fits or fits(fields)) then
      table.remove(waiting, index)
      M.changed()
      return fields
    end
  end
end

-- A window that opens is one of an earlier session, whatever others of its app wait.
function M.claim(window, fields)
  claims[window.address] = fields
end

function M.claimed(window)
  return claims[window.address]
end

-- Has these waited for before any others. The ones of a Canvas are put back with the
-- rest that float.
function M.expect(windows)
  load()
  local addresses, all = {}, {}
  for _, fields in ipairs(windows) do
    addresses[fields.address or ""] = true
    if fields.on and fields.on ~= "canvas" then
      table.insert(all, fields)
    end
  end
  for _, fields in ipairs(waiting) do
    if not addresses[fields.address or ""] then
      table.insert(all, fields)
    end
  end
  waiting = all
end

-- The lines of a session's file, by kind.
function M.read(path)
  local lines = {}
  local file = io.open(path, "r")
  for line in (file and file:read(M.LARGEST) or ""):gmatch("[^\n]+") do
    local kind, fields = fields_of(#line <= LONGEST and line or "")
    if kind then
      lines[kind] = lines[kind] or {}
      table.insert(lines[kind], fields)
    end
  end
  if file then
    file:close()
  end
  return lines
end

function M.last()
  load()
  return M.read(LAST), tries
end

function M.is_reopening()
  load()
  return reopening
end

function M.reopening(on)
  reopening, tries = on, on and tries or 0
  write()
end

-- The windows of this session as they were before the config was loaded again.
function M.here()
  load()
  return here
end

-- How far the desk of a workspace has moved since the session began.
function M.desk(workspace)
  load()
  workspace = tostring(workspace)
  desks[workspace] = desks[workspace] or { x = 0, y = 0 }
  return desks[workspace]
end

function M.desk_moved(workspace, x, y)
  local desk = M.desk(workspace)
  desk.x, desk.y = desk.x + x, desk.y + y
  -- At once: a config reload before it would lose track of the desk.
  write()
end

-- Two workspaces trade numbers.
function M.trade(a, b)
  load()
  desks[a], desks[b] = desks[b], desks[a]
  for _, fields in ipairs(waiting) do
    fields.workspace = fields.workspace == a and b or fields.workspace == b and a or fields.workspace
  end
  M.changed()
end

-- As logging out closes every window: what is open now is what was left.
function M.leave()
  write()
  leaving = true
end

local function used(window)
  if window then
    local times = uses[window.address] or {}
    uses[window.address] = times
    table.insert(times, tostring(os.time()))
    if #times > USES then
      table.remove(times, 2)
    end
  end
end

function M.set_up()
  hl.on("window.active", used)
  hl.on("window.open", function(window)
    load()
    if window and not uses[window.address] then
      used(window)
    end
    -- Logging out came to nothing after all, if this is still here in a while.
    if leaving and not staying then
      staying = true
      hl.timer(function()
        leaving, staying = false, false
        write()
      end, { type = "oneshot", timeout = LEAVING_MS })
    end
    M.changed()
  end)
  hl.on("window.close", function(window)
    load()
    remember(window)
    claims[window.address], uses[window.address] = nil, nil
  end)
  for _, event in ipairs({ "window.close", "window.active", "window.fullscreen", "window.pin", "window.move_to_workspace" }) do
    hl.on(event, M.changed)
  end
  -- A terminal says so as another program begins in it, or another folder is gone to.
  hl.on("window.title", look)
  M.changed()
end

return M
