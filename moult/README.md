# moult

moult is the Qt platform theme that colors Qt apps on Reynard. It gives Qt 6 and Qt 5 apps the colors, style, icons and fonts named in one JSON file, takes the colors from a KDE color scheme, and recolors open apps when either file changes.

It is a soft fork of [kossLAN/qtengine](https://github.com/kossLAN/qtengine), mirrored untouched as `itzNOELdev/qtengine-fork` and imported at `bea72c9`, three commits after 0.2.4. Reynard builds it into the `moult` (Qt 6) and `moult-qt5` RPMs from the commit `packaging/pins` names; its recipe is `packaging/build.sh`.

Inside Qt it keeps qtengine's names: `QT_QPA_PLATFORMTHEME=qtengine`, the `qtengine` style, `~/.config/qtengine/config.json` and the `org.qtengine.ConfigWatcher` D-Bus name. Existing setups keep working, and upstream's changes stay easy to take.

## Building

```bash
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
```

Add `-DBUILD_QT5=OFF` or `-DBUILD_QT6=OFF` to build for one Qt only. Each needs extra-cmake-modules, qtbase with its private headers, and KDE's config, color scheme and icon theme libraries; Qt Quick Controls is needed for `theme.quickStyle`.

## Configuration

The config is read from `$QTENGINE_CONFIG`, then `~/.config/qtengine/config.json`, then the folders in `$XDG_CONFIG_DIRS`:

```json
{
  "theme": {
    "colorScheme": "<path to a KDE .colors file>",
    "iconTheme": "breeze-dark",
    "style": "Breeze",
    "quickStyle": "org.kde.desktop",
    "font": { "family": "Adwaita Sans", "size": 11, "weight": -1 },
    "fontFixed": { "family": "monospace", "size": 11, "weight": -1 }
  },
  "misc": {
    "menusHaveIcons": true,
    "singleClickActivate": false,
    "shortcutsForContextMenus": true,
    "dialogTheme": "xdgdesktopportal"
  }
}
```

The style has to be installed for both Qt 6 and Qt 5. Upstream's [wiki](https://github.com/kossLAN/qtengine/wiki/Config-Options) lists every option.

`iconTheme` names a set, not its light or dark half: with `breeze-dark` or `breeze`, moult uses `breeze-dark` on a dark color scheme and `breeze` on a light one. A set without a half for the scheme is used as named.

## How open apps are recolored

The first Qt app to start watches the config and the color scheme, and tells the others over D-Bus when one changes. When it closes, another takes over. An app that chooses a color scheme of its own is left to do so, and one named on a `qt` line in Reynard's `theme-live.skips` keeps the colors it started with, for apps that crash on new ones.

## Credits and license

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE). qtengine is built on [hyprqt6engine](https://github.com/hyprwm/hyprqt6engine) and [qt6ct](https://www.opencode.net/trialuser/qt6ct).
