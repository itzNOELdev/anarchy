-- Switching windows. Letting go of the modifier it was opened with chooses.
local switcher = o.scatter

o.bind("ALT + TAB", "Switch windows", switcher.step(1), { repeating = true })
o.bind("ALT + SHIFT + TAB", "Switch windows backwards", switcher.step(-1), { repeating = true })

-- These work only while the windows are shown. The keys for closing a window and
-- moving the focus do what they always do there, to the one chosen.
o.bind_switcher("ALT + W", switcher.close)
o.bind_switcher("ALT + Q", switcher.close)

-- Without Alt too, for when a click opened it.
o.bind_switcher("TAB", switcher.step(1), { repeating = true })
o.bind_switcher("SHIFT + TAB", switcher.step(-1), { repeating = true })
for _, held in ipairs({ "ALT + ", "" }) do
  for key, direction in pairs({ LEFT = "l", RIGHT = "r", UP = "u", DOWN = "d" }) do
    o.bind_switcher(held .. key, function() switcher.move(direction) end, { repeating = true })
  end
  for number = 1, 9 do
    o.bind_switcher(held .. "code:" .. (number + 9), function() switcher.pick(number) end)
  end
  o.bind_switcher(held .. "A", switcher.toggle_all)
  o.bind_switcher(held .. "DELETE", switcher.close)
  o.bind_switcher(held .. "RETURN", switcher.finish)
  o.bind_switcher(held .. "ESCAPE", switcher.cancel)
end
