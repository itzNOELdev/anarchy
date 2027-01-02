# Custom Templates

Override supported Albino templates or add templates for extra applications in `~/.config/albino/custom/`.

## Quick Start

```bash
mkdir -p ~/.config/albino/custom
```

Albino checks `~/.config/albino/custom/` before using its embedded templates. On Reynard, custom template overrides affect the bundle only for the filenames listed in [Template overrides on Reynard](custom-apps.md#template-overrides-on-reynard).

## Template Variables

| Variable | Description | Example |
|----------|-------------|---------|
| `{background}`, `{bg}` | Primary background color | `#1e1e2e` |
| `{foreground}`, `{fg}` | Primary text color | `#cdd6f4` |
| `{color0}` to `{color15}` | ANSI 16-color slots | `#45475a` |
| `{black}`, `{red}`, `{green}`, `{yellow}`, `{blue}`, `{magenta}`, `{cyan}`, `{white}` | Normal ANSI names | `#f38ba8` |
| `{bright_black}` to `{bright_white}` | Bright ANSI names | `#ff6b8f` |
| `{accent}` | Accent color | `#89b4fa` |
| `{cursor}` | Cursor color | `#cdd6f4` |
| `{selection}` | Selection fill surface | `#353543` |
| `{selection_foreground}` | Selected text color | `#e3e6f4` |
| `{selection_background}` | Selection background | `#353543` |
| `{selection_tint}` | Selection color to use with transparency | `#cdd6f4` |
| `{editor_selection_foreground}` | Selected text over `{selection_tint}60` on the editor background | `#e3e6f4` |
| `{muted}` | Dimmed text, defaults to `bright_black` | `#585b70` |
| `{active_border}`, `{active_border_end}`, `{inactive_border}` | Window borders | `#89b4fa` |
| `{icon_main}`, `{icon_mark}` | App and folder icons and the highlight on them | `#89b4fa` |
| `{dark_bg}`, `{darker_bg}`, `{lighter_bg}` | Derived background shades | `#161622` |
| `{dark_fg}`, `{light_fg}`, `{bright_fg}` | Derived foreground shades | `#e3e6f4` |
| `{orange}`, `{brown}` | Derived warm accents | `#f59eb6` |
| `{mode}`, `{theme_type}` | Active theme mode | `dark` or `light` |

## Format Modifiers

| Modifier | Output | Example |
|----------|--------|---------|
| `{color.strip}` | Hex without `#` | `1e1e2e` |
| `{color.rgb}` | Comma-separated decimal RGB | `30,30,46` |
| `{color.rgbs}` | Space-separated decimal RGB | `30 30 46` |
| `{color.rgba}` | CSS `rgba` with alpha `1.0` | `rgba(30, 30, 46, 1.0)` |
| `{color.rgba:0.5}` | CSS `rgba` with custom alpha | `rgba(30, 30, 46, 0.5)` |
| `{color.yaru}` | Closest Ubuntu Yaru color name | `Yaru-blue` |

## Custom App with Symlinking

For apps that Reynard does not theme directly, create a folder in `~/.config/albino/custom/`:

```text
~/.config/albino/custom/myapp/
├── config.json      # Required
├── theme.conf       # Template file
└── post-apply.sh    # Optional script
```

### `config.json`

```json
{
  "template": "theme.conf",
  "destination": "~/.config/myapp/colors.conf"
}
```

Albino writes the rendered template to `~/.config/albino/theme/<app>-<template>` and creates the `destination` symlink pointing to that file. Albino never overwrites an existing regular file at `destination`.

### `post-apply.sh`

Optional. Albino starts `post-apply.sh` with `bash` after `reynard theme set` exits with code `0`. It does not run when the Reynard apply fails.

```bash
#!/bin/bash
pkill -USR1 myapp
```

## Example: Cava

See [examples/custom/apps/cava/](../examples/custom/apps/cava/) for a complete example, and [Custom Apps](custom-apps.md) for the full reference.
