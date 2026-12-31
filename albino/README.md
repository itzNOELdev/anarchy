<p align="center">
  <img src="icon.png" alt="Albino Icon" width="256" height="256">
</p>

https://github.com/user-attachments/assets/58bb3de6-d425-4f8e-a01c-79da7a26a9f0

# Albino

Albino is a desktop theming application for [Reynard](https://github.com/reynard-linux/reynard). Extract 16-color palettes from wallpapers, preview them on a Reynard desktop, and apply cohesive themes across your system.

## Features

### Editor and Color Extraction

- First-launch onboarding with starter wallpapers, starter presets, and a `Skip` button
- Pure Go OKLab median-cut extraction with 23 extraction modes across Auto, Style, Color Theory, Mood, and Practical groups
- Dark and light base modes with automatic anchor swapping and readable dark selection defaults
- `Found in wallpaper` dominant-color strip and multi-image palette blending
- 16 ANSI colors and 14 theme colors, including the selection fill, selected text, and muted text
- Color inspector with OKLCH, HSL, and RGB sliders, a shade ramp, WCAG contrast checks, color locks, and a wallpaper eyedropper
- 12 non-destructive palette adjustment sliders, palette tone curve, 50-step undo and redo history, and live `Desktop`, `Terminal`, and `Neovim` previews styled after Reynard

### Wallpapers and Image Editor

- Unified **Wallpapers** screen with `All`, `Wallhaven`, `GitHub`, `Local`, and `Favorites` sources
- Shared wallpaper cards with 16-color palette strips, hue filters, Wallhaven tags, and a details panel with a palette preview
- Full-page **Edit image** workspace with 19 built-in looks, custom looks, grouped sliders, RGB and per-channel tone curves, palette grading, crop ratios with `Match my monitor`, zoom controls, live `Palette impact`, and `Save as copy`
- Heavy-blur wallpaper toggle that keeps color extraction on the original image
- Export filtered favorites as a `.zip` archive with a `favorites.json` manifest

### Library and Reynard Integration

- **Library** screen with `My blueprints`, `System themes`, and 374 bundled Base16 presets, plus search, direct `Apply` and `Edit`, and last-applied sorting
- 40 built-in color presets in the `Presets` tab of the Editor
- Native Reynard theme bundles in `~/.config/reynard/themes/` activated through `reynard theme set`
- Per-app color overrides for supported Reynard theme files, custom template overrides in `~/.config/albino/custom/`, and custom app folders with `post-apply.sh` scripts
- Export themes as Reynard theme folders with optional direct install
- Headless CLI, Unix socket IPC remote control, `albino://` web links, and native Reynard shell plugins

## Quick Start

Albino is included preinstalled on Reynard.

### Build from Source

```bash
# Fedora
sudo dnf install golang gcc pkgconf-pkg-config nodejs-npm gtk4-devel webkitgtk6.0-devel

git clone https://github.com/reynard-linux/reynard.git
cd reynard/albino && make build
```

### Basic Usage

1. Choose a starter wallpaper or preset on first launch. To use the default palette, choose **Skip**.
2. To replace the wallpaper and palette, select an image in **Wallpapers**. Choose **Use and extract palette**.
3. Select a swatch in **Palette** or **Theme colors**. In compact windows, the **Color** tab opens automatically.
4. Check the result in **Preview**.
5. To save a copy in the Library, choose **Save blueprint** or press `Ctrl+S`.
6. To save a theme folder and update the desktop, choose **Apply theme**. For **Apply only**, press `Ctrl+Enter`.

When you drop an image on the open editor, Albino keeps the current palette. To replace it, choose **Extract from wallpaper** in **Extract**.

To choose a Neovim colorscheme, open **Editor → App color overrides → Neovim**. Custom Neovim colors take priority. To use a colorscheme again, choose **Reset Neovim**.

Albino does not set the icon theme. Pick one in Reynard's Settings.

## CLI

```bash
albino --generate ~/wallpaper.jpg
albino --apply-blueprint "My Theme"
albino --list-blueprints
```

Run `albino --help` to list all commands and flags.

## Local Development

```bash
git clone https://github.com/reynard-linux/reynard.git
cd reynard/albino

cd frontend && npm ci && cd ..
make dev
make build
```

Prerequisites: Go 1.26+, Node.js 22.22.2+ or 24.15+ LTS, `gtk4`, and `webkitgtk-6.0`. The Makefile runs the pinned [Wails v3](https://v3.wails.io) CLI through `go run`, so you do not install it.

After you change an exported method of `App`, run `make bindings` and commit `frontend/bindings`.

### Verification

- Run `make test` for Go package tests.
- Run `go test -race ./...` to include root entry-point and golden bundle tests with the race detector.
- From `frontend/`, run `npm run check`, `npm test`, and `npm run build`. The frontend test suite uses mocked Wails calls and does not change your desktop.

## Documentation

| Guide | Description |
|-------|-------------|
| [Installation](docs/installation.md) | Requirements and building from source |
| [CLI Reference](docs/cli.md) | Headless commands, flags, and scripting examples |
| [Color Extraction](docs/color-extraction.md) | OKLab median-cut pipeline, 23 modes, and adjustments |
| [Base16 Schemes](docs/base16.md) | Bundled Base16 presets, YAML format, and color mapping |
| [Wallpaper Editor](docs/wallpaper-editor.md) | Full-page image editor, 19 looks, curves, and crop tools |
| [Wallhaven](docs/wallhaven.md) | Wallhaven search, resolution filters, tags, and API keys |
| [GitHub Source](docs/github-source.md) | Browse public GitHub repositories for wallpapers |
| [Favorites](docs/favorites.md) | Favorite wallpapers across sources and `.zip` archive export |
| [Blueprints](docs/blueprints.md) | Save, load, sort, and share full theme snapshots |
| [Custom Templates](docs/custom-templates.md) | Template syntax, variables, and format modifiers |
| [Custom Apps](docs/custom-apps.md) | Custom app folders, template overrides, and `post-apply.sh` |
| [File System](docs/filesystem.md) | XDG paths, caches, and Reynard bundle layout |
| [Remote Control](docs/remote-control.md) | Unix socket IPC commands and AI tool integration |
| [Protocol Handler](docs/protocol-handler.md) | Register the `albino://` URL handler |
| [Web Handler](docs/web-handler.md) | `albino://apply` link parameters and security rules |
| [Reynard Shell Plugins](docs/quickshell.md) | Native Reynard wallpaper and blueprint selectors |
| [Troubleshooting](docs/troubleshooting.md) | Common setup and runtime fixes |

## Complementary Projects

- [thpm](https://github.com/OldJobobo/thpm) extends Reynard themes to extra applications.
- [waybar-themes](https://github.com/HANCORE-linux/waybar-themes) provides Waybar theme collections.

## Contributing

See [CLAUDE.md](CLAUDE.md) for codebase layout, conventions, and verification commands.

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE). Created as Aether by [Bjarne Overli](https://x.com/iamdothash).
