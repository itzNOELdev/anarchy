-- Touchpad gestures. See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Gestures/
--
-- Hyprland rejects a second gesture on the same fingers and direction, so
-- overriding one of these means unsetting it first:
--   hl.gesture({ fingers = 3, direction = "up", action = "unset" })
-- Or turn them all off with anarchy_default_gestures = false in hyprland.lua.

-- Swipe through workspaces, empty ones included. Workspace switches aren't
-- animated, so the switch lands when the swipe ends rather than dragging the
-- workspace along under the fingers.
hl.gesture({ fingers = 3, direction = "left", action = function() hl.dispatch(hl.dsp.focus({ workspace = "r-1" })) end })
hl.gesture({ fingers = 3, direction = "right", action = function() hl.dispatch(hl.dsp.focus({ workspace = "r+1" })) end })

-- Push up for the AI console, and pull down for the Anarchy menu.
hl.gesture({ fingers = 3, direction = "up", action = "special", workspace_name = "qconsole" })
hl.gesture({ fingers = 3, direction = "down", action = function() hl.dispatch(hl.dsp.global("anarchy:menu.root")) end })

-- Four fingers take the active window along to the neighbouring workspace, on a
-- Deck go through its cards, and in the overview turn its pages.
hl.gesture({ fingers = 4, direction = "left", action = function() if not o.overview.swipe(1) and not o.layouts.flip("r") then hl.dispatch(hl.dsp.window.move({ workspace = "r-1" })) end end })
hl.gesture({ fingers = 4, direction = "right", action = function() if not o.overview.swipe(-1) and not o.layouts.flip("l") then hl.dispatch(hl.dsp.window.move({ workspace = "r+1" })) end end })
hl.gesture({ fingers = 4, direction = "down", action = "fullscreen" })
hl.gesture({ fingers = 4, direction = "up", action = function() o.overview.toggle() end })

-- These layouts are driven from the touchpad, so none of the swipes above apply
-- on them. There, three fingers move the camera and pinch to zoom it, and four
-- step to the next window. A layout taken off the list has the swipes above
-- again. Without Roam, which moves the camera, they apply everywhere.
if hl.plugin and hl.plugin.roam then
  hl.plugin.roam.own_gestures("atlas", "canvas")
end
