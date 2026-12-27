local keyboard = require("default.hypr.keyboard")

o.bind("SUPER + SPACE", "Anarchy menu", { menu = "root" })
o.bind("SUPER + ALT + SPACE", "Apps", { ipc = "anarchy.dock.apps" })
o.bind("SUPER + CTRL + E", "Emojis", { panel = "anarchy.emojis" })
o.bind("SUPER + CTRL + C", "Capture menu", { menu = "capture" })
o.bind("SUPER + CTRL + O", "Toggle menu", { menu = "toggle" })
o.bind("SUPER + CTRL + H", "Hardware menu", { menu = "hardware" })
-- The Copilot key sends Super + Shift + F23. Binding F23's release makes a
-- plain tap open the menu, and two quick ones Jill; holding it for another key
-- shadows this bind, so using the modifiers never opens the menu afterwards. The binding stays
-- consuming so F23 never reaches apps during the hold. Hyprland sends a release
-- bind's global shortcut as a deactivation, which the shell handles like a tap.
o.bind_taps("SUPER + SHIFT + code:201", "Anarchy menu", { menu = "root" }, "anarchy-jill-open --if-on")
o.bind("SUPER + ESCAPE", "System menu", { menu = "system" })
-- Not locked: a locked session hides the menu until unlock, and the key
-- doubles as the fingerprint reader on Macs and some laptops, so a press
-- to wake the lock and unlock with a finger left the menu open behind it.
-- Some laptops expose two power buttons, so one press runs this bind twice.
-- Coalesce those events; a single-button system still toggles once per press.
o.bind_coalesced("XF86PowerOff", "Power menu", { menu = "system" })
o.bind("SUPER + K", "Keybindings", { menu = "learn.keybindings" })
o.bind("SUPER + ALT + K", "Tmux keybindings", "anarchy-menu-tmux-keybindings")
o.bind("SUPER + CTRL + K", "Herdr keybindings", "anarchy-menu-herdr-keybindings")
o.bind_toggle("SUPER + SHIFT + SPACE", "Toggle top bar", "bar")
o.bind("SUPER + CTRL + SPACE", "Background switcher", { menu = "background" })
o.bind("SUPER + CTRL + W", "Background switcher", { menu = "background" })
o.bind("SUPER + SHIFT + CTRL + SPACE", "Theme menu", { menu = "theme" })
o.bind("SUPER + CTRL + T", "Theme menu", { menu = "theme" })
o.bind("SUPER + BACKSPACE", "Toggle transparency on a window", "anarchy-hyprland-window-transparency-toggle")
o.bind("SUPER + SHIFT + BACKSPACE", "Toggle window gaps", "anarchy-hyprland-window-gaps-toggle")
o.bind("SUPER + CTRL + BACKSPACE", "Toggle single-window square aspect", "anarchy-hyprland-window-single-square-aspect-toggle")
o.bind_toggle("SUPER + CTRL + ALT + F", "Toggle full screen desktop", "fullscreen-desktop")

-- xkbcommon names the comma keysym "comma"; the upper-case "COMMA" does not match.
o.bind("SUPER + comma", "Dismiss, invoke, or focus last notification", { ipc = "notifications.act" })
o.bind("SUPER + SHIFT + comma", "Dismiss all notifications", { ipc = "notifications.dismissAll" })
o.bind("SUPER + CTRL + comma", "Control notifications with the keyboard", { ipc = "notifications.keyboard" })
o.bind("SUPER + ALT + comma", "Dismiss last notification", { ipc = "notifications.dismissOne" })
o.bind("SUPER + SHIFT + ALT + comma", "Open notification history", { ipc = "notifications.showHistory" })
o.bind("SUPER + CTRL + ALT + comma", "Toggle silencing notifications", { ipc = "notifications.toggleDnd" })

o.bind_toggle("SUPER + CTRL + I", "Toggle locking on idle", "idle")
o.bind("SUPER + CTRL + Delete", "Toggle laptop display", "anarchy-hyprland-monitor-internal toggle")
o.bind("SUPER + CTRL + ALT + Delete", "Toggle laptop display mirroring", "anarchy-hyprland-monitor-internal-mirror toggle")
o.bind("switch:on:Lid Switch", nil, "anarchy-system-lid-close", { locked = true })
o.bind("switch:off:Lid Switch", nil, "anarchy-system-lid-open", { locked = true })
-- Apple Silicon reports its lid through the SMC, under its own switch name.
o.bind("switch:on:Apple SMC power/lid events", nil, "anarchy-system-lid-close", { locked = true })
o.bind("switch:off:Apple SMC power/lid events", nil, "anarchy-system-lid-open", { locked = true })
-- ChromeOS EC laptops (Googlebooks, Chromebooks) report their lid through cros_ec_buttons.
o.bind("switch:on:cros_ec_buttons", nil, "anarchy-system-lid-close", { locked = true })
o.bind("switch:off:cros_ec_buttons", nil, "anarchy-system-lid-open", { locked = true })
-- Device-tree laptops (Snapdragon X Elite and kin) report their lid through gpio-keys.
o.bind("switch:on:gpio-keys", nil, "anarchy-system-lid-close", { locked = true })
o.bind("switch:off:gpio-keys", nil, "anarchy-system-lid-open", { locked = true })

