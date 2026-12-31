local keyboard = require("default.hypr.keyboard")
local views = require("default.hypr.views")

o.bind("SUPER + SPACE", "Reynard menu", { menu = "root" })
o.bind("SUPER + ALT + SPACE", "Apps", { ipc = "reynard.dock.apps" })
o.bind("SUPER + CTRL + E", "Emojis", { panel = "reynard.emojis" })
o.bind("SUPER + CTRL + C", "Capture menu", { menu = "capture" })
o.bind("SUPER + CTRL + O", "Toggle menu", { menu = "toggle" })
o.bind("SUPER + CTRL + H", "Hardware menu", { menu = "hardware" })
o.bind("SUPER + ESCAPE", "System menu", { menu = "system" })
-- Not locked: a locked session hides the menu until unlock, and the key
-- doubles as the fingerprint reader on Macs and some laptops, so a press
-- to wake the lock and unlock with a finger left the menu open behind it.
-- Some laptops expose two power buttons, so one press runs this bind twice.
-- Coalesce those events; a single-button system still toggles once per press.
o.bind_coalesced("XF86PowerOff", "Power menu", { menu = "system" })
o.bind("SUPER + K", "Keybindings", { menu = "learn.keybindings" })
o.bind("SUPER + ALT + K", "Tmux keybindings", "reynard-menu-tmux-keybindings")
o.bind("SUPER + CTRL + K", "Herdr keybindings", "reynard-menu-herdr-keybindings")
o.bind_toggle("SUPER + SHIFT + SPACE", "Toggle top bar", "bar")
o.bind("SUPER + CTRL + SPACE", "Background switcher", { menu = "background" })
o.bind("SUPER + CTRL + W", "Background switcher", { menu = "background" })
o.bind("SUPER + SHIFT + CTRL + SPACE", "Theme menu", { menu = "theme" })
o.bind("SUPER + CTRL + T", "Theme menu", { menu = "theme" })
o.bind("SUPER + BACKSPACE", "Toggle transparency on a window", "reynard-hyprland-window-transparency-toggle")
o.bind("SUPER + SHIFT + BACKSPACE", "Toggle window gaps", "reynard-hyprland-window-gaps-toggle")
o.bind("SUPER + CTRL + BACKSPACE", "Toggle single-window square aspect", "reynard-hyprland-window-single-square-aspect-toggle")
o.bind_toggle("SUPER + CTRL + ALT + F", "Toggle full screen desktop", "fullscreen-desktop")

-- xkbcommon names the comma keysym "comma"; the upper-case "COMMA" does not match.
o.bind("SUPER + comma", "Dismiss, invoke, or focus last notification", { ipc = "notifications.act" })
o.bind("SUPER + SHIFT + comma", "Dismiss all notifications", { ipc = "notifications.dismissAll" })
o.bind("SUPER + CTRL + comma", "Control notifications with the keyboard", { ipc = "notifications.keyboard" })
o.bind("SUPER + ALT + comma", "Dismiss last notification", { ipc = "notifications.dismissOne" })
o.bind("SUPER + SHIFT + ALT + comma", "Open notification history", { ipc = "notifications.showHistory" })
o.bind("SUPER + CTRL + ALT + comma", "Toggle silencing notifications", { ipc = "notifications.toggleDnd" })

o.bind_toggle("SUPER + CTRL + I", "Toggle locking on idle", "idle")
o.bind("SUPER + CTRL + Delete", "Toggle laptop display", "reynard-hyprland-monitor-internal toggle")
o.bind("SUPER + CTRL + ALT + Delete", "Toggle laptop display mirroring", "reynard-hyprland-monitor-internal-mirror toggle")
o.bind("switch:on:Lid Switch", nil, "reynard-system-lid-close", { locked = true })
o.bind("switch:off:Lid Switch", nil, "reynard-system-lid-open", { locked = true })
-- Apple Silicon reports its lid through the SMC, under its own switch name.
o.bind("switch:on:Apple SMC power/lid events", nil, "reynard-system-lid-close", { locked = true })
o.bind("switch:off:Apple SMC power/lid events", nil, "reynard-system-lid-open", { locked = true })
-- ChromeOS EC laptops (Googlebooks, Chromebooks) report their lid through cros_ec_buttons.
o.bind("switch:on:cros_ec_buttons", nil, "reynard-system-lid-close", { locked = true })
o.bind("switch:off:cros_ec_buttons", nil, "reynard-system-lid-open", { locked = true })
-- Device-tree laptops (Snapdragon X Elite and kin) report their lid through gpio-keys.
o.bind("switch:on:gpio-keys", nil, "reynard-system-lid-close", { locked = true })
o.bind("switch:off:gpio-keys", nil, "reynard-system-lid-open", { locked = true })

