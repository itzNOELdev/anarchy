# Remote Control

Control a running Albino GUI from another terminal, a shell script, or an AI coding assistant over a Unix domain socket at `~/.config/albino/albino.sock`.

## Quick Start

```bash
# Inspect current editor state
albino status

# Load a wallpaper and extract colors
albino extract ~/Wallpapers/forest.jpg

# Move sliders in the Adjust tab
albino adjust --vibrance 20 --contrast 10

# Apply the active theme through Anarchy
albino apply
```

## Editor IPC Subcommands

Bare subcommands without a `--` prefix connect to the running GUI and update the editor immediately.

### Status

```bash
albino status
albino status --json
```

Returns the 16-color palette, extraction mode, light or dark mode, and wallpaper path.

### Extract Colors

```bash
albino extract /path/to/wallpaper.jpg
albino extract /path/to/wallpaper.jpg --mode pastel
albino extract /path/to/wallpaper.jpg --mode analogous --light-mode
```

### Set Color or Full Palette

```bash
albino set-color 0 "#0a180a"
albino set-color 4 "#53ba97"
albino set-palette '["#0a180a","#a8ad42","#7cd480","#a0c877","#53ba97","#7cc094","#8fd7b0","#a5baa7","#39513c","#a8ad42","#7cd480","#a0c877","#53ba97","#7cc094","#8fd7b0","#bed3c0"]'
```

### Adjust Palette

Adjustments are non-destructive and apply to the base palette, matching the `Adjust` tab in the GUI:

```bash
albino adjust --vibrance 20
albino adjust --saturation -10 --contrast 15
albino adjust --temperature 30 --tint -5
albino adjust --brightness 10 --shadows 5 --highlights -5
albino adjust --hue-shift 45
albino adjust --gamma 1.2 --black-point 5 --white-point -3
```

| Flag | Range | Description |
|------|-------|-------------|
| `--vibrance` | -50 to 50 | Selective saturation boost |
| `--saturation` | -100 to 100 | Overall saturation scale |
| `--contrast` | -30 to 30 | Lightness contrast |
| `--brightness` | -30 to 30 | Overall lightness shift |
| `--shadows` | -50 to 50 | Dark tones shift |
| `--highlights` | -50 to 50 | Bright tones shift |
| `--hue-shift` | -180 to 180 | Hue rotation in degrees |
| `--temperature` | -50 to 50 | Warm or cool shift |
| `--tint` | -50 to 50 | Green or magenta shift |
| `--gamma` | 0.5 to 2.0 | Gamma curve |
| `--black-point` | -30 to 30 | Black floor adjustment |
| `--white-point` | -30 to 30 | White ceiling adjustment |

### Mode, Wallpaper, Variables, and Apply

```bash
albino set-mode pastel
albino toggle-light-mode
albino set-wallpaper /path/to/wallpaper.jpg
albino get-variables --json
albino apply
```

`albino apply` writes the native Anarchy theme bundle to `~/.config/anarchy/themes/albino/`, renders custom app folders in `~/.config/albino/custom/`, activates the theme with `anarchy theme set albino`, and starts any custom `post-apply.sh` scripts after activation succeeds.

### Blueprints

```bash
albino list-blueprints --json
albino load-blueprint "Nord"
albino apply-blueprint "Nord"
```

## Headless Commands for Automation

Commands with `--` run without a GUI and support `--json`. See [CLI Reference](cli.md) for the full list.

```bash
albino --color-info "#7cd480" --json
albino --contrast "#0a180a" "#a5baa7" --json
albino --extract-palette ~/wallpaper.jpg --extract-mode pastel --json
albino --current-theme --json
albino --list-apps --json
albino --show-variables "Nord" --json
```

## Socket Protocol

The IPC protocol uses newline-delimited JSON over `~/.config/albino/albino.sock`.

Example requests:

```json
{"cmd": "status"}
{"cmd": "extract", "path": "/path/to/wallpaper.jpg", "mode": "pastel"}
{"cmd": "set-color", "index": 4, "value": "#53ba97"}
{"cmd": "adjust", "vibrance": 20, "contrast": 10}
{"cmd": "apply"}
```

Example response:

```json
{"ok": true, "palette": ["#0a180a", "#a8ad42"], "light_mode": false, "mode": "normal", "wallpaper": "/home/user/Wallpapers/forest.jpg"}
```

## Socket Details

- **Socket path:** `~/.config/albino/albino.sock`
- **PID file:** `~/.config/albino/albino.sock.pid`
- **Permissions:** `0600` owner-only
- **Lifecycle:** Created when the GUI starts on a supported Anarchy system and removed on clean exit. Stale sockets from crashed instances are cleaned up automatically on the next start.
