# Anarchy Shell Plugins

Open Albino's wallpaper and blueprint selectors inside the native Anarchy shell. The plugins inherit Anarchy colors, focus handling, and registry lifecycle while the `albino` CLI provides palettes and theme generation.

## Install

Package installs include the installer script:

```bash
albino-install-anarchy-plugins
```

From a source checkout:

```bash
make install-anarchy-plugins
```

The installer validates both plugin manifests, writes them to `~/.config/anarchy/plugins/`, and enables them when `anarchy-shell` is running. It refuses to overwrite a plugin folder that lacks Albino's ownership marker.

## Open

```bash
anarchy-shell shell toggle albino.wallpapers '{}'
anarchy-shell shell toggle albino.blueprints '{}'
```

Example Hyprland keybinds in `~/.config/hypr/bindings.conf`:

```conf
bind = SUPER ALT, W, exec, anarchy-shell shell toggle albino.wallpapers '{}'
bind = SUPER ALT, B, exec, anarchy-shell shell toggle albino.blueprints '{}'
```

## Wallpaper Selector

Browse local wallpapers, preview a Material palette, and apply a generated theme directly from the shell overlay.

| Key | Action |
| --- | --- |
| Left, Right, Tab, Shift+Tab | Navigate wallpapers |
| Enter | Generate and apply theme from the selected wallpaper |
| Ctrl+L | Toggle light extraction mode |
| Type | Filter by filename |
| Backspace | Edit filter |
| Esc, q | Close |

The plugin invokes:

```text
albino --list-wallpapers --json --with-previews
albino --extract-palette <path> --extract-mode material [--light-mode] --json
albino --generate <path> --extract-mode material [--light-mode]
```

## Blueprint Selector

Browse saved blueprints and apply one without opening the Albino window.

| Key | Action |
| --- | --- |
| Up, Down | Navigate blueprints |
| Page Up, Page Down | Jump 8 rows |
| Home, End | First or last blueprint |
| Enter | Apply selected blueprint |
| Type | Filter by name |
| Backspace | Edit filter |
| Esc, q | Close |

The plugin invokes `albino --list-blueprints --json` and `albino --apply-blueprint <name>`.

## Plugin Files

```text
~/.config/anarchy/plugins/
├── albino.wallpapers/
│   ├── manifest.json
│   ├── shell.qml
│   └── WallpaperSlider.qml
└── albino.blueprints/
    ├── manifest.json
    ├── shell.qml
    └── Blueprints.qml
```

To rescan and enable plugins manually:

```bash
anarchy-shell shell rescanPlugins
anarchy plugin enable albino.wallpapers
anarchy plugin enable albino.blueprints
```

## Troubleshooting

```bash
anarchy plugin list
anarchy plugin validate ~/.config/anarchy/plugins/albino.wallpapers
anarchy plugin validate ~/.config/anarchy/plugins/albino.blueprints
```

If a selector reports a failed command, confirm `albino --version` resolves to your installed build on `PATH`.
