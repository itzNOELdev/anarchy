# Blueprints

Blueprints save full Albino themes so you can reopen, edit, and apply them later.

## What a Blueprint Stores

- 16-color ANSI palette
- Extended and preserved native Anarchy colors
- Wallpaper path or remote URL, blur toggle, and additional images
- Adjustment slider values
- Per-app color overrides
- Light or dark mode setting
- Locked color indices

Legacy `iconTheme` fields in older blueprint files are ignored safely on load.

## Saving a Blueprint

1. Author your theme in the **Editor** screen.
2. Click **Save blueprint** in the top bar, or click **Save current theme** in **Library**.
3. Enter a name and confirm.

Albino asks before it replaces a blueprint. Names match in full, and the match ignores case. New imports get a number when the name is taken, such as `Ocean 2`.

Older versions of Albino can leave 2 or more blueprints with the same name. A save under that name does not pick 1 of them. It writes the default file, such as `Ocean.json`:

- If that file has the same name, Albino asks and then replaces it.
- If not, Albino makes a new copy and keeps the old files. When `Ocean.json` holds another blueprint or does not load, the copy is `Ocean_2.json`.

To delete 1 of the duplicates, use the delete button on its card in **Library**. `albino --delete-blueprint` returns an error for such a name, and the error lists the files.

## Loading and Applying Blueprints

1. Open the **Library** screen and select `My blueprints`, or press `Ctrl+P` to search by name in the command palette.
2. Click **Edit** on a card to load the blueprint into the **Editor** without changing your desktop. Loading turns off **Live apply** so browsing never alters your running theme.
3. Click **Apply** on a card to load and apply the blueprint directly to Anarchy.

`My blueprints` sorts cards by most recently applied first, then by save time. Each card shows its save age, light-mode marker when set, and override count when overrides exist.

Saved palettes store the final adjusted colors. On load, the editor treats those colors as a fresh baseline and resets sliders and curves so later edits do not double-apply past adjustments.

## System Themes in Library

Open the `System themes` tab in **Library** to browse installed Anarchy themes from `~/.config/anarchy/themes`, `/usr/share/anarchy/themes`, `~/.config/themes`, and `ALBINO_EXTRA_THEME_DIRS`.

- Click **Edit** to copy a theme's colors and wallpapers into the **Editor**. Albino never modifies foreign theme folders.
- Click **Apply** to activate an installed Anarchy theme directly through `anarchy theme set`.

## Storage Location

Blueprints are JSON files stored in `~/.config/albino/blueprints/`:

```text
~/.config/albino/blueprints/
├── my-theme.json
├── dark-forest.json
└── ocean-vibes.json
```

## Blueprint Format

```json
{
  "name": "My Theme",
  "timestamp": 1703001234567,
  "palette": {
    "colors": ["#1a1b26", "#f7768e", "..."],
    "wallpaper": "/path/to/wallpaper.jpg",
    "wallpaperBlur": false,
    "wallpaperUrl": "https://wallhaven.cc/...",
    "lightMode": false,
    "extendedColors": {
      "accent": "#7aa2f7",
      "cursor": "#a9b1d6"
    },
    "lockedColors": [0, 15]
  },
  "adjustments": {
    "vibrance": 10,
    "contrast": 5
  },
  "appOverrides": {
    "kitty": {
      "background": "#12131c"
    }
  }
}
```
