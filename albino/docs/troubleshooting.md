# Troubleshooting

## App Does Not Start

```bash
# Run from a terminal to inspect errors
albino
```

If Albino reports that an instance is already running after a crash, check `~/.config/albino/albino.sock` and remove stale socket files if no `albino` process exists.

## Wallhaven Does Not Load

- Check your network connection.
- Anonymous requests are limited to 45 requests per minute.
- Add your API key in **Wallpapers** under `Wallhaven` inside the `Purity` filter chip.
- Clear cached Wallhaven thumbnails:

```bash
rm -rf ~/.cache/albino/wallhaven-thumbs
```

## Theme Does Not Apply

1. Check `~/.config/reynard/themes/albino/` for `.albino-managed` and `dark.toml` or `light.toml`.
2. Check the active Reynard theme with `cat ~/.local/state/reynard/current/theme.name`.
3. Run `reynard theme set albino` directly in a terminal and inspect any error output.

## Custom App Symlink Error

Albino refuses to replace an existing regular file at a custom app `destination` path. Move or back up the existing file at that path, then apply again so Albino can create the symlink.

## Shell Selector Does Not Open

```bash
reynard plugin list
reynard-shell shell rescanPlugins
reynard plugin enable albino.wallpapers
reynard plugin enable albino.blueprints
```

Reinstall missing plugins with `albino-install-reynard-plugins`.

## Extracted Colors Look Off

- Try another mode in the `Extract` tab or run `albino --generate wallpaper.jpg --extract-mode material`.
- Switch `Base` between `Dark` and `Light` in the `Extract` tab.
- Fine-tune the palette in the `Adjust` tab or edit individual slots in the right inspector.
