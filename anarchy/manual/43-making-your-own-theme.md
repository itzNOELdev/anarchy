# Making Your Own Theme

A theme is a folder in `~/.config/anarchy/themes`. Its heart is one file of colors, `colors.toml`, which Anarchy turns into matching configs for every app it themes. As long as your theme is inside that folder, it's included in the theme selection menu.

There are two ways to make one:

- **By hand.** Copy one of the existing themes as a base (look in `/usr/share/anarchy/themes`), then tweak to your delight.
- **With Albino.** The included Albino application lets you create a new theme using a lovely GUI to play with colors and search for backgrounds. Start it from the apps grid on `Super + Alt + Space`.

### What colors.toml themes

The main file you have to tweak is `colors.toml`. It defines the color set that's used to generate configurations for:

- The entire Anarchy shell (top bar, menu, notifications, OSD, and lock screen) and Hyprland
- The terminal (Ghostty, Foot, Kitty) and btop
- Chromium-based browsers, Firefox, and Zen
- Neovim, Helix, VSCode, VSCodium, Grok Build, RSCode, Zed, Sublime Text, Vim, Emacs, and Obsidian
- GTK and Qt apps, OBS Studio, Kdenlive, Heroic, mpv, imv, and RetroArch
- The app icons, the mouse cursor, the input method, and the screen-share picker
- The keyboard backlight
- Several AI tools (Claude, Pi, Hermes, T3 Code, Herdr)

### Light mode

If you're making a light mode theme, set `mode = "light"` at the top of your `colors.toml`. Then it'll automatically be paired with light mode for all the apps. (Dropping an empty file called `light.mode` in the root of your theme works too.)

### Boot and login screens

The unlock screen that asks for the drive password at boot, and the login greeter, draw the Anarchy logo in your theme's `accent` color on its `background`, with the prompt styled from `foreground` and `red` for a wrong password. Nothing extra needs to be shipped per theme, and any `unlock.png` or `preview-unlock.png` is ignored.

### Theming apps Anarchy doesn't cover

If you use an app that isn't in the list above, you can teach Anarchy to theme it yourself with a template. Drop a file in `~/.config/anarchy/themed/` named after the config it generates plus a `.tpl` extension, and write the config with `{{ background }}`, `{{ foreground }}`, `{{ accent }}`, `{{ red }}`, `{{ color0 }}` through `{{ color15 }}`, and the rest of the palette as placeholders. Every time you switch themes, the file is regenerated with that theme's colors.

Look at the built-in templates under `/usr/share/anarchy/default/themed/` to see every available placeholder (`_strip` and `_rgb` modifiers included). Your custom templates under `~/.config/anarchy/themed/` take priority over Anarchy's own so you can also override how a built-in app gets themed.

### Distributing your theme

To share your theme, put it on a public git server, like GitHub. Then people can install it using _Appearance > Theme > Install_ in the Anarchy menu (`Super + Space`) with that URL.

Name the repo `anarchy-[themename]-theme`, and the theme shows correctly as just `[themename]` in the theme selection menu after installation. That `[themename]` becomes the theme's directory name, so there are rules for it:

- It must start with a letter, a digit, or an underscore.
- The rest may hold letters, digits, `.`, `_`, `+`, and `-`.
- Capitals are lowercased for you.
- Anything else, like a space, a quote, or a non-English character, is refused at install time.

So `anarchy-tokyo-night-theme`, `anarchy-flexoki_light-theme`, and `anarchy-c++-theme` all install fine.

### What an installed theme can contain

Installing someone's theme should change what your desktop looks like, never what it runs. So Anarchy treats the two kinds of theme differently:

- **A theme you write yourself** in `~/.config/anarchy/themes` can contain whatever you like. It's your machine and your file, and Anarchy applies all of it.
- **A theme installed from someone else's repo** with `anarchy theme install` keeps everything that's color, and loses the handful of files that would run code on your machine.

What gets dropped from an installed theme, and why:

| File | Why it's dropped |
| --- | --- |
| Any `.lua` file | A theme's `hyprland.lua` is Lua your compositor runs at login |
| The terminal configs (`foot.ini`, `ghostty.conf`, `kitty.conf`) | A terminal config names the program your terminal starts |
| `anarchy.vim`, `anarchy-theme.el`, `mpv.conf`, `imv.conf` | Vim, Emacs, mpv, and imv can run commands from them |
| `vscode.json` | It names a VSCode extension to install |

Everything else still works exactly as the theme author wrote it: `btop.theme`, `chromium.theme`, `helix.toml`, `shell.toml`, the backgrounds and the previews are all kept. Only what was dropped gets regenerated from `colors.toml` on your machine. So if you're distributing a theme, don't build it around those files.

Anarchy tells the two kinds apart by whether the theme has its own git repo inside it, which is what `anarchy theme install` leaves behind when it clones.
