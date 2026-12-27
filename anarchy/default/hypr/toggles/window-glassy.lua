-- Frosted glass from the glassy Starship (#14726): whatever is behind a
-- see-through window or shell surface is blurred. anarchy-theme-set-glass has
-- the terminals and GTK apps that must ask for that blur do so.
require("default.hypr.glass")()

-- Every window fades as a whole, since most apps draw their backgrounds solid.
-- GTK apps, such as Nautilus, get their blur from the backdrop-filter Glassy
-- adds to the user's gtk.css. Floating workspaces leave their opacity to this.
o.window(".*", { opacity = o.mode_opacity })
o.solid_terminals()

hl.layer_rule({
  match = { namespace = "^(anarchy-bar|anarchy-menu|anarchy-notifications|anarchy-osd|anarchy-polkit|anarchy-reminders|anarchy-clipboard|anarchy-emojis|anarchy-image-selector|anarchy-jill|anarchy-keyboard-panel|anarchy-network-qr)$" },
  blur = true,
  ignore_alpha = 0.3,
})
