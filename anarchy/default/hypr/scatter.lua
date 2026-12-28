-- Alt + Tab. Hyprland keeps which windows there are and which one is chosen, so
-- a quick tap switches at once, without the shell. Once Alt has been held for a
-- moment the shell scatters pictures of them over the screen
-- (shell/plugins/scatter/), told what to draw through Hyprland's event socket.
-- Only the few keys it needs are taken meanwhile, so every other one still works.
local M = {}

-- On the windows whose pictures are out, which are not to be seen meanwhile.
local OUT_TAG = "anarchy-scattered"
local HOLD = 130
-- Hyprland cuts an event off at 1024 bytes. Windows past this go without their
-- place on the screen, and only fade in.
local PLACES_UP_TO = 850

local session
local keys = {}
-- Whether windows are out of sight.
local out = false

local function tell(...)
  hl.dispatch(hl.dsp.event(table.concat({ "anarchy-scatter", ... }, ",")))
end

local function here()
  local monitor = hl.get_active_monitor()
  return monitor, monitor and (monitor.active_special_workspace or monitor.active_workspace)
end

local function belongs(window, workspace, all)
  local on = window.workspace
  return window.mapped and not window.hidden and on and workspace
    and (on.id == workspace.id or (all and on.id > 0))
end

-- The windows to choose from, last used first.
local function listed(all)
  local _, workspace = here()
  local list = {}
  for _, window in ipairs(hl.get_windows()) do
    if belongs(window, workspace, all) then
      table.insert(list, window)
    end
  end
  local function used(window)
    local id = window.focus_history_id or -1
    return id < 0 and math.huge or id
  end
  table.sort(list, function(a, b)
    if used(a) ~= used(b) then
      return used(a) < used(b)
    end
    return a.address < b.address
  end)
  return list
end

local function place(window, monitor)
  return string.format("%d:%d:%d:%d", window.at.x - monitor.x, window.at.y - monitor.y, window.size.x, window.size.y)
end

-- The first color of a border, as the shell reads it: "#aarrggbb".
local function border_color(name)
  local border = hl.get_config("general.col." .. name)
  local color = type(border) == "table" and border.colors and border.colors[1]
  return (tostring(color or ""):gsub("^0x", "#"))
end

-- The pictures leave the windows themselves behind, so those go out of sight
-- while they are out. The desktop is seen around them as it is.
local function put_out(windows, out)
  for _, window in ipairs(windows) do
    local has = false
    for _, tag in ipairs(window.tags or {}) do
      has = has or tag:gsub("%*$", "") == OUT_TAG
    end
    if has ~= out then
      hl.dispatch(hl.dsp.window.tag({ tag = (out and "+" or "-") .. OUT_TAG, window = "address:" .. window.address }))
    end
  end
end

-- Of several rules about one thing the last wins, so this one is made when it is
-- first needed, after everyone's own, and again if more have come since.
local ruled = false

function M.rules_changed()
  ruled = false
end

local function rule()
  if ruled then
    return
  end
  ruled = true
  hl.window_rule({
    match = { tag = OUT_TAG },
    opacity = "0.0 override 0.0 override 0.0 override",
    opaque = false,
    border_color = "rgba(00000000)",
    no_blur = true,
    no_shadow = true,
  })
end

-- Said by the shell once the pictures lie over the windows.
function M.lifted()
  if session and session.shown then
    session.lifted, out = true, true
    rule()
    put_out(listed(false), true)
  end
end

-- Every other key keeps doing what it does. While something else that is typed
-- into is open, as the launcher, these are its.
local function sync_keys()
  local on = session ~= nil
  for _, layer in ipairs(on and hl.get_layers() or {}) do
    if layer.mapped and layer.keyboard_interactivity == 1 then
      on = false
    end
  end
  for _, key in ipairs(keys) do
    -- A handle whose keys were unbound since has expired, and may not be used.
    if tostring(key) ~= "HL.Keybind(expired)" then
      key:set_enabled(on)
    end
  end
end

local function show()
  local monitor = here()
  local parts, length = {}, 0
  for _, window in ipairs(listed(session.all)) do
    local part = window.address:gsub("^0x", "")
    if length < PLACES_UP_TO then
      part = part .. ":" .. place(window, monitor)
    end
    length = length + #part + 1
    table.insert(parts, part)
  end
  session.shown = true
  tell("open", session.index, table.concat(parts, ";"), hl.get_config("general.border_size") or 0,
    border_color("active_border"), border_color("inactive_border"))
