# Automation Hooks

Read this before setting up scripts that run on system events (theme changes,
updates, boot, low battery, etc.).

Hooks live in `~/.config/reynard/hooks/<name>.d/` — one directory per event,
holding any number of independent scripts. Install with
`reynard hook install <name> <script>` (copies the script in and makes it
executable). The runner also executes a flat `~/.config/reynard/hooks/<name>`
file first, if one exists.

```
~/.config/reynard/hooks/
├── battery-low.d/          # Low battery (percentage in $1)
├── font-set.d/             # After font change (font name in $1)
├── post-boot.d/            # After the desktop starts
├── post-update.d/          # Late in `reynard update`, after image, app, and service updates
└── theme-set.d/            # After theme change (theme slug in $1)
```

Example hook script:
```bash
#!/bin/bash
THEME_NAME=$1
echo "Theme changed to: $THEME_NAME"
# Add custom actions here
```

`post-update` runs inside `reynard update` as your user with your PATH after the bootc image upgrade, Flatpak/mise/Brew updates, and service restarts.
