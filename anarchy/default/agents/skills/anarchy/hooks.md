# Automation Hooks

Read this before setting up scripts that run on system events (theme changes,
updates, boot, low battery, etc.).

Hooks live in `~/.config/anarchy/hooks/<name>.d/` — one directory per event,
holding any number of independent scripts. Install with
`anarchy hook install <name> <script>` (copies the script in and makes it
executable). The runner also executes a flat `~/.config/anarchy/hooks/<name>`
file first, if one exists.

```
~/.config/anarchy/hooks/
├── battery-low.d/          # Low battery (percentage in $1)
├── font-set.d/             # After font change (font name in $1)
├── post-boot.d/            # After the desktop starts
├── post-update.d/          # Late in `anarchy update`, after packages, migrations and service restarts
├── pre-refresh-pacman.d/   # After `anarchy refresh pacman` re-syncs the package config, before it updates packages
└── theme-set.d/            # After theme change (theme slug in $1)
```

Example hook script:
```bash
#!/bin/bash
THEME_NAME=$1
echo "Theme changed to: $THEME_NAME"
# Add custom actions here
```

Both package hooks run as your user with your PATH. `post-update` runs inside `anarchy update`'s sudo authorization, so a hook that invokes `sudo` does not prompt again; it comes after the system packages, migrations and service restarts, and before mise tools, AUR packages and the boot-file check. `pre-refresh-pacman` runs inside `anarchy refresh pacman` (which channel switches and `anarchy reinstall` use, not `anarchy update`), right after it writes the new package config with sudo and before the package transaction, so custom repositories and `IgnorePkg` entries shape that transaction.
