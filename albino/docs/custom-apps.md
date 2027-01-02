# Custom Apps and Template Variables

Albino uses a template engine to render Reynard overrides and user-defined custom app configs in `~/.config/albino/custom/`.

## Basic Syntax

Wrap variable names in curly braces, for example `{background}` or `{blue.rgb}`.

## Available Variables

### Base ANSI Colors

| Variable | Description | Typical Use |
|----------|-------------|-------------|
| `{background}`, `{bg}` | Primary background color | Window backgrounds and panels |
| `{foreground}`, `{fg}` | Primary text color | Main text content |
| `{black}` | ANSI 0 | Normal black |
| `{red}` | ANSI 1 | Errors and removals |
| `{green}` | ANSI 2 | Success and additions |
| `{yellow}` | ANSI 3 | Warnings and highlights |
| `{blue}` | ANSI 4 | Info and links |
| `{magenta}` | ANSI 5 | Keywords and constants |
| `{cyan}` | ANSI 6 | Prompts and secondary info |
| `{white}` | ANSI 7 | Regular foreground text |
| `{bright_black}` | ANSI 8 | Comments and dimmed text |
| `{bright_red}` | ANSI 9 | Critical errors |
| `{bright_green}` | ANSI 10 | Emphasized additions |
| `{bright_yellow}` | ANSI 11 | Important warnings |
| `{bright_blue}` | ANSI 12 | Bright accents |
| `{bright_magenta}` | ANSI 13 | Focused elements |
| `{bright_cyan}` | ANSI 14 | Secondary highlights |
| `{bright_white}` | ANSI 15 | Brightest ANSI slot |

Indexed aliases `{color0}` through `{color15}` map to the same 16 slots.

### Semantic and Derived Colors

| Variable | Description |
|----------|-------------|
| `{accent}` | Primary accent, defaults to `blue` |
| `{cursor}` | Cursor color, defaults to `foreground` |
| `{selection}` | Derived selection surface or pinned fill |
| `{selection_foreground}` | Selected text color, by default `bright_fg` in dark mode and `foreground` in light mode |
| `{selection_background}` | Selection background aligned with `{selection}` |
| `{selection_tint}` | Selection color for apps that draw it translucent, `foreground` if the fill is close to the background |
| `{editor_selection_foreground}` | Selected text color over `{selection_tint}60` on `{background}` |
| `{muted}` | Dimmed text, defaults to `bright_black` |
| `{active_border}`, `{active_border_end}` | The two ends of the focused window's border, default `accent` and `magenta` |
| `{inactive_border}` | The border of every other window, defaults to `selection` |
| `{icon_main}`, `{icon_mark}` | App and folder icons and the highlight on them, derived from `accent` and `active_border_end` |
| `{dark_bg}`, `{darker_bg}`, `{lighter_bg}` | Derived background shades |
| `{dark_fg}`, `{light_fg}`, `{bright_fg}` | Derived foreground shades |
| `{orange}`, `{brown}` | Derived warm shades |
| `{mode}`, `{theme_type}` | Active theme mode, `light` or `dark` |

## Format Modifiers

Append a modifier to a color variable to change its output format:

- **Standard hex:** `{background}` outputs `#RRGGBB`.
- **Strip hash:** `{background.strip}` outputs `RRGGBB`.
- **RGB decimal:** `{background.rgb}` outputs `R,G,B`.
- **RGB space-separated:** `{background.rgbs}` outputs `R G B`.
- **RGBA:** `{background.rgba}` outputs `rgba(R, G, B, 1.0)`. Add a custom alpha such as `{background.rgba:0.5}` for `rgba(R, G, B, 0.5)`.
- **Yaru variant:** `{red.yaru}` maps the hue to the closest Ubuntu Yaru color name such as `Yaru-blue` or `Yaru-red`.

## Example Template

```ini
[General]
base_color = {background.strip}
text_color = {foreground.strip}

[Highlight]
selection = {selection.rgb}
overlay = {black.rgba:0.8}

[Terminal]
black = {black}
red = {red}
green = {green}
```

## Custom Templates Folder

Place custom overrides and app folders under `~/.config/albino/custom/`:

