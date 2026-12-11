# File System Layout

Albino stores files in three standard XDG directories.

## Configuration (`~/.config/albino/`)

User settings and persistent data.

```
~/.config/albino/
├── blueprints/              # Saved theme blueprints
│   └── *.json               # Individual blueprint files
├── custom/                  # Custom app templates
│   └── appname/             # One folder per app
│       └── template.ext     # Template files with color variables
├── theme/                   # Generated theme output
│   ├── backgrounds/         # Wallpaper copies
│   └── *.conf               # Processed config files
├── favorites.json           # Favorited wallpapers list
├── settings.json            # App preferences
└── wallhaven.json           # Wallhaven API key and settings
```

### Key Files

| File | Purpose |
|------|---------|
| `blueprints/*.json` | Saved color schemes with wallpaper reference |
| `settings.json` | Light mode, template toggles, adjustments |
| `wallhaven.json` | API key for NSFW content access |
| `favorites.json` | List of favorited wallpaper paths/URLs |

## Cache (`~/.cache/albino/`)

Temporary and regeneratable files.

```
~/.cache/albino/
├── thumbnails/              # Local wallpaper thumbnails
├── wallhaven-thumbs/        # Wallhaven preview images
├── color-cache/             # Extracted color palettes
└── processed-wallpaper-*.jpg  # Edited wallpapers
```

These files can be safely deleted to free disk space.

## Data (`~/.local/share/albino/`)

Permanent user data.

```
~/.local/share/albino/
└── wallpapers/          # Downloaded wallhaven wallpapers
```

Downloaded wallpapers are kept permanently for offline access.

## Anarchy Integration

On Anarchy, Albino writes a native, managed theme instead of linking its standalone output:

```text
~/.config/anarchy/themes/albino/
|-- .albino-managed
|-- colors.toml
|-- backgrounds/
|-- preview.png
`-- supported per-app overrides
```

Theme activation runs through `anarchy theme set albino`. Anarchy remains responsible for its authoritative runtime state in `~/.local/state/anarchy/current/`, generating application configs, changing the background, reloading applications, and running hooks.

The optional shell selectors are installed in:

```text
~/.config/anarchy/plugins/albino.wallpapers/
~/.config/anarchy/plugins/albino.blueprints/
```

Albino only replaces theme and plugin directories containing its ownership marker. Existing third-party directories are left untouched.

## Cleaning Up

**Safe to delete:**
- `~/.cache/albino/` - Thumbnails and processed images

**Keep:**
- `~/.config/albino/blueprints/` - Your saved themes
- `~/.local/share/albino/wallpapers/` - Downloaded wallpapers

**Reset all settings:**
```bash
rm -rf ~/.config/albino ~/.cache/albino ~/.local/share/albino
```
