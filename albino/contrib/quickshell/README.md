# Albino Anarchy shell plugins

Native `anarchy-shell` overlays for selecting wallpapers and Albino blueprints. Both use Anarchy shell colors and call the headless `albino` CLI, so the Albino GUI does not need to be open.

## Install

From the repository root:

```bash
make install-anarchy-plugins
```

## Open

```bash
anarchy-shell shell toggle albino.wallpapers '{}'
anarchy-shell shell toggle albino.blueprints '{}'
```

## Validate

```bash
anarchy plugin validate contrib/quickshell/wallpapers
anarchy plugin validate contrib/quickshell/blueprints
qmllint -I /usr/share/anarchy/shell contrib/quickshell/wallpapers/*.qml
qmllint -I /usr/share/anarchy/shell contrib/quickshell/blueprints/*.qml
```

See [the shell plugin guide](../../docs/quickshell.md) for keybinds, controls, and troubleshooting.
