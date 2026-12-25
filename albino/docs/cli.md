# Command Line Interface

Albino provides a CLI for scripting, automation, and headless theme management.

## Quick Reference

```bash
# List saved themes
albino --list-blueprints

# Apply a saved theme
albino --apply-blueprint "my-theme"

# Generate and apply a theme from an image
albino --generate ~/Wallpapers/sunset.jpg

# Import a Base16 scheme
albino --import-base16 ~/themes/dracula.yaml

# Import a colors.toml file
albino --import-colors-toml ~/themes/colors.toml

# Upgrade a non-package install
```

## Open an Image in the Window

To make a theme from an image that you have, give its path to `albino`:

```bash
albino ~/Pictures/sunset.jpg
albino "photos/green hills.png"
```

The window opens on the Editor with that image as the wallpaper, the same as after a file drop. If Albino is open, the image opens in that window, and the window gets the focus. No second window opens.

- Albino opens `.jpg`, `.jpeg`, `.png`, `.gif`, `.bmp`, and `.webp` files, 1 image at a time.
- For a missing file, a file that you cannot read, a folder, or another file type, the command prints the reason and exits with code `1`.
- A command word such as `status` is always a command, also when a file has the same name.
- A file manager offers Albino in `Open With` for the 5 file types. The default app does not change on a standard Anarchy system.
- `albino` with no argument gives the focus to the open window.

## Theme Generation

### Generate Theme

Extract colors from an image and apply the theme through Anarchy:

```bash
albino --generate /path/to/wallpaper.jpg
```

| Option | Description |
|--------|-------------|
| `--light-mode` | Generate a light theme instead of a dark theme |
| `--extract-mode MODE` | Select one of the 23 extraction modes |
| `--no-apply` | Render template files without activating the theme |
| `--output PATH` | Custom output folder for `--no-apply`, default `~/.config/albino/theme` |
| `--no-zed` | Skip Zed output when using `--no-apply` |
| `--no-vscode` | Skip VS Code output when using `--no-apply` |
| `--no-neovim` | Skip Neovim output |

Run `albino --list-modes` to list all 23 extraction modes:

- **Auto:** `normal`
- **Style:** `pastel`, `muted`, `bright`, `colorful`, `material`
- **Color Theory:** `monochromatic`, `analogous`, `complementary`, `triadic`, `split-complementary`, `tetradic`
- **Mood:** `fire`, `ocean`, `forest`, `earthtone`, `neon`, `sunset`, `vaporwave`, `midnight`, `aurora`
- **Practical:** `high-contrast`, `duotone`

Examples:

```bash
# Light theme with pastel colors
albino --generate ~/wallpaper.jpg --light-mode --extract-mode pastel

# Generate files without applying
albino --generate ~/wallpaper.jpg --no-apply --output ~/my-themes/generated
```

## Blueprint Management

### List Blueprints

```bash
albino --list-blueprints
albino --list-blueprints --json
```

### Show Blueprint

```bash
albino --show-blueprint "Nord"
albino --show-blueprint "Nord" --json
```

### Apply Blueprint

```bash
albino --apply-blueprint "Nord"
```

### Delete Blueprint

```bash
albino --delete-blueprint "Old Theme"
```

### Export Blueprint

```bash
albino --export-blueprint "Nord"
albino --export-blueprint "Nord" --output ~/themes/nord.json
```

## Imports

All import commands accept either a local file path or a public `https://` URL.

### Import Blueprint

```bash
albino --import-blueprint "/path/to/theme.json"
albino --import-blueprint "https://example.com/blueprint.json" --auto-apply
```

### Import Base16 Scheme

```bash
albino --import-base16 /path/to/scheme.yaml
albino --import-base16 /path/to/scheme.yaml --wallpaper ~/wallpaper.jpg --light-mode
```

See [Base16 Schemes](base16.md) for the bundled 374 presets, YAML format, and color mapping.

### Import colors.toml

```bash
albino --import-colors-toml /usr/share/anarchy/themes/tokyo-night/colors.toml
albino --import-colors-toml ~/themes/colors.toml --wallpaper ~/wallpaper.jpg --light-mode
```

Albino accepts both Anarchy v4 semantic `colors.toml` files and legacy `color0` to `color15` files.

### Handle `albino://` Links

```bash
albino --handle-url 'albino://apply?colors=https://example.com/colors.toml&wallpaper=https://example.com/wp.jpg'
```

See [Web Handler](web-handler.md) for all link parameters.

## Open GUI at a Specific Screen

Launch the GUI directly at a named screen or tab:

```bash
albino --tab <name>
```

| Name | Destination |
|------|-------------|
| `editor` | **Editor** screen |
| `wallhaven`, `github`, `local`, `favorites` | **Wallpapers** screen on that source |
| `blueprints`, `system` | **Library** screen on that tab |
| `settings`, `about` | **Settings** screen |

## Color Utilities

These commands work with colors and need no running GUI. Each color is `#rrggbb` or `#rgb`, with an optional `#`. An invalid color stops the command with exit code `1`.

