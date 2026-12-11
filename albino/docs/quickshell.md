# Anarchy shell plugins

Open Albino's wallpaper and blueprint selectors inside the native Anarchy shell. The plugins use Anarchy colors, lifecycle, keyboard focus, and plugin registry while the `albino` CLI supplies palettes and themes.

## Install

Package installs include a helper:

```bash
albino-install-anarchy-plugins
```

For a source checkout:

```bash
make install-anarchy-plugins
```

The installer validates both manifests, writes them to `~/.config/anarchy/plugins/`, and enables them when `anarchy-shell` is running. It refuses to replace a plugin directory that is not marked as Albino-managed.

## Open

```bash
anarchy-shell shell toggle albino.wallpapers '{}'
anarchy-shell shell toggle albino.blueprints '{}'
```

Example Hyprland keybinds:

```conf
bind = SUPER, W, exec, anarchy-shell shell toggle albino.wallpapers '{}'
bind = SUPER, B, exec, anarchy-shell shell toggle albino.blueprints '{}'
```

## Wallpaper Selector

Browse local wallpapers, preview a Material palette, and generate an Albino theme from the selected image.

| Key | Action |
| --- | --- |
| left / right | Navigate |
| tab / shift+tab | Navigate |
| enter | Apply the selected wallpaper and theme |
| ctrl+l | Toggle light extraction mode |
| type | Filter by filename |
| backspace | Edit the filter |
| esc, q | Close |

The plugin calls:

```text
albino --list-wallpapers --json --with-previews
albino --extract-palette <path> --extract-mode material [--light-mode] --json
albino --generate <path> --extract-mode material [--light-mode]
```

## Blueprint Selector

Browse saved Albino blueprints and apply one without opening the editor.

| Key | Action |
| --- | --- |
| up / down | Navigate |
| page up / page down | Jump eight rows |
| home / end | First / last |
| enter | Apply the selected blueprint |
| type | Filter by name |
| backspace | Edit the filter |
| esc, q | Close |

The plugin calls `albino --list-blueprints --json` and `albino --apply-blueprint <name>`.

## Plugin Files

```text
~/.config/anarchy/plugins/
|-- albino.wallpapers/
|   |-- manifest.json
|   |-- shell.qml
|   `-- WallpaperSlider.qml
`-- albino.blueprints/
    |-- manifest.json
    |-- shell.qml
    `-- Blueprints.qml
```

Anarchy watches this directory. To force a refresh:

```bash
anarchy-shell shell rescanPlugins
anarchy plugin enable albino.wallpapers
anarchy plugin enable albino.blueprints
```

## Troubleshooting

Check discovery and state:

```bash
anarchy plugin list
anarchy plugin validate ~/.config/anarchy/plugins/albino.wallpapers
anarchy plugin validate ~/.config/anarchy/plugins/albino.blueprints
```

If a selector opens but reports that an Albino command failed, verify that `albino` on `PATH` is the current build with `albino --version`.
