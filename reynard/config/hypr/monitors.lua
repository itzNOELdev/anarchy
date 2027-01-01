-- Scale, resolution, refresh rate, rotation and arrangement are set from the
-- monitor panel in the top bar, and color, HDR, adaptive sync, mirroring and
-- turning a monitor off in Settings or with reynard display. They are saved for
-- each monitor in ~/.local/state/reynard/monitors. This file is for what those
-- don't cover, and it loads after Reynard's defaults. What a rule here sets for
-- a monitor it names wins over them; one for every monitor only decides where
-- nothing was chosen.
--
-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- List current monitors and supported resolutions with: hyprctl monitors all

-- Ignore the monitor panel's saved choices, so this file alone sets every
-- monitor, such as to keep the same setup in your dotfiles across machines.
-- The panel's changes then last only until Hyprland reloads. With the panel
-- off, match a monitor by its description rather than the port it's in:
-- hl.monitor({ output = "desc:Dell Inc. DELL U2723QE", mode = "preferred", position = "auto", scale = 1.5 })
-- reynard_monitor_panel_settings = false

-- Scale every monitor without a choice of its own (Reynard
-- starts each at the one that suits its size and resolution).
-- hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1.6 })

-- GTK and XWayland scale, a whole number (Reynard sets 2 until a scale is
-- chosen in the panel, then follows the lowest monitor scale).
-- hl.env("GDK_SCALE", "1")

-- Run a mode the panel doesn't offer: a resolution below 1080p or of another
-- shape, or a fast rate at a resolution other than the current one.
-- hl.monitor({ output = "DP-2", mode = "2560x1440@144", position = "auto", scale = 1.5 })

-- Variable refresh rate for every monitor without a choice of its own (0 = off, 1 = always, 2 = fullscreen only, 3 = fullscreen games/video).
-- hl.config({ misc = { vrr = 2 } })
