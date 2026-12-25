# Remote Control (IPC)

Control a running Albino instance from another terminal, a shell script, or an AI coding assistant.

When Albino starts, it listens on a Unix domain socket at `~/.config/albino/albino.sock`. CLI subcommands connect to this socket to send commands and receive state back.

## Quick Start

```sh
# Check what the editor currently has
albino status

# Load a wallpaper and extract colors into the editor
albino extract ~/Wallpapers/forest.jpg

# Adjust the palette (moves the sliders in the `Adjust` tab)
albino adjust --vibrance 20 --contrast 10

# Apply the current theme to the system
albino apply
```

## Editor Commands

These commands control the running GUI editor in real time. The palette grid, sliders, and wallpaper preview all update instantly.

### Status

```sh
albino status              # human-readable
albino status --json       # machine-readable
```

Returns the current palette (16 colors), extraction mode, light/dark mode, and wallpaper path.

### Extract Colors

Load a wallpaper into the editor and extract its palette:

```sh
albino extract /path/to/wallpaper.jpg
albino extract /path/to/wallpaper.jpg --mode pastel
albino extract /path/to/wallpaper.jpg --mode analogous --light-mode
```

### Set Individual Color

Change a single color in the palette grid by index (0-15):

```sh
albino set-color 0 "#0a180a"    # background
albino set-color 4 "#53ba97"    # blue slot
albino set-color 7 "#a5baa7"    # foreground
```

### Set Entire Palette

Replace all 16 colors at once with a JSON array:

```sh
albino set-palette '["#0a180a","#a8ad42","#7cd480","#a0c877","#53ba97","#7cc094","#8fd7b0","#a5baa7","#39513c","#a8ad42","#7cd480","#a0c877","#53ba97","#7cc094","#8fd7b0","#bed3c0"]'
```

### Adjust Palette

Apply adjustment sliders to the palette. Values work the same as the sliders in the `Adjust` tab in the GUI. Adjustments are always applied to the base palette (non-destructive), so calling `--vibrance 10` then `--vibrance 20` gives you vibrance 20, not 30.

```sh
albino adjust --vibrance 20
albino adjust --saturation -10 --contrast 15
albino adjust --temperature 30 --tint -5
albino adjust --brightness 10 --shadows 5 --highlights -5
albino adjust --hue-shift 45
albino adjust --gamma 1.2 --black-point 5 --white-point -3
```

All 12 adjustment flags:

| Flag | Range | Description |
|------|-------|-------------|
| `--vibrance` | -100 to 100 | Additive saturation boost |
| `--saturation` | -100 to 100 | Multiplicative saturation |
| `--contrast` | -100 to 100 | Expand/compress lightness around midpoint |
| `--brightness` | -100 to 100 | Shift lightness up or down |
| `--shadows` | -100 to 100 | Adjust dark colors only (L < 30) |
| `--highlights` | -100 to 100 | Adjust light colors only (L > 70) |
| `--hue-shift` | -180 to 180 | Rotate all hues |
| `--temperature` | -100 to 100 | Warm (positive) or cool (negative) |
| `--tint` | -100 to 100 | Magenta (positive) or green (negative) |
| `--gamma` | 0.1 to 3.0 | Gamma correction (default 1.0) |
| `--black-point` | -50 to 50 | Raise or lower the black floor |
| `--white-point` | -50 to 50 | Lower or raise the white ceiling |

### Set Extraction Mode

```sh
albino set-mode pastel
albino set-mode colorful
```

### Toggle Light/Dark Mode

```sh
albino toggle-light-mode
```

### Set Wallpaper

Change the wallpaper path without extracting colors:

```sh
albino set-wallpaper /path/to/wallpaper.jpg
```

### Apply Theme

Apply the current editor state to the system (generates templates, symlinks, restarts apps):

```sh
albino apply
```

### Blueprints

```sh
albino load-blueprint "Nord"       # load into editor
albino apply-blueprint "Nord"      # apply directly to system
albino list-blueprints             # list available blueprints
```

## Headless CLI Commands

These commands work without a running Albino GUI. They are useful for scripts, pipelines, and AI tools that need color data without side effects.

All headless commands support `--json` for machine-readable output.

### Color Utilities

```sh
# Get all representations of a color
albino --color-info "#7cd480"
albino --color-info "#7cd480" --json

# Convert between formats
albino --color-convert "#7cd480" --to hsl
albino --color-convert "#7cd480" --to oklch

# Check WCAG contrast ratio
albino --contrast "#0a180a" "#a5baa7"

# Adjust a single color
albino --adjust-color "#7cd480" --vibrance 20 --saturation -10

# Darken or lighten
albino --darken "#7cd480" 70
albino --lighten "#7cd480" 20
```

### Palette Operations