o.bind("PRINT", "Screenshot", "anarchy-capture-screenshot")
o.bind("SUPER + CTRL + ALT + C", "Screenshot", "anarchy-capture-screenshot")
o.bind("SUPER + SHIFT + CTRL + ALT + C", "Screenrecording with no audio", "anarchy-capture-screenrecording")
o.bind("ALT + PRINT", "Screenrecording", "anarchy-capture-screenrecording --stop-recording || anarchy-menu toggle trigger.capture.screenrecord")
o.bind("SUPER + ALT + code:34", "Make webcam overlay smaller", "anarchy-capture-webcam-resize smaller")
o.bind("SUPER + ALT + code:35", "Make webcam overlay larger", "anarchy-capture-webcam-resize larger")
o.bind("SUPER + PRINT", "Color picker", "anarchy-capture-color")
o.bind("SUPER + CTRL + PRINT", "Extract text (OCR) from screenshot", "anarchy-capture-text")

-- Keyboard control for the slurp region picker (see anarchy-capture-region).
-- The binds are enabled exactly as long as a selection layer is on screen
-- (slurp opens one per monitor), so they cannot leak or get stuck.
-- They are disabled rather than unbound, since Hyprland's unbind() removes every
-- bind on the chord, the user's own included. Without descriptions, the
-- keybindings menu leaves them out.
local selection_layers = 0
local selection_keys = {
  ["RETURN"] = "--take-window",
  ["CTRL + RETURN"] = "--take-fullscreen",
  ["TAB"] = "--select-window next",
  ["CTRL + TAB"] = "--select-window prev",
  ["LEFT"] = "--select-window left",
  ["RIGHT"] = "--select-window right",
  ["UP"] = "--select-window up",
  ["DOWN"] = "--select-window down",
}
local selection_binds = {}

-- Any unbind of the chord expires the handle, and Hyprland 0.56 dereferences an
-- expired handle in every method but tostring().
local function selection_bind_alive(keybind)
  return keybind ~= nil and tostring(keybind) ~= "HL.Keybind(expired)"
end

hl.on("layer.opened", function(layer)
  if layer.namespace == "selection" then
    selection_layers = selection_layers + 1
    if selection_layers == 1 then
      for keys, mode in pairs(selection_keys) do
        if not selection_bind_alive(selection_binds[keys]) then
          selection_binds[keys] = hl.bind(keys, hl.dsp.exec_cmd("anarchy-capture-region " .. mode))
        end
        selection_binds[keys]:set_enabled(true)
      end
    end
  end
end)

hl.on("layer.closed", function(layer)
  if layer.namespace == "selection" and selection_layers > 0 then
    selection_layers = selection_layers - 1
    if selection_layers == 0 then
      for _, keybind in pairs(selection_binds) do
        if selection_bind_alive(keybind) then
          keybind:set_enabled(false)
        end
      end
    end
  end
end)

o.bind("SUPER + CTRL + S", "Share", { menu = "share" })

o.bind("SUPER + CTRL + " .. keyboard.key("PERIOD"), "Transcode", "anarchy-transcode")

o.bind("SUPER + CTRL + R", "Set reminder", { menu = "reminder-set" })
o.bind("SUPER + CTRL + ALT + R", "Show reminders", "anarchy-reminder show")
o.bind("SUPER + SHIFT + CTRL + R", "Clear reminders", "anarchy-reminder clear")

o.bind("SUPER + CTRL + ALT + T", "Show time", "anarchy-notification-time")
o.bind("SUPER + CTRL + ALT + B", "Show battery remaining", "anarchy-notification-battery")
o.bind("SUPER + CTRL + ALT + W", "Toggle weather", "anarchy-notification-weather")

o.bind("SUPER + SHIFT + CTRL + A", "Agent", "anarchy-agent --pick")
o.bind("SUPER + CTRL + A", "Audio", { panel = "anarchy.audio" })
o.bind("SUPER + CTRL + B", "Bluetooth", { panel = "anarchy.bluetooth" })
o.bind("SUPER + CTRL + D", "Display", { panel = "anarchy.monitor" })
o.bind("SUPER + CTRL + ALT + D", "Calendar", { panel = "anarchy.clock" })
o.bind("SUPER + CTRL + ALT + E", "World clock", { panel = "anarchy.elsewhen" })
o.bind("SUPER + CTRL + N", "Network", { panel = "anarchy.network" })
o.bind("SUPER + CTRL + P", "Power", { panel = "anarchy.power" })
o.bind("SUPER + CTRL + U", "Sniff", { panel = "anarchy.sniff" })
o.bind("SUPER + CTRL + X", "Agents", { panel = "anarchy.agents" })
o.bind("SUPER + CTRL + J", "Jill", "anarchy-jill-open --toggle")
o.bind("SUPER + SHIFT + T", "Activity", { tui = "btop" })

-- The letters above name a panel; the numbers count them. 1 is the leftmost
-- panel in the bar's right section, and a widget with no panel of its own (the
-- tray) is not counted, so the number matches the icon a user would point at.
-- A bar with fewer panels than this leaves the tail of the range doing nothing.
for panel = 1, 9 do
  o.bind(
    "SUPER + CTRL + code:" .. tostring(panel + 9),
    "Bar panel " .. panel,
    { panel_at = "right:" .. panel }
  )
end

o.bind("SUPER + CTRL + Z", "Zoom in", function()
  local zoom = hl.get_config("cursor.zoom_factor") or 1
  hl.config({ cursor = { zoom_factor = zoom + 1 } })
end)

o.bind("SUPER + CTRL + ALT + Z", "Reset zoom", function()
  hl.config({ cursor = { zoom_factor = 1 } })
end)

o.bind("SUPER + CTRL + L", "Lock system", "anarchy-system-lock")
