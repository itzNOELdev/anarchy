# Making Your Own Theme

A theme is a folder in `~/.config/reynard/themes`. Its heart is one file of colors, `dark.toml` or `light.toml`, which Reynard turns into matching configs for every app it themes. As long as your theme is inside that folder, it's included in the theme selection menu.

There are two ways to make one:

- **By hand.** Copy one of the existing themes as a base (look in `/usr/share/reynard/themes`), then tweak to your delight.
- **With Albino.** The included Albino application lets you create a new theme using a lovely GUI to play with colors and search for backgrounds. Start it from the app launcher on `Super + Alt + Space`.

### The 32 colors

Every theme sets the same 32 colors, written as `name = "#rrggbb"`:

| Colors | What they're for |
| --- | --- |
| `accent`, `muted` | The highlight, and text that should stay in the background |
| `selection`, `selection_foreground` | Selected text: what's behind it, and the text itself |
| `cursor` | The text cursor |
| `active_border`, `active_border_end` | The focused window's border, which blends from the first color to the second |
| `inactive_border` | The border of every other window |
| `icon_main`, `icon_mark` | The app and folder icons: their main color, and the highlight on it |
| `background`, and its `dark_`, `darker_` and `lighter_` versions | What everything sits on |
| `foreground`, and its `dark_`, `light_` and `bright_` versions | Text |
| `red`, `yellow`, `orange`, `green`, `cyan`, `blue`, `magenta`, `brown` | Code, charts and warnings |
| `bright_red`, `bright_yellow`, `bright_green`, `bright_cyan`, `bright_blue`, `bright_magenta` | The terminal's brighter versions |

Leave one out and Reynard works it out from the others.

### What the colors reach

The color file is the only one you have to write. From it, Reynard makes the configuration for:

- The entire Reynard shell (top bar, menu, notifications, OSD, and lock screen) and Hyprland
- The terminal (Ghostty, Foot, Kitty) and btop
- Chromium-based browsers, Firefox, and Zen
- Neovim, Helix, VSCode, VSCodium, Grok Build, RSCode, Zed, Sublime Text, Vim, Emacs, and Obsidian
- GTK and Qt apps, OBS Studio, Kdenlive, Heroic, mpv, imv, and RetroArch
- The app icons, the mouse cursor, the input method, and the screen-share picker
- The keyboard backlight
- Several AI tools (Claude, Pi, Hermes, T3 Code, Herdr)

### Dark, light or both

The file's name says which it is: colors in `dark.toml` make a dark theme, colors in `light.toml` a light one, and every app is told the same.

Put both files in the folder and your theme has two halves, which the theme picker lets people switch between. Wallpapers for only one of them go in `dark/backgrounds` or `light/backgrounds`; those in `backgrounds` are for both.

The theme's name comes from its folder, so `tea-house` shows as Tea House. If that isn't how it's written, say so at the top of the color file: `name = "Rosé Pine"`.

### Boot and login screens

The unlock screen that asks for the drive password at boot, and the login greeter, draw the Reynard logo in your theme's `accent` color on its `background`, with the prompt styled from `foreground` and `red` for a wrong password. Nothing extra needs to be shipped per theme, and any `unlock.png` or `preview-unlock.png` is ignored.

### Theming apps Reynard doesn't cover

If you use an app that isn't in the list above, you can teach Reynard to theme it yourself with a template. Drop a file in `~/.config/reynard/themed/` named after the config it generates plus a `.tpl` extension, and write the config with `{{ background }}`, `{{ foreground }}`, `{{ accent }}`, `{{ red }}`, and the rest of the palette as placeholders. Every time you switch themes, the file is regenerated with that theme's colors.

Look at the built-in templates under `/usr/share/reynard/default/themed/` to see every available placeholder (`_strip` and `_rgb` modifiers included). Your custom templates under `~/.config/reynard/themed/` take priority over Reynard's own so you can also override how a built-in app gets themed.

### Distributing your theme

To share your theme, put it on a public git server, like GitHub. Then people can install it with that URL in Settings, under _Appearance > Themes_.

Name the repo `reynard-[themename]-theme`, and the theme shows correctly as just `[themename]` in the theme selection menu after installation. That `[themename]` becomes the theme's directory name, so there are rules for it:

- It must start with a letter, a digit, or an underscore.
- The rest may hold letters, digits, `.`, `_`, `+`, and `-`.
- Capitals are lowercased for you.
- Anything else, like a space, a quote, or a non-English character, is refused at install time.

So `reynard-tokyo-night-theme`, `reynard-flexoki_light-theme`, and `reynard-c++-theme` all install fine.

### What an installed theme can contain

Installing someone's theme should change what your desktop looks like, never what it runs. So Reynard treats the two kinds of theme differently:

- **A theme you write yourself** in `~/.config/reynard/themes` can contain whatever you like. It's your machine and your file, and Reynard applies all of it.
- **A theme installed from someone else's repo** with `reynard theme install` keeps everything that's color, and loses the handful of files that would run code on your machine.

What gets dropped from an installed theme, and why:

| File | Why it's dropped |
| --- | --- |
| Any `.lua` file | A theme's `hyprland.lua` is Lua your compositor runs at login |
| The terminal configs (`foot.ini`, `ghostty.conf`, `kitty.conf`) | A terminal config names the program your terminal starts |
| `reynard.vim`, `reynard-theme.el`, `mpv.conf`, `imv.conf` | Vim, Emacs, mpv, and imv can run commands from them |

Everything else still works exactly as the theme author wrote it: `btop.theme`, `chromium.theme`, `helix.toml`, `shell.toml`, the backgrounds and the previews are all kept. Only what was dropped gets regenerated from the theme's colors on your machine. So if you're distributing a theme, don't build it around those files.

Reynard tells the two kinds apart by whether the theme has its own git repo inside it, which is what `reynard theme install` leaves behind when it clones.
