# Installation

## Requirements

- **Go** 1.25+
- **webkit2gtk** (GUI runtime)
- **Node.js** 18+ (build only)

## Arch Linux (AUR)

```bash
yay -S albino
# or
paru -S albino
```

## Debian / Ubuntu

Download the `.deb` package from the [latest release](https://github.com/omacom/aether/releases/latest):

```bash
sudo dpkg -i albino_*.deb
sudo apt-get install -f
```

The `.deb` package includes the `albino` binary and pulls in required runtime dependencies automatically.

## Anarchy Shell Selectors

On Anarchy, install the native wallpaper and blueprint selectors after installing Albino:

```bash
albino-install-anarchy-plugins
```

Source builds install them automatically with `make install`, or separately with `make install-anarchy-plugins`. See [Anarchy shell plugins](quickshell.md) for keybinds and controls.

## macOS

### Requirements

- **Go** 1.25+
- **Wails CLI** (`go install github.com/wailsapp/wails/v2/cmd/wails@latest`)
- **Node.js** 18+
- **Xcode Command Line Tools**: `xcode-select --install`

### Build

```bash
git clone https://github.com/omacom/aether.git
cd albino && make build
```

This builds `albino` as a macOS app in `build/bin/`.

### Install

```bash
make install
```

This copies the app to `/Applications/Albino.app` or the binary to `/usr/local/bin/albino`.

Albino runs in **standalone mode** on macOS — theme files are generated but not applied system-wide. See [Standalone Usage](standalone.md) for integration details.

## Build from Source

### Arch Linux

```bash
sudo pacman -S go webkit2gtk
```

### Debian / Ubuntu

```bash
sudo apt install golang libgtk-3-dev libwebkit2gtk-4.1-dev nodejs npm pkg-config
```

> **Note:** Debian Bookworm and Ubuntu 22.04+ ship only `webkit2gtk-4.1`. The build system handles this automatically via the `-tags webkit2_41` flag, so no manual workaround is needed.

### Build

```bash
git clone https://github.com/omacom/aether.git
cd albino && make build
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