end

local function choose(index)
  session.index = (index - 1) % #session.list + 1
  if session.shown then
    tell("select", session.index)
  end
end

local function fill(all)
  session.all, session.list = all, {}
  for _, window in ipairs(listed(all)) do
    table.insert(session.list, window.address)
  end
end

function M.step(by)
  return function()
    if session then
      return choose(session.index + by)
    end
    session = { index = 1, pressed = {} }
    fill(false)
    if #session.list == 0 then
      session = nil
      return
    end
    -- From a desktop with nothing focused, the last used window comes first.
    local active = hl.get_active_window()
    if active and active.address == session.list[1] then
      choose(1 + by)
    end
    sync_keys()
    local mine = session
    hl.timer(function()
      if session == mine and not session.shown then
        show()
      end
    end, { type = "oneshot", timeout = HOLD })
  end
end

-- Opened with nothing held, as by a click on Deck's count: it stays until a
-- window is chosen.
function M.open()
  if session then
    return
  end
  session = { index = 1, pressed = {}, stays = true }
  fill(false)
  if #session.list == 0 then
    session = nil
    return
  end
  sync_keys()
  show()
end

local function leave()
  local ended = session
  session = nil
  sync_keys()
  return ended
end

-- The windows come back once their pictures lie over them again, which the shell
-- says. One opened anew meanwhile sees to them itself, as it ends.
function M.landed()
  if out and not session then
    out = false
    put_out(hl.get_windows(), false)
  end
end

-- Sends the pictures back to where the windows are now. One of a window that
-- lies under another, or isn't on this workspace, only fades.
local function land()
  hl.timer(function()
    local monitor, workspace = here()
    local parts, length = {}, 0
    for _, window in ipairs(workspace and not session and hl.get_windows() or {}) do
      local behind = false
      for _, tag in ipairs(window.tags or {}) do
        behind = behind or tag:gsub("%*$", "") == "anarchy-tab-behind"
      end
      if belongs(window, workspace) and not behind and length < PLACES_UP_TO then
        local part = window.address:gsub("^0x", "") .. ":" .. place(window, monitor)
        length = length + #part + 1
        table.insert(parts, part)
      end
    end
    if not session then
      tell("land", table.concat(parts, ";"))
    end
  end, { type = "oneshot", timeout = 16 })
  -- Should the shell never say so.
  hl.timer(M.landed, { type = "oneshot", timeout = 600 })
end

local function drop()
  leave()
  tell("close")
  M.landed()
end

function M.finish()
  local ended = leave()
  if not ended then
    return
  end
  local window = "address:" .. ended.list[ended.index]
  hl.dispatch(hl.dsp.focus({ window = window }))
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
  if ended.shown then
    -- A layout may move windows as one is focused, as Deck does.
    land()
  else
    M.landed()
  end
end

function M.cancel()
  local ended = leave()
  if ended and ended.shown and #ended.list > 0 then
    land()
  else
    drop()
  end
end

-- What the shell calls for the mouse and the arrows, as it knows where the
-- pictures are.
function M.pick(index, done)
  if session and session.list[index] then
    choose(index)
    if done then
      M.finish()
    end
  end
end

-- Closes one of the windows and stays open. One that asks first, as about work
-- not saved, is still there until it is answered. Answers whether it was open.
function M.close(index)
  local address = session and session.list[index or session.index]
  if address then
    -- A window that goes while its picture is being taken can take the shell's
    -- connection with it, so the shell is told to stop first.
    if session.shown then
      tell("closing")
    end
    hl.timer(function()
      hl.dispatch(hl.dsp.window.close({ window = "address:" .. address }))
    end, { type = "oneshot", timeout = session.shown and 50 or 1 })
  end
  return address ~= nil
end

-- Toward another picture, as the shell knows where they are.
function M.move(direction)
  if session and session.shown then
    tell("move", direction)
  end
  return session ~= nil and session.shown == true
end

-- One opened meanwhile joins the others, last, so that they keep their numbers.
local function join(window)
  local _, workspace = here()
  if not session or not belongs(window, workspace, session.all) then
    return
  end
  table.insert(session.list, window.address)
  if session.shown then
    session.index = #session.list
    tell("joined", (window.address:gsub("^0x", "")), session.index)
    if session.lifted then
      put_out({ window }, true)
    end
  end
end

