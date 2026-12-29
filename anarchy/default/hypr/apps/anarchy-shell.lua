-- Window and layer rules for the Anarchy Quickshell surfaces. The
-- shell-wide bar / menu / popouts are layer-shell.

-- Keep the bar instant: no layer-shell fade/slide animation.
hl.layer_rule({ match = { namespace = "anarchy-bar" }, no_anim = true, animation = "none" })

-- The dock and keyboard-driven panels move in QML, and panels skip it when one
-- hands over to another, so a compositor animation on top would double it.
hl.layer_rule({ match = { namespace = "^(anarchy-keyboard-panel|anarchy-dock|anarchy-dock-preview)$" }, no_anim = true, animation = "none" })

-- The windows Alt + Tab scatters leave from where they are and land there again.
hl.layer_rule({ match = { namespace = "anarchy-scatter" }, no_anim = true, animation = "none" })
-- The overview of the workspaces begins and ends as the desktop itself.
hl.layer_rule({ match = { namespace = "anarchy-overview" }, no_anim = true, animation = "none" })
hl.layer_rule({ match = { namespace = "^anarchy-(zones|snap)$" }, no_anim = true, animation = "none" })

-- Overlays fade in and out, never slide. They unmap the moment they close, so
-- the keyboard is free at once and Hyprland fades their last frame; the shell
-- only grows the card in (shell/Ui/OverlayWindow.qml).
hl.layer_rule({ match = { namespace = "^(anarchy-menu|anarchy-image-selector|anarchy-emojis|anarchy-clipboard|anarchy-osd|anarchy-reminders|anarchy-network-qr|anarchy-dock-apps|anarchy-jill|anarchy-layout-picker|anarchy-zones-editor)$" }, animation = "fade" })

-- A boot intro hands the desktop between Pelt's video layer and the shell's
-- background layer. The media fades itself, so a compositor fade on either
-- layer only dips the screen toward the empty desktop during the handoff.
hl.layer_rule({ match = { namespace = "^(anarchy-background|pelt-background)$" }, no_anim = true, animation = "none" })

-- The shutdown cover fades itself into the Plymouth logo before poweroff/reboot.
hl.layer_rule({ match = { namespace = "anarchy-shutdown" }, no_anim = true, animation = "none" })

-- The restart cover is a still of the screen it covers and fades itself out.
hl.layer_rule({ match = { namespace = "anarchy-restart-cover" }, no_anim = true, animation = "none" })

-- Dev gallery is the main shell workbench; open it maximized like
-- SUPER+ALT+F so component previews have the whole workspace.
o.window({ class = "^org.quickshell$", title = "^Anarchy shell – dev gallery$" }, { maximize = true })
