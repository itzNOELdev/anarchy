# Themes, Backgrounds, and Fonts

Read this before changing themes, backgrounds, fonts, theme colors, app icons, or the boot screen.
Making a new theme follows the reynard-make-theme skill.

## Theme Commands

```bash
reynard theme list              # Show available themes
reynard theme current           # Show current theme
reynard theme set <name>        # Apply theme ("Tokyo Night" and "tokyo-night" both work)
reynard theme mode <dark|light|auto>  # For a theme with both: which half, or light by day and dark by night
reynard theme mode times 07:30 sunset  # When auto changes over
reynard theme bg next           # Cycle background
reynard theme bg set <path>     # Use any image or video as the background
reynard theme bg intro <enable|disable>  # Background intros
reynard theme install <url>     # Install from git repo
```

Additional user backgrounds for any theme (stock or custom) go in
`~/.config/reynard/backgrounds/<theme-slug>/`.

A theme installed from a git repo keeps everything but what runs code: its
`*.lua` and terminal configs are regenerated from its colors instead, and named on stderr.

To change how Reynard themes an app for every theme, write the template rather
than the theme: `~/.config/reynard/themed/<config-name>.tpl` overrides the
built-in one. See `docs/theming.md` in the Reynard repo.

## Customizing a Stock Theme

Never edit stock themes under `/usr/share/reynard/themes/` — changes are lost
on update. Two safe options:

**Overlay (preferred for small tweaks):** create a user theme directory with
the SAME slug containing only the files you want to change. When the theme is
applied, the stock theme is copied first and your files win on top:

```bash
mkdir -p ~/.config/reynard/themes/catppuccin
cp /usr/share/reynard/themes/catppuccin/dark.toml ~/.config/reynard/themes/catppuccin/
# Edit the copied dark.toml (light.toml is its light half), then re-apply:
reynard theme set catppuccin
```

**Fork:** copy the whole stock theme under a new name for a fully independent
variant:

```bash
cp -r /usr/share/reynard/themes/catppuccin ~/.config/reynard/themes/catppuccin-custom
# Edit ~/.config/reynard/themes/catppuccin-custom/, then:
reynard theme set catppuccin-custom
```

## Fonts

```bash
reynard font list               # Available fonts
reynard font current            # Current font
reynard font set <name>         # Change the monospace font used everywhere
reynard font cjk [jp|kr|sc|tc|hk|default]  # Glyph forms for Chinese, Japanese, and Korean text
```

`reynard font list` shows installed Nerd Fonts; a new one comes from Settings (`den open fonts`), or `reynard software install font-<name>` (`reynard software list` names them).

## Mouse cursors

Open Settings on its Mouse Cursors page (`den open appearance/cursors`) to preview the sets. Kite is the default. It follows the current colors and stays selected across theme switches. Cursor themes installed from packages or into `~/.local/share/icons` are listed too and keep their own colors.

```bash
reynard cursors list
reynard cursors current
reynard cursors set Kite
reynard cursors install <git-repo-url>
reynard cursors remove <name>
reynard cursors set Adwaita
```

For a personal set, copy a directory from `$REYNARD_PATH/default/cursors/sets/` into `~/.config/reynard/cursors/` under a new lowercase name. Edit the SVG templates and hotspots in `cursors.toml`, then select it again. Leave generated XCursor files alone. Relaunch a client that still shows the old pointer from the app launcher.

## App Icons

Icon sets are chosen apart from themes:

```bash
reynard icons list
reynard icons set <name>
reynard icons install <git-repo-url>
```

## Branding

The boot splash, its disk-unlock prompt and the login screen follow the theme's colors on their own.

```bash
reynard branding about <image|text|reset> # The logo shown by About (reynard launch about)
reynard branding screensaver <image|text|reset>
```

## Screensaver

Terminal Effects, which animates the branding picture or text, is the screensaver until another is picked. Reynard ships one more, `medusa`, and others install from git repositories into `~/.config/reynard/screensavers/`. Making a new one follows the `reynard-make-screensaver` skill. Turning the idle screensaver off is `reynard toggle screensaver`, and its timing is `idle.screensaver` in `shell.md`.

```bash
reynard screensaver list
reynard screensaver current
reynard screensaver set <name>                # Pick it and show it; terminal-effects is the default
reynard screensaver install <git-repo-url>
reynard screensaver remove <name>
reynard screensaver update
```
