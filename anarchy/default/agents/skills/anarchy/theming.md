# Themes, Backgrounds, and Fonts

Read this before changing themes, backgrounds, fonts, theme colors, app icons, or the boot screen.
Making a new theme follows the anarchy-make-theme skill.

## Theme Commands

```bash
anarchy theme list              # Show available themes
anarchy theme current           # Show current theme
anarchy theme set <name>        # Apply theme ("Tokyo Night" and "tokyo-night" both work)
anarchy theme bg next           # Cycle background
anarchy theme bg set <path>     # Use any image or video as the background
anarchy theme bg intro <enable|disable>  # Background intros
anarchy theme install <url>     # Install from git repo
```

Additional user backgrounds for any theme (stock or custom) go in
`~/.config/anarchy/backgrounds/<theme-slug>/`.

A theme installed from a git repo keeps everything but what runs code: its
`*.lua`, terminal configs, and `vscode.json` are regenerated from its
`colors.toml` instead, and named on stderr.

To change how Anarchy themes an app for every theme, write the template rather
than the theme: `~/.config/anarchy/themed/<config-name>.tpl` overrides the
built-in one. See `docs/theming.md` in the Anarchy repo.

## Customizing a Stock Theme

Never edit stock themes under `/usr/share/anarchy/themes/` — changes are lost
on update. Two safe options:

**Overlay (preferred for small tweaks):** create a user theme directory with
the SAME slug containing only the files you want to change. When the theme is
applied, the stock theme is copied first and your files win on top:

```bash
mkdir -p ~/.config/anarchy/themes/catppuccin
cp /usr/share/anarchy/themes/catppuccin/colors.toml ~/.config/anarchy/themes/catppuccin/
# Edit the copied colors.toml, then re-apply:
anarchy theme set catppuccin
```

**Fork:** copy the whole stock theme under a new name for a fully independent
variant:

```bash
cp -r /usr/share/anarchy/themes/catppuccin ~/.config/anarchy/themes/catppuccin-custom
# Edit ~/.config/anarchy/themes/catppuccin-custom/, then:
anarchy theme set catppuccin-custom
```

## Fonts

```bash
anarchy font list               # Available fonts
anarchy font current            # Current font
anarchy font set <name>         # Change the monospace font used everywhere
anarchy font cjk [jp|kr|sc|tc|hk|default]  # Glyph forms for Chinese, Japanese, and Korean text
```

`anarchy font list` shows installed Nerd Fonts; a new one comes from Settings (`den open fonts`), or `anarchy software install font-<name>` (`anarchy software list` names them).

## Mouse cursors

Open Settings on its Mouse Cursors page (`den open appearance/cursors`) to preview the sets. Kite is the default. It follows the current colors and stays selected across theme switches. Cursor themes installed from packages or into `~/.local/share/icons` are listed too and keep their own colors.

```bash
anarchy cursors list
anarchy cursors current
anarchy cursors set Kite
anarchy cursors install <git-repo-url>
anarchy cursors remove <name>
anarchy cursors set Adwaita
```

For a personal set, copy a directory from `$ANARCHY_PATH/default/cursors/sets/` into `~/.config/anarchy/cursors/` under a new lowercase name. Edit the SVG templates and hotspots in `cursors.toml`, then select it again. Leave generated XCursor files alone. Relaunch a client that still shows the old pointer from the app launcher.

## App Icons

Icon sets are chosen apart from themes:

```bash
anarchy icons list
anarchy icons set <name>
anarchy icons install <git-repo-url>
```

## Branding

The boot splash, its disk-unlock prompt and the login screen follow the theme's colors on their own.

```bash
anarchy branding about <image|text|reset> # The logo shown by About (anarchy launch about)
anarchy branding screensaver <image|text|reset>
```

## Screensaver

Terminal Effects, which animates the branding text, is the screensaver until another is picked. Anarchy ships one more, `medusa`, and others install from git repositories into `~/.config/anarchy/screensavers/`. Making a new one follows the `anarchy-make-screensaver` skill. Turning the idle screensaver off is `anarchy toggle screensaver`, and its timing is `idle.screensaver` in `shell.md`.

```bash
anarchy screensaver list
anarchy screensaver current
anarchy screensaver set <name>                # Pick it and show it; terminal-effects is the default
anarchy screensaver install <git-repo-url>
anarchy screensaver remove <name>
anarchy screensaver update
```
