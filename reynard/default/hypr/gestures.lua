-- Touchpad gestures. See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Gestures/
--
-- Hyprland rejects a second gesture on the same fingers and direction, so
-- overriding one of these means unsetting it first:
--   hl.gesture({ fingers = 3, direction = "up", action = "unset" })
-- Or turn them all off with reynard_default_gestures = false in hyprland.lua.

-- Swipe through workspaces, empty ones included. Workspace switches aren't
-- animated, so the switch lands when the swipe ends rather than dragging the
-- workspace along under the fingers.
hl.gesture({ fingers = 3, direction = "left", action = function() hl.dispatch(hl.dsp.focus({ workspace = "r-1" })) end })
hl.gesture({ fingers = 3, direction = "right", action = function() hl.dispatch(hl.dsp.focus({ workspace = "r+1" })) end })

-- Push up for the AI console, and pull down for the Reynard menu.
hl.gesture({ fingers = 3, direction = "up", action = "special", workspace_name = "qconsole" })
hl.gesture({ fingers = 3, direction = "down", action = function() hl.dispatch(hl.dsp.global("reynard:menu.root")) end })

-- Four fingers take the active window along to the neighbouring workspace, or on
-- a Deck go through its cards.
hl.gesture({ fingers = 4, direction = "left", action = function() if not o.layouts.flip("r") then hl.dispatch(hl.dsp.window.move({ workspace = "r-1" })) end end })
hl.gesture({ fingers = 4, direction = "right", action = function() if not o.layouts.flip("l") then hl.dispatch(hl.dsp.window.move({ workspace = "r+1" })) end end })
hl.gesture({ fingers = 4, direction = "down", action = "fullscreen" })
hl.gesture({ fingers = 4, direction = "up", action = o.overview.rise() })

-- In the overview none of the others apply, for they would be done to a window
-- under it. Its pages follow the fingers sideways, and down zooms into the
-- workspace that is chosen. From a look inside one, up goes back to all of them.
-- To change one, set another in its place:
--   o.gesture_in("workspaces", { fingers = 4, direction = "down", action = "unset" })
for _, fingers in ipairs({ 3, 4 }) do
  o.gesture_in("workspaces", { fingers = fingers, direction = "horizontal", action = o.overview.swipe() })
  o.gesture_in("workspaces", { fingers = fingers, direction = "up", action = o.overview.step_back() })
  o.gesture_in("workspaces", { fingers = fingers, direction = "down", action = o.overview.sink() })
end

-- These layouts are driven from the touchpad, so none of the swipes above apply
-- on them. There, three fingers move the camera and pinch to zoom it, and four
-- step to the next window. A layout taken off the list has the swipes above
-- again. Without Roam, which moves the camera, they apply everywhere.
if hl.plugin and hl.plugin.roam then
  hl.plugin.roam.own_gestures("atlas", "canvas")
end
