-- Keys for what is shown over the windows; default/hypr/views.lua has how they
-- work. To change one, bind_in or unbind_in it in ~/.config/hypr/bindings.lua.
local ARROWS = { LEFT = "l", RIGHT = "r", UP = "u", DOWN = "d" }

-- Alt + Tab. Letting go of the modifier it was opened with chooses. The keys for
-- closing a window and moving the focus do what they always do there, to the
-- one chosen.
local switcher = o.scatter

o.bind("ALT + TAB", "Switch windows", switcher.step(1), { repeating = true })
o.bind("ALT + SHIFT + TAB", "Switch windows backwards", switcher.step(-1), { repeating = true })

o.bind_in("switcher", "ALT + W", switcher.close)
o.bind_in("switcher", "ALT + Q", switcher.close)
o.bind_in("switcher", "TAB", switcher.step(1), { repeating = true })
o.bind_in("switcher", "SHIFT + TAB", switcher.step(-1), { repeating = true })
-- Without Alt too, for when a click opened it.
for _, held in ipairs({ "ALT + ", "" }) do
  for key, direction in pairs(ARROWS) do
    o.bind_in("switcher", held .. key, function() switcher.move(direction) end, { repeating = true })
  end
  for number = 1, 9 do
    o.bind_in("switcher", held .. "code:" .. (number + 9), function() switcher.pick(number) end)
  end
  o.bind_in("switcher", held .. "A", switcher.toggle_all)
  o.bind_in("switcher", held .. "DELETE", switcher.close)
  o.bind_in("switcher", held .. "RETURN", switcher.finish)
  o.bind_in("switcher", held .. "ESCAPE", switcher.cancel)
end

-- The workspace layouts. Pressing the key that opened them goes to the next, and
-- letting go of its modifier chooses.
local layouts = o.layout_picker

o.bind("SUPER + L", "Choose workspace layout", layouts.open)

-- Without Super too, for when the keybindings menu opened it.
for _, held in ipairs({ "SUPER + ", "" }) do
  o.bind_in("layouts", held .. "SHIFT + L", layouts.step(-1), { repeating = true })
  o.bind_in("layouts", held .. "TAB", layouts.step(1), { repeating = true })
  o.bind_in("layouts", held .. "SHIFT + TAB", layouts.step(-1), { repeating = true })
  for key, direction in pairs(ARROWS) do
    o.bind_in("layouts", held .. key, function() layouts.move(direction) end, { repeating = true })
  end
  for number = 1, 10 do
    o.bind_in("layouts", held .. "code:" .. (number + 9), function() layouts.pick(number, true) end)
  end
  o.bind_in("layouts", held .. "RETURN", layouts.finish)
  o.bind_in("layouts", held .. "ESCAPE", layouts.cancel)
end
o.bind_in("layouts", "L", layouts.step(1), { repeating = true })

-- Every workspace at once. It stays until one is chosen.
local workspaces = o.overview

o.bind("SUPER + D", "Overview of the workspaces", workspaces.toggle)

for _, held in ipairs({ "", "SUPER + " }) do
  for key, direction in pairs(ARROWS) do
    o.bind_in("workspaces", held .. key, function() workspaces.move(direction) end, { repeating = true })
  end
  for number = 1, 10 do
    o.bind_in("workspaces", held .. "code:" .. (number + 9), function() workspaces.go_to(number) end)
  end
end
o.bind_in("workspaces", "PRIOR", function() workspaces.turn_page(-1) end, { repeating = true })
o.bind_in("workspaces", "NEXT", function() workspaces.turn_page(1) end, { repeating = true })
o.bind_in("workspaces", "SPACE", workspaces.peek)
o.bind_in("workspaces", "RETURN", workspaces.finish)
o.bind_in("workspaces", "ESCAPE", workspaces.cancel)

-- The whole of an Atlas or a Canvas, from Super + Z.
local overview = require("default.hypr.camera")

for key, direction in pairs(ARROWS) do
  o.bind_in("overview", key, function() overview.pick(direction) end, { repeating = true })
end
o.bind_in("overview", "RETURN", function() overview.go() end)
o.bind_in("overview", "ESCAPE", overview.toggle)
o.bind_in("overview", "mouse:272", overview.go_to_pointer)

-- The region of a screenshot or a recording.
for keys, mode in pairs({
  ["RETURN"] = "--take-window",
  ["CTRL + RETURN"] = "--take-fullscreen",
  ["TAB"] = "--select-window next",
  ["CTRL + TAB"] = "--select-window prev",
  ["LEFT"] = "--select-window left",
  ["RIGHT"] = "--select-window right",
  ["UP"] = "--select-window up",
  ["DOWN"] = "--select-window down",
}) do
  o.bind_in("region", keys, hl.dsp.exec_cmd("reynard-capture-region " .. mode))
end