```sh
# Extract palette from wallpaper (read-only, no side effects)
albino --extract-palette ~/wallpaper.jpg
albino --extract-palette ~/wallpaper.jpg --extract-mode pastel --json

# Generate palette from a single color
albino --palette-from-color "#7cd480"

# Generate a gradient
albino --gradient "#0a180a" "#bed3c0"
albino --gradient "#0a180a" "#bed3c0" --steps 8

# Adjust an entire palette
albino --adjust-palette '["#0a180a","#a8ad42","#7cd480"]' --vibrance 20

# Analyze a palette
albino --palette-info '["#0a180a","#a8ad42","#7cd480","#a0c877","#53ba97","#7cc094","#8fd7b0","#a5baa7","#39513c","#a8ad42","#7cd480","#a0c877","#53ba97","#7cc094","#8fd7b0","#bed3c0"]'
```

Palette arguments accept either a JSON array or a blueprint name:

```sh
albino --palette-info "Nord"
```

### Blueprint Management

```sh
albino --list-blueprints
albino --show-blueprint "Nord"
albino --show-blueprint "Nord" --json
albino --delete-blueprint "Old Theme"
albino --export-blueprint "Nord"
albino --export-blueprint "Nord" --output ~/themes/nord.json
```

### Inspection

```sh
# List supported applications
albino --list-apps

# List extraction modes with descriptions
albino --list-modes

# Show all template variables for a source
albino --show-variables ~/wallpaper.jpg
albino --show-variables "Nord" --json

# Show the currently applied theme
albino --current-theme
albino --current-theme --json

# Preview what a specific app template would look like
albino --preview-template kitty ~/wallpaper.jpg
albino --preview-template alacritty "Nord"
```

### Wallpapers

```sh
albino --list-wallpapers
albino --random-wallpaper
albino --search-wallhaven "dark forest" --sorting relevance
albino --search-wallhaven "mountains" --purity 100 --at-least 1920x1080 --json
```

### Favorites

```sh
albino --list-favorites
albino --toggle-favorite ~/Wallpapers/forest.jpg
albino --is-favorite ~/Wallpapers/forest.jpg
```

## JSON Output

All commands support `--json` for machine-readable output. This is the primary interface for AI tools and scripts.

```sh
albino status --json
```

```json
{
  "ok": true,
  "palette": ["#0a180a", "#a8ad42", ...],
  "light_mode": false,
  "mode": "normal",
  "wallpaper": "/home/user/Wallpapers/forest.jpg"
}
```

Error responses:

```json
{"error": "blueprint not found"}
```

## IPC Protocol

The protocol is newline-delimited JSON over a Unix domain socket. Each request is a single JSON object followed by a newline. The server responds with a single JSON object followed by a newline.

### Request Format

```json
{"cmd": "status"}
{"cmd": "extract", "path": "/path/to/wallpaper.jpg", "mode": "pastel"}
{"cmd": "set-color", "index": 4, "value": "#53ba97"}
{"cmd": "adjust", "vibrance": 20, "contrast": 10}
{"cmd": "set-palette", "palette": ["#0a180a", ...]}
{"cmd": "apply"}
{"cmd": "load-blueprint", "name": "Nord"}
{"cmd": "toggle-light-mode"}
```

### Response Format

```json
{"ok": true, "palette": [...], "light_mode": false, "mode": "normal", "wallpaper": "..."}
{"ok": true}
{"ok": false, "error": "blueprint not found"}
```

## Socket Details

- **Path:** `~/.config/albino/albino.sock`
- **PID file:** `~/.config/albino/albino.sock.pid`
- **Permissions:** `0600` (owner only)
- **Created:** when the GUI starts
- **Removed:** when the GUI exits cleanly
- **Stale detection:** if Albino crashes, the next instance detects the stale socket via the PID file and cleans it up automatically

## Using with AI Assistants

Albino's CLI and IPC are designed to be used by AI coding assistants like Claude Code. An AI agent can:

- Query the current theme state with `albino status --json`
- Extract and analyze palettes from wallpapers without opening the GUI
- Adjust colors programmatically using perceptual color science (OKLab/OKLCH)
- Control the running editor in real time (change colors, move sliders, apply themes)
- Check accessibility compliance with `albino --contrast`
- Build complete themes from scratch using `--palette-from-color` or `--gradient`

### Example: AI-driven theme creation

```sh
# Extract colors from a wallpaper
albino extract ~/Wallpapers/sunset.jpg

# Check the result
albino status --json

# Boost warmth and vibrancy
albino adjust --temperature 15 --vibrance 10

# Verify contrast is accessible
albino --contrast "#1a1a2e" "#e0d4c8"

# Apply when satisfied
albino apply
```

### Example: Headless palette analysis

```sh
# Get color info in all formats
albino --color-info "#7cd480" --json

# Analyze a full palette
albino --palette-info "My Blueprint" --json

# Check which apps are supported
albino --list-apps --json
```

## Error Handling

If Albino is not running:

```
$ albino status
albino is not running (no socket at /home/user/.config/albino/albino.sock)
```

If a command fails:

```
$ albino load-blueprint "nonexistent"
Error: blueprint "nonexistent" not found
```

## Scripting Examples

```sh
# Extract and apply in one go
albino extract ~/wallpaper.jpg && albino apply

# Random wallpaper theme
albino extract "$(albino --random-wallpaper)" && albino apply

# Warm up the current palette
albino adjust --temperature 20 --vibrance 5

# Export current theme for sharing
albino --current-theme --json > my-theme.json
```