```bash
# All representations of a hex color
albino --color-info "#7cd480" --json

# Convert between formats: rgb, hsl, oklab, oklch
albino --color-convert "#7cd480" --to oklch

# WCAG contrast ratio and AA/AAA grading
albino --contrast "#0a180a" "#a5baa7"

# Run the 12-step adjustment pipeline on one color
albino --adjust-color "#7cd480" --vibrance 20 --saturation -10

# Darken or lighten in RGB
albino --darken "#7cd480" 70
albino --lighten "#7cd480" 20
```

Adjustment flags: `--vibrance`, `--saturation`, `--contrast`, `--brightness`, `--shadows`, `--highlights`, `--hue-shift`, `--temperature`, `--tint`, `--gamma`, `--black-point`, and `--white-point`.

## Palette Operations

A palette is a JSON array of colors or a saved blueprint name. Each color in an array is `#rrggbb` or `#rgb`, with an optional `#`. An invalid color stops the command with exit code `1`.

```bash
# Read-only extraction from a wallpaper
albino --extract-palette ~/wallpaper.jpg --extract-mode pastel --light-mode --json

# Full 16-color palette from one base color
albino --palette-from-color "#7cd480"

# Gradient between two colors, default 16 steps
albino --gradient "#0a180a" "#bed3c0" --steps 8

# Adjust a palette JSON array or saved blueprint
albino --adjust-palette "Nord" --temperature 15

# Analyze contrast, light or dark mode, and monochrome detection
albino --palette-info "Nord" --json
```

## Inspection

```bash
albino --list-apps --json
albino --list-modes --json
albino --show-variables ~/wallpaper.jpg --json
albino --current-theme --json
albino --preview-template kitty ~/wallpaper.jpg
```

`--current-theme` reads the active Anarchy theme at `~/.local/state/anarchy/current/theme/colors.toml`.

## Wallpapers and Favorites

```bash
# Search Wallhaven metadata
albino --search-wallhaven "dark forest" --sorting relevance --purity 100 --at-least 1920x1080 --json

# Search and download small thumbnails to cache
albino --wallhaven-thumbs "mountains" --pages 2 --json

# Show metadata or download a full Wallhaven image by ID or URL
albino --wallhaven-info j3qv85 --json
albino --wallhaven-download j3qv85

# List local wallpapers or pick one at random
albino --list-wallpapers --with-previews --json
albino --random-wallpaper

# Manage favorites
albino --list-favorites --json
albino --toggle-favorite ~/Wallpapers/forest.jpg
albino --is-favorite ~/Wallpapers/forest.jpg
```

Wallhaven search options:

| Option | Description |
|--------|-------------|
| `--page N` | Starting page number, default `1` |
| `--pages N` | Number of consecutive pages for `--wallhaven-thumbs`. `meta.current_page` is the first of these pages |
| `--categories 111` | Bitmask for General, Anime, and People |
| `--purity 100` | Bitmask for SFW, Sketchy, and NSFW |
| `--sorting MODE` | `date_added`, `relevance`, `random`, `views`, `favorites`, or `toplist` |
| `--order DIR` | `desc` or `asc` |
| `--at-least WxH` | Minimum resolution such as `1920x1080` |
| `--resolution WxH` | Exact resolution such as `5120x1440` |
| `--colors HEX` | 6-digit hex color without `#` |

## Remote Control

When the GUI is running, bare subcommands control it over `~/.config/albino/albino.sock`:

```bash
albino status
albino extract ~/wallpaper.jpg
albino set-color 4 "#53ba97"
albino adjust --vibrance 20
albino set-mode pastel
albino toggle-light-mode
albino apply
albino load-blueprint "Nord"
albino apply-blueprint "Nord"
albino list-blueprints
albino set-wallpaper ~/wall.jpg
albino get-variables
```

See [Remote Control](remote-control.md) for the full IPC protocol.

## Scripting Examples

### Hyprland Keybinds

Add to `~/.config/hypr/bindings.conf`:

```conf
bind = SUPER ALT, W, exec, anarchy-shell shell toggle albino.wallpapers '{}'
bind = SUPER ALT, B, exec, anarchy-shell shell toggle albino.blueprints '{}'
bind = SUPER ALT, T, exec, albino --generate "$(readlink -f ~/.local/state/anarchy/current/background)"
```

### Random Wallpaper Theme

```bash
#!/bin/bash
wallpaper=$(albino --random-wallpaper)
albino --generate "$wallpaper"
```

## Exit Codes

| Code | Meaning |
|------|---------|
| `0` | Success |
| `1` | Error or unsupported Anarchy version |

## Environment Variables

- `XDG_CONFIG_HOME` controls `~/.config/albino/`.
- `XDG_CACHE_HOME` controls `~/.cache/albino/`.
- `XDG_DATA_HOME` controls `~/.local/share/albino/`.
- `ALBINO_EXTRA_THEME_DIRS` is a colon-separated list of extra theme roots scanned before `~/.config/anarchy/themes`, `$ANARCHY_PATH/themes`, and `~/.config/themes` for the `System themes` tab in **Library**.

```bash
ALBINO_EXTRA_THEME_DIRS="$HOME/dotfiles/themes:$HOME/work/themes" albino
```
