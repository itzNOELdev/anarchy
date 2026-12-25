# File System Layout

Albino stores its files in standard XDG directories and writes native theme bundles into Anarchy's user themes directory.

## Configuration (`~/.config/albino/`)

Persistent user settings, blueprints, custom templates, and IPC state:

```text
~/.config/albino/
├── blueprints/              # Saved theme blueprint JSON files
├── custom/                  # Template overrides and custom app folders
│   ├── colors.v4.toml       # Optional template override
│   └── appname/             # Custom app with config.json, template, post-apply.sh
├── theme/                   # Rendered custom app outputs and --generate --no-apply output
├── favorites.json           # Favorited wallpaper paths and URLs
├── settings.json            # Wallpaper folder and Neovim theme
├── tags.json                # User labels assigned to wallpapers
├── wallhaven.json           # Wallhaven API key and search filter settings
├── previous-anarchy-theme   # Last non-Albino Anarchy theme for Revert
├── albino.sock              # Active GUI IPC socket, mode 0600
└── albino.sock.pid          # PID of the running GUI instance
```

### Key Files

| File | Purpose |
|------|---------|
| `blueprints/*.json` | Saved themes with palette, wallpaper, adjustments, and overrides |
| `settings.json` | Wallpaper folder and Neovim theme |
| `wallhaven.json` | Wallhaven API key and filter preferences |
| `favorites.json` | Favorited local and remote wallpapers |
| `tags.json` | Custom wallpaper labels |

## Cache (`~/.cache/albino/`)

Temporary and regeneratable files:

```text
~/.cache/albino/
├── thumbnails/              # Local wallpaper thumbnails
├── previews/                # 800 px previews for the shell wallpaper selector
├── wallhaven-thumbs/        # Cached Wallhaven thumbnails
├── color-cache/             # Cached extracted palettes
├── blur/                    # Cached heavy-blur wallpaper variants
├── filtered/                # Wallpapers edited in Edit image
└── web-imports/             # Files downloaded by albino:// links and URL imports
```

You can delete `~/.cache/albino/` safely to free disk space.

## Data (`~/.local/share/albino/`)

Permanent user data and background rollback copies:

```text
~/.local/share/albino/
├── wallpapers/              # Downloaded Wallhaven and GitHub wallpapers
└── background-recovery/     # Temporary snapshots used if theme activation fails
```

## Anarchy Integration

Albino writes managed theme bundles into `~/.config/anarchy/themes/`:

```text
~/.config/anarchy/themes/albino/
├── .albino-managed
├── colors.toml
├── backgrounds/
├── preview.png
└── supported per-app override files
```

Named themes saved with **Save as new folder…** or `albino://apply?as_anarchy_theme=<name>` use the same bundle structure at `~/.config/anarchy/themes/<name>/`.

Theme activation runs through `anarchy theme set`. Anarchy owns `~/.local/state/anarchy/current/`, generates app configs, switches the background, reloads apps, and runs Anarchy theme hooks.

Optional shell plugins install into:

```text
~/.config/anarchy/plugins/albino.wallpapers/
~/.config/anarchy/plugins/albino.blueprints/
```

Albino replaces only theme and plugin folders that contain its ownership marker.

## Cleaning Up

- **Safe to delete:** `~/.cache/albino/`
- **Keep:** `~/.config/albino/blueprints/`, `~/.config/albino/custom/`, and `~/.local/share/albino/wallpapers/`

To reset all Albino configuration and cache:

```bash
rm -rf ~/.config/albino ~/.cache/albino ~/.local/share/albino
```