o.bind("PRINT", "Screenshot", "reynard-capture-screenshot")
o.bind("SUPER + CTRL + ALT + C", "Screenshot", "reynard-capture-screenshot")
o.bind("SUPER + SHIFT + CTRL + ALT + C", "Screenrecording with no audio", "reynard-capture-screenrecording")
o.bind("ALT + PRINT", "Screenrecording", "reynard-capture-screenrecording --stop-recording || reynard-menu toggle trigger.capture.screenrecord")
o.bind("SUPER + ALT + code:34", "Make webcam overlay smaller", "reynard-capture-webcam-resize smaller")
o.bind("SUPER + ALT + code:35", "Make webcam overlay larger", "reynard-capture-webcam-resize larger")
o.bind("SUPER + PRINT", "Color picker", "reynard-capture-color")
o.bind("SUPER + CTRL + PRINT", "Extract text (OCR) from screenshot", "reynard-capture-text")

-- The region picker (see reynard-capture-region) has its keys exactly as long as
-- a selection layer is on screen (slurp opens one per monitor), so they cannot
-- leak or get stuck.
local selection_layers = 0

hl.on("layer.opened", function(layer)
  if layer.namespace == "selection" then
    selection_layers = selection_layers + 1
    views.enable("region", true)
  end
end)

hl.on("layer.closed", function(layer)
  if layer.namespace == "selection" and selection_layers > 0 then
    selection_layers = selection_layers - 1
    if selection_layers == 0 then
      views.enable("region", false)
    end
  end
end)

o.bind("SUPER + CTRL + S", "Share", { menu = "share" })

o.bind("SUPER + CTRL + " .. keyboard.key("PERIOD"), "Transcode", "reynard-transcode")

o.bind("SUPER + CTRL + R", "Set reminder", { menu = "reminder-set" })
o.bind("SUPER + CTRL + ALT + R", "Show reminders", "reynard-reminder show")
o.bind("SUPER + SHIFT + CTRL + R", "Clear reminders", "reynard-reminder clear")

o.bind("SUPER + CTRL + ALT + T", "Show time", "reynard-notification-time")
o.bind("SUPER + CTRL + ALT + B", "Show battery remaining", "reynard-notification-battery")
o.bind("SUPER + CTRL + ALT + W", "Toggle weather", "reynard-notification-weather")

o.bind("SUPER + SHIFT + CTRL + A", "Agent", "reynard-agent --pick")
o.bind("SUPER + CTRL + A", "Audio", { panel = "reynard.audio" })
o.bind("SUPER + CTRL + B", "Bluetooth", { panel = "reynard.bluetooth" })
o.bind("SUPER + CTRL + D", "Display", { panel = "reynard.monitor" })
o.bind("SUPER + CTRL + ALT + D", "Calendar", { panel = "reynard.clock" })
o.bind("SUPER + CTRL + ALT + E", "World clock", { panel = "reynard.elsewhen" })
o.bind("SUPER + CTRL + N", "Network", { panel = "reynard.network" })
o.bind("SUPER + CTRL + P", "Power", { panel = "reynard.power" })
o.bind("SUPER + CTRL + U", "Sniff", { panel = "reynard.sniff" })
o.bind("SUPER + CTRL + X", "Agents", { panel = "reynard.agents" })
o.bind("SUPER + CTRL + J", "Jill", "reynard-jill-open --toggle")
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

o.bind("SUPER + CTRL + L", "Lock system", "reynard-system-lock")
