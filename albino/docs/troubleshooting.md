# Troubleshooting

## App Won't Start

```bash
# Ensure webkit2gtk is installed
sudo pacman -S webkit2gtk

# Run from terminal to see errors
./albino
```

## Wallhaven Not Loading

- Check internet connection
- Rate limit: 45 req/min without API key
- Add API key in Settings for higher limits
- Clear cache: `rm -rf ~/.cache/albino/wallhaven-*`

## Theme Not Applying

On Anarchy:

1. Check `~/.config/anarchy/themes/albino/` for `.albino-managed` and `colors.toml`.
2. Check the active theme with `cat ~/.local/state/anarchy/current/theme.name`.
3. Run `anarchy theme set albino` and inspect the reported error.

Without Anarchy, check `~/.config/albino/theme/` and the integration steps in the [standalone guide](standalone.md).

## Shell Selector Not Opening

```bash
anarchy plugin list
anarchy-shell shell rescanPlugins
anarchy plugin enable albino.wallpapers
anarchy plugin enable albino.blueprints
```

Reinstall missing plugins with `albino-install-anarchy-plugins`.

## Colors Look Wrong

- Try different extraction modes: `albino --generate wallpaper.jpg --extract-mode material`
- Check if image is too dark/bright for good extraction
- Use color adjustments in the sidebar
