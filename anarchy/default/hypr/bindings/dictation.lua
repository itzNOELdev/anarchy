-- Dictation keys are bound only while dictation is on and installed, so turning
-- it off frees Right Alt (AltGr) and Alt + Space. Personal bindings.lua
-- dictation keys use the same check. Tiny starts no dictation daemon.
local paths = require("default.hypr.paths")

function o.dictation_enabled()
  if o.tiny() or o.cmd_missing("voxtype") then
    return false
  end

  local off = io.open(paths.home .. "/.local/state/anarchy/toggles/dictation-off", "r")
  if off then
    off:close()
  end
  return not off
end

if o.dictation_enabled() then
  o.bind("ALT + SPACE", "Toggle dictation", "anarchy-dictation toggle")
  -- A modifier's mask changes between its press and release. Match the keysym
  -- independently of that mask.
  local hold = { ignore_mods = true }
  local keys = { "ALT + Alt_R" }

  -- Where Right Alt types characters as AltGr, it records only once held alone
  -- past the repeat delay, which any other key cancels. Hyprland resolves binds
  -- against the first layout, so Right Alt is ISO_Level3_Shift when an AltGr
  -- layout leads and Alt_R when one sits behind US. The press half doesn't
  -- consume the key, or AltGr + 2 would be a partial match that swallows the 2.
  if require("default.hypr.keyboard").altgr() then
    hold.long_press, hold.non_consuming = true, true
    table.insert(keys, "ISO_Level3_Shift")
  end

  for _, key in ipairs(keys) do
    o.bind_hold(key, "Start dictation (push-to-talk)", "anarchy-dictation start", "Stop dictation (push-to-talk)", "anarchy-dictation stop", hold)
  end
end
