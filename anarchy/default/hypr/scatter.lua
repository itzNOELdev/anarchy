-- Alt + Tab. Hyprland keeps which windows there are and which one is chosen, so
-- a quick tap switches at once, without the shell. Once Alt has been held for a
-- moment the shell scatters pictures of them over the screen
-- (shell/plugins/scatter/), told what to draw through Hyprland's event socket.
local M = {}

local SUBMAP = "anarchy-scatter"
local HOLD = 130
-- Hyprland cuts an event off at 1024 bytes. Windows past this go without their
-- place on the screen, and only fade in.
local PLACES_UP_TO = 850

local session

local function tell(...)
  hl.dispatch(hl.dsp.event(table.concat({ "anarchy-scatter", ... }, ",")))
end

local function here()
  local monitor = hl.get_active_monitor()
  return monitor, monitor and (monitor.active_special_workspace or monitor.active_workspace)
end

-- The windows to choose from, last used first.
local function listed(all)
  local _, workspace = here()
  local list = {}
  for _, window in ipairs(hl.get_windows()) do
    local on = window.workspace
    if window.mapped and not window.hidden and on and workspace
      and (on.id == workspace.id or (all and on.id > 0)) then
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
    session = { index = 1 }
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
    hl.dispatch(hl.dsp.submap(SUBMAP))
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
  session = { index = 1 }
  fill(false)
  if #session.list == 0 then
    session = nil
    return
  end
  hl.dispatch(hl.dsp.submap(SUBMAP))
  show()
end

local function leave()
  local ended = session
  session = nil
  hl.dispatch(hl.dsp.submap("reset"))
  return ended
end

function M.finish()
  local ended = leave()
  if not ended then
    return
  end
  local window = "address:" .. ended.list[ended.index]
  hl.dispatch(hl.dsp.focus({ window = window }))
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
  if not ended.shown then
    return
  end
  -- A layout may move the window as it is focused, as Deck does.
  hl.timer(function()
    local landed, monitor = hl.get_window(window), here()
    if landed and monitor then
      tell("land", (place(landed, monitor):gsub(":", ",")))
    else
      tell("close")
    end
  end, { type = "oneshot", timeout = 16 })
end

function M.cancel()
  local ended = leave()
  if not ended or ended.shown then
    tell("close")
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

function M.bind()
  o.scatter = M
  o.bind("ALT + TAB", "Switch windows", M.step(1))
  o.bind("ALT + SHIFT + TAB", "Switch windows backwards", M.step(-1))

  -- Letting go of Alt chooses, whatever else is held or was pressed meanwhile.
  -- Hyprland looks for a release among the binds there were at the press, so it
  -- is in both sets. With Shift down some keyboard layouts call Alt Meta.
  local function on_release()
    for _, key in ipairs({ "Alt_L", "Alt_R", "Meta_L", "Meta_R" }) do
      hl.bind(key, function()
        if session then
          M.finish()
        end
      end, { release = true, transparent = true, non_consuming = true, ignore_mods = true })
    end
  end
  on_release()

  hl.define_submap(SUBMAP, function()
    on_release()
    -- Without Alt too, for when a click opened it.
    for _, held in ipairs({ "ALT + ", "" }) do
      hl.bind(held .. "TAB", M.step(1), { repeating = true })
      hl.bind(held .. "SHIFT + TAB", M.step(-1), { repeating = true })
      for key, direction in pairs({ LEFT = "l", RIGHT = "r", UP = "u", DOWN = "d" }) do
        hl.bind(held .. key, function()
          if session and session.shown then
            tell("move", direction)
          end
        end, { repeating = true })
      end
      for number = 1, 9 do
        hl.bind(held .. "code:" .. (number + 9), function() M.pick(number) end)
      end
      hl.bind(held .. "A", toggle_all)
      hl.bind(held .. "RETURN", M.finish)
      hl.bind(held .. "ESCAPE", M.cancel)
    end
  end)
end

return M