-- On another workspace, its windows are the ones to choose from.
local function follow()
  hl.timer(function()
    if not session then
      return
    end
    fill(session.all)
    if #session.list == 0 then
      return drop()
    end
    session.index = 1
    if session.shown then
      show()
      M.lifted()
    end
  end, { type = "oneshot", timeout = 1 })
end

-- A window that has gone, closed from here or not, can't be chosen any more.
local function forget(window)
  for index, address in ipairs(session and session.list or {}) do
    if address == window.address then
      table.remove(session.list, index)
      if #session.list == 0 then
        return M.cancel()
      end
      if index < session.index or session.index > #session.list then
        session.index = session.index - 1
      end
      if session.shown then
        tell("gone", (address:gsub("^0x", "")), session.index)
      end
      return
    end
  end
end

local function toggle_all()
  if not session then
    return
  end
  local chosen = session.list[session.index]
  fill(not session.all)
  session.index = 1
  for index, address in ipairs(session.list) do
    if address == chosen then
      session.index = index
    end
  end
  show()
end

-- The modifiers that can hold it open. Letting go of the one it was opened with
-- chooses, whichever that is, so Alt + Tab can be bound to other keys. One
-- pressed since is part of a shortcut. Shift only turns the direction around.
local MODIFIERS = {
  Alt_L = "alt", Alt_R = "alt", Meta_L = "alt", Meta_R = "alt",
  Super_L = "super", Super_R = "super",
  Control_L = "ctrl", Control_R = "ctrl",
}

local function watch_modifiers()
  local options = { transparent = true, non_consuming = true, ignore_mods = true }
  for key, modifier in pairs(MODIFIERS) do
    hl.bind(key, function()
      if session then
        session.pressed[modifier] = true
      end
    end, options)
    hl.bind(key, function()
      if session and session.pressed[modifier] then
        session.pressed[modifier] = nil
      elseif session and not session.stays then
        M.finish()
      end
    end, { release = true, transparent = true, non_consuming = true, ignore_mods = true })
  end
end

-- While the windows are shown, closing a window and moving the focus are about
-- the one chosen there. That goes with the action and not with a key, so it
-- holds for whatever keys someone binds these to.
local function in_place_of(build, applies, act, expression)
  return function(spec)
    if not applies(spec) then
      return build(spec)
    end
    local function run()
      if not act(spec) then
        hl.dispatch(build(spec))
      end
    end
    o.bind_expressions[run] = expression(spec)
    o.bind_dispatchers[run] = build(spec)
    return run
  end
end

local function take_actions()
  hl.dsp.window.close = in_place_of(hl.dsp.window.close, function(spec)
    return not (spec and spec.window)
  end, function()
    return M.close()
  end, function()
    return "hl.dsp.window.close()"
  end)

  local directions = { l = "l", r = "r", u = "u", d = "d", left = "l", right = "r", up = "u", down = "d" }
  hl.dsp.focus = in_place_of(hl.dsp.focus, function(spec)
    return type(spec) == "table" and directions[spec.direction] ~= nil
  end, function(spec)
    return M.move(directions[spec.direction])
  end, function(spec)
    return string.format("hl.dsp.focus({ direction = %q })", spec.direction)
  end)
end

-- Binds keys that work only while the windows are shown. Like any other bind,
-- hl.unbind() takes one away. Without a description, the keybindings menu, which
-- could do nothing with them, leaves them out.
function o.bind_switcher(name, action, options)
  local bind = hl.bind(name, action, options or {})
  -- Nothing comes back where the config is only read, not run.
  if bind then
    bind:set_enabled(false)
    table.insert(keys, bind)
  end
end

-- What there is to bind, beside M.step, M.move, M.close, M.finish and M.cancel.
M.toggle_all = toggle_all

function M.set_up()
  o.scatter = M
  take_actions()
  watch_modifiers()
  hl.on("window.close", forget)
  hl.on("window.open", join)
  hl.on("workspace.active", follow)
  hl.on("workspace.special_active", follow)
  hl.on("layer.opened", sync_keys)
  hl.on("layer.closed", function(layer)
    -- Without the shell there is nothing to choose from, only windows out of sight.
    if layer.namespace == "anarchy-scatter" and session and session.lifted then
      return drop()
    end
    hl.timer(sync_keys, { type = "oneshot", timeout = 1 })
  end)
  -- A reload forgets the choice it was in the middle of.
  put_out(hl.get_windows() or {}, false)
end

return M
