# Toasts stack newest-on-top, so the theme invitation goes first to sit below
# the keybindings one.
anarchy-notification-send -u critical -g 󰸌 "$(anarchy-i18n firstRun.themeTitle)" \
  "$(anarchy-i18n firstRun.themeBody)" \
  --exec anarchy-shell shell summon anarchy.image-picker '{"source":"themes"}'

# The catalog entry holds a real newline, not a literal \n: the card renders the
# body as it arrives, and elides past three lines.
anarchy-notification-send -u critical -g  "$(anarchy-i18n firstRun.keybindingsTitle)" \
  "$(anarchy-i18n firstRun.keybindingsBody)" \
  --exec anarchy-menu-keybindings
