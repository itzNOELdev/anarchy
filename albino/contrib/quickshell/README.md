# Albino Reynard shell plugins

Native `reynard-shell` overlays for selecting wallpapers and Albino blueprints. Both use Reynard shell colors and call the headless `albino` CLI, so the Albino GUI does not need to be open.

## Install

From the repository root:

```bash
make install-reynard-plugins
```

## Open

```bash
reynard-shell shell toggle albino.wallpapers '{}'
reynard-shell shell toggle albino.blueprints '{}'
```

## Validate

```bash
reynard plugin validate contrib/quickshell/wallpapers
reynard plugin validate contrib/quickshell/blueprints
qmllint -I /usr/share/reynard/shell contrib/quickshell/wallpapers/*.qml
qmllint -I /usr/share/reynard/shell contrib/quickshell/blueprints/*.qml
```

See [the shell plugin guide](../../docs/quickshell.md) for keybinds, controls, and troubleshooting.
