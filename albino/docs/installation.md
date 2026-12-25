# Installation

## Requirements

- **Go** 1.25+
- **webkit2gtk** (GUI runtime)
- **Node.js** 18+ (build only)

Albino is part of the Anarchy image. Add its wallpaper and blueprint selectors to the shell with:

```bash
albino-install-anarchy-plugins
```

Source builds install them automatically with `make install`, or separately with `make install-anarchy-plugins`. See [Anarchy shell plugins](quickshell.md) for keybinds and controls.

## Build from Source

### Build dependencies on Fedora

```bash
sudo dnf install golang gcc pkgconf-pkg-config nodejs-npm gtk3-devel webkit2gtk4.1-devel
```

### Build

```bash
git clone https://github.com/itzNOELdev/anarchy.git
cd anarchy/albino && make build
```

This builds `albino` to `build/bin/`.

## Desktop Entry (Optional)

```bash
cp org.anarchy.albino.desktop ~/.local/share/applications/
```

## Verify Installation

```bash
./build/bin/albino
```
