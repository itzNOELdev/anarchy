-- Keep only your personal keybinding overrides here. Add new bindings with
-- o.bind or replace defaults with o.rebind.

-- See current bindings and descriptions:
--   anarchy menu keybindings --print

-- To disable every Anarchy default binding, set this in
-- hypr/early.lua, then add only the bindings you want below:
--   anarchy_default_bindings = false

-- Add a new binding. xdg-terminal-exec opens the default terminal.
-- o.bind("SUPER + SHIFT + R", "SSH", "xdg-terminal-exec -e ssh your-server")

-- Change an existing binding. o.rebind takes the same arguments as o.bind.
-- This example replaces the default file manager with Flea.
-- o.rebind("SUPER + SHIFT + F", "File manager", { launch = "flea" })

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Change a key that works only while something is shown over the windows, such as
-- Alt + Tab's windows. $ANARCHY_PATH/default/hypr/bindings/views.lua has them all.
-- o.unbind_in("switcher", "ALT + Q")
-- o.bind_in("switcher", "ALT + X", o.scatter.close)

-- Logitech MX Keys examples:
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, { panel = "anarchy.emojis" })
