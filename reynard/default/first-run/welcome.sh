# Toasts stack newest-on-top, so the theme invitation goes first to sit below
# the keybindings one.
reynard-notification-send -u critical -g 󰸌 "$(reynard-i18n firstRun.themeTitle)" \
  "$(reynard-i18n firstRun.themeBody)" \
  --exec reynard-shell shell summon reynard.image-picker '{"source":"themes"}'

# The catalog entry holds a real newline, not a literal \n: the card renders the
# body as it arrives, and elides past three lines.
reynard-notification-send -u critical -g  "$(reynard-i18n firstRun.keybindingsTitle)" \
  "$(reynard-i18n firstRun.keybindingsBody)" \
  --exec reynard-menu-keybindings