```text
~/.config/albino/custom/
├── colors.toml           # Override default templates
├── kitty.conf
├── cava/                    # Custom app with symlinking
│   ├── config.json
│   ├── theme.ini
│   └── post-apply.sh
└── another-app/
    ├── config.json
    └── template.conf
```

### Template Overrides

To override a built-in template, copy it into `~/.config/albino/custom/` and edit it:

```bash
mkdir -p ~/.config/albino/custom
cp /path/to/albino/templates/colors.toml ~/.config/albino/custom/
```

### Template overrides on Reynard

Albino writes the Reynard theme bundle to `~/.config/reynard/themes/albino/`. A custom file changes the bundle only for the names in this table.

| File in `~/.config/albino/custom/` | Changes the Reynard bundle | Note |
|---|---|---|
| `colors.toml` | Yes, `dark.toml` or `light.toml` | The bundle's color file comes from `colors.toml`, and so does the one `albino --generate --no-apply` writes. |
| `alacritty.toml`, `btop.theme`, `chromium.theme`, `foot.ini`, `ghostty.conf`, `kitty.conf` | Yes, when the app has an override in the editor | Albino writes these files only for an app with an override. |
| `neovim.lua` | Yes, when Neovim has an override in the editor | A Neovim pick with no override writes the pick, not the template. |
| `vscode.json` | No | The bundle `vscode-theme.json` comes from the Albino VS Code theme, which reads no override. |
| Each other name, such as `hyprland.conf` | No | Only `albino --generate --no-apply` uses it. |

## Custom App Folders

For apps not handled directly by Reynard, create a subfolder inside `~/.config/albino/custom/` with a `config.json` file:

```json
{
    "template": "theme.ini",
    "destination": "~/.config/cava/themes/albino"
}
```

| Field | Required | Description |
|-------|----------|-------------|
| `template` | Yes | Filename of the template inside the app folder |
| `destination` | No | Target symlink path, supports `~` |

### `post-apply.sh`

Optional script. Albino starts it with `bash` after Reynard applies the theme. It does not run when the Reynard apply fails. Albino does not wait for it to end.

### How It Works

Albino runs the custom app folders in each apply of an Albino theme on Reynard. This includes `Apply theme`, `Apply only`, `Save as new folder…`, live apply, `Apply` on a card in `My blueprints` or `Base16 presets`, and the CLI and remote control commands that apply a theme. With live apply on, Albino runs them and starts `post-apply.sh` after each change. `Export theme`, `albino --generate --no-apply` and `Apply` on a card in `System themes` do not run them.

1. Albino processes the template with the color variables.
2. Albino writes the result to `~/.config/albino/theme/{appname}-{template}`.
3. Albino creates a symlink from that file to your destination, refusing to overwrite an existing regular file.
4. Albino runs `reynard theme set albino`.
5. Albino starts `post-apply.sh` if it exists.

### Example: Cava Theme

`~/.config/albino/custom/cava/config.json`:

```json
{
    "template": "theme.ini",
    "destination": "~/.config/cava/themes/albino"
}
```

`~/.config/albino/custom/cava/theme.ini`:

```ini
[color]
background = 'default'
foreground = '{magenta}'

gradient = 1
gradient_color_1 = '{blue}'
gradient_color_2 = '{magenta}'
gradient_color_3 = '{cyan}'
```

`~/.config/albino/custom/cava/post-apply.sh`:

```bash
#!/bin/bash

config_file="$HOME/.config/cava/config"

if [ ! -f "$config_file" ]; then
    exit 0
fi

if ! grep -q "^theme = 'albino'" "$config_file"; then
    sed -i "/^theme = /d" "$config_file"
    sed -i "/^\[color\]/a theme = 'albino'" "$config_file"
fi

pgrep -x cava && pkill -USR2 cava
```

## Examples

The `examples/custom/` folder ships ready-to-use files:

- **[demo.txt](../examples/custom/demo.txt)** shows all template variables and modifiers.
- **[apps/cava/](../examples/custom/apps/cava/)** provides `config.json`, `theme.ini`, and `post-apply.sh` for Cava.

To install the Cava example:

```bash
mkdir -p ~/.config/albino/custom
cp -r examples/custom/apps/cava ~/.config/albino/custom/
```

## See Also

- [thpm](https://github.com/OldJobobo/thpm) extends Reynard themes to extra applications.
