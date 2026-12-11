# Standalone Usage (Non-Anarchy Systems)

Albino can be used on any Linux or macOS system, not just Anarchy. When running outside of Anarchy, theme files are generated but not automatically applied system-wide.

On macOS, theme files are generated to `~/Library/Application Support/albino/theme/`.

## Theme Output Location

When you click "Apply Theme", Albino generates all theme files to:

```
~/.config/albino/theme/
```

### Directory Structure

```
~/.config/albino/theme/
├── backgrounds/          # Wallpaper copy
│   └── wallpaper.jpg
├── hyprland.conf         # Hyprland color config
├── kitty.conf            # Kitty terminal theme
├── waybar.css            # Waybar stylesheet
├── colors.toml           # Palette source (read by Albino's own UI)
├── neovim.lua            # Neovim colorscheme (if enabled)
├── vscode.json           # VSCode color theme (if enabled)
├── albino.zed.json       # Zed editor theme (if enabled)
└── ...                   # Other app configs
```

## Manual Integration

### Hyprland

Source the generated config in your `~/.config/hypr/hyprland.conf`:

```conf
source = ~/.config/albino/theme/hyprland.conf
```

### Kitty Terminal

Include the theme in your `~/.config/kitty/kitty.conf`:

```conf
include ~/.config/albino/theme/kitty.conf
```

### Waybar

Import the stylesheet in your Waybar config or use directly:

```css
@import url("file:///home/YOUR_USER/.config/albino/theme/waybar.css");
```

Or symlink it:

```bash
ln -sf ~/.config/albino/theme/waybar.css ~/.config/waybar/colors.css
```

### Rofi

Reference the theme in your rofi config:

```conf
@theme "~/.config/albino/theme/rofi.rasi"
```

### Neovim

Load the colorscheme in your Neovim config:

```lua
dofile(vim.fn.expand("~/.config/albino/theme/neovim.lua"))
```

### Wallpaper (swaybg)

Set the wallpaper manually:

```bash
swaybg -i ~/.config/albino/theme/backgrounds/wallpaper.jpg -m fill
```

Or add to your Hyprland config:

```conf
exec-once = swaybg -i ~/.config/albino/theme/backgrounds/wallpaper.jpg -m fill
```

## Automatic Reload

For applications that support live reload, changes apply immediately. Others may require:
- Restarting the application
- Reloading the config (e.g., `hyprctl reload` for Hyprland)

## Custom Templates

You can add custom application templates in:

```
~/.config/albino/custom/
```

See [Custom Apps](custom-apps.md) for details on creating custom templates.
