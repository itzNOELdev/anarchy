-- Keys that work only while something is shown over the windows: Alt + Tab's
-- windows ("switcher"), every workspace ("workspaces"), the layouts to choose from
-- ("layouts"), the whole of an Atlas or a Canvas ("overview") and the region a
-- screenshot takes ("region").
-- What shows one says when, and never which keys: those are in
-- bindings/views.lua, and anyone's to change. Their touchpad gestures are in
-- gestures.lua.
local M = {}

local views = {}

local function view_of(name)
  views[name] = views[name] or { binds = {}, order = {} }
  return views[name]
end

local function chord(keys)
  return (keys:upper():gsub("%s", ""))
end

-- Keys bound in a view already do the new thing instead.
function o.bind_in(name, keys, action, options)
  local view, id = view_of(name), chord(keys)
  if not view.binds[id] then
    table.insert(view.order, id)
  end
  view.binds[id] = { keys = keys, action = action, options = options or {} }
end

function o.unbind_in(name, keys)
  view_of(name).binds[chord(keys)] = nil
end

-- An unbind of the same keys expires a handle, and Hyprland 0.56 dereferences an
-- expired one in every method but tostring().
local function alive(handle)
  return handle ~= nil and tostring(handle) ~= "HL.Keybind(expired)"
end

-- Hands Hyprland a view's keys. Done as it is shown, after everyone's config has
-- had its say, and only for those Hyprland doesn't have yet.
function M.bind(name)
  local view = view_of(name)
  for _, id in ipairs(view.order) do
    local bind = view.binds[id]
    if bind and not alive(bind.handle) then
      local options = {}
      for key, value in pairs(bind.options) do
        options[key] = value
      end
      bind.handle = hl.bind(bind.keys, bind.action, options)
    end
  end
end

function M.enable(name, on)
  local view = view_of(name)
  if (view.on or false) == on then
    return
  end
  view.on = on
  if on then
    M.bind(name)
  end
  for _, bind in pairs(view.binds) do
    if alive(bind.handle) then
      bind.handle:set_enabled(on)
    end
  end
end

-- The modifiers that can hold a view open. One counts if it was down as the view
-- opened, so it follows from the keys that opened it, and one pressed since is
-- part of a shortcut. Shift only turns the direction around. With Shift down
-- some keyboard layouts call Alt Meta.
local MODIFIERS = {
  Alt_L = "alt", Alt_R = "alt", Meta_L = "alt", Meta_R = "alt",
  Super_L = "super", Super_R = "super",
  Control_L = "ctrl", Control_R = "ctrl",
}

-- Finishes a view when the key that holds it open is let go. A session that
-- stays was opened with nothing held.
function M.held(session_of, finish)
  local function options(release)
    return { release = release, transparent = true, non_consuming = true, ignore_mods = true, submap_universal = true }
  end
  for key, modifier in pairs(MODIFIERS) do
    hl.bind(key, function()
      local session = session_of()
      if session then
        session.pressed = session.pressed or {}
        session.pressed[modifier] = true
      end
    end, options(false))
    hl.bind(key, function()
      local session = session_of()
      if session and session.pressed and session.pressed[modifier] then
        session.pressed[modifier] = nil
      elseif session and not session.stays then
        finish()
      end
    end, options(true))
  end
end

-- Touchpad gestures have no submap in Hyprland, so while a view has them every
-- other one is taken away, and they are set again after it. For that it is kept
-- which there are.
local gestures = {}
local set_gesture = _G.reynard_set_gesture or hl.gesture
_G.reynard_set_gesture = set_gesture

local function gesture_id(spec)
  return table.concat({ tostring(spec.fingers), tostring(spec.direction), tostring(spec.mods or "") }, " ")
end

local function keep(list, spec)
  local id = gesture_id(spec)
  for index = #list, 1, -1 do
    if gesture_id(list[index]) == id then
      table.remove(list, index)
    end
  end
  if spec.action ~= "unset" then
    table.insert(list, spec)
  end
end

-- As a tail call, for an error to name the line that asked.
rawset(hl, "gesture", function(spec)
  if type(spec) == "table" then
    keep(gestures, spec)
  end
  return set_gesture(spec)
end)

-- A gesture that is only a view's own. It takes what hl.gesture does, and
-- "unset" takes one away.
function o.gesture_in(name, spec)
  local view = view_of(name)
  view.gestures = view.gestures or {}
  keep(view.gestures, spec)
end

local holding, wanted

local function change_gestures()
  if holding == wanted then
    return
  end
  local from, to = holding and views[holding].gestures or gestures, wanted and view_of(wanted).gestures or gestures
  holding = wanted
  for _, spec in ipairs(from) do
    pcall(set_gesture, { fingers = spec.fingers, direction = spec.direction, mods = spec.mods, scale = spec.scale, disable_inhibit = spec.disable_inhibit, action = "unset" })
  end
  for _, spec in ipairs(to) do
    pcall(set_gesture, spec)
  end
end

-- Gives the touchpad to a view, or back. A gesture may be what asks, and it
-- isn't taken away in the middle of that.
function M.gestures(name, on)
  if on then
    view_of(name).gestures = view_of(name).gestures or {}
    wanted = name
  elseif wanted == name then
    wanted = nil
  else
    return
  end
  hl.timer(change_gestures, { type = "oneshot", timeout = 1 })
end

-- Anything else typed in a view isn't meant for the window behind it. The mouse
-- goes on to the shell, which "catchall" would keep from it as well. Answers with
-- that bind, for a view that is typed into itself.
function M.keep_the_rest()
  for _, button in ipairs({ "mouse:272", "mouse:273", "mouse:274", "mouse_up", "mouse_down", "mouse_left", "mouse_right" }) do
    hl.bind(button, function() end, { ignore_mods = true, non_consuming = true })
  end
  return hl.bind("catchall", function() end, { ignore_mods = true })
end

-- A reload while a view is open forgets it, but not that its submap has the keys.
function M.free_keys(submap, session_of)
  hl.timer(function()
    if not session_of() and hl.get_current_submap() == submap then
      hl.dispatch(hl.dsp.submap("reset"))
    end
  end, { type = "oneshot", timeout = 1 })
end

return M
