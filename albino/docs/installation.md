# Installation

## Requirements

- **Go** 1.26+
- **gtk4** and **webkitgtk-6.0** (GUI runtime)
- **Node.js** 18+ (build only)

Albino is part of the Reynard image. Add its wallpaper and blueprint selectors to the shell with:

```bash
albino-install-reynard-plugins
```

## Build from Source

### Build dependencies on Fedora

```bash
sudo dnf install golang gcc pkgconf-pkg-config nodejs-npm gtk4-devel webkitgtk6.0-devel
```

Clone and build Albino:

```bash
git clone https://github.com/reynard-linux/reynard.git
cd reynard/albino && make build
```

`make build` writes the binary to `build/bin/albino`.

To install the binary, desktop entry, `albino://` URL handler, icon, and Reynard shell plugins system-wide, run:

```bash
make install
```

See [Reynard Shell Plugins](quickshell.md) for keybinds and controls.

## Verify Installation

```bash
albino --version
albino
```
