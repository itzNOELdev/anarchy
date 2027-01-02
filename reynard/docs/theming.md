# Reynard theming

Reynard themes live under `themes/<name>/` in the source tree (installed at `/usr/share/reynard/themes/<name>/`), with optional user themes under `~/.config/reynard/themes/<name>/`. A theme is a folder with a `dark.toml`, a `light.toml` or both. Everything else is made from those colors with `default/themed/*.tpl` when `reynard-theme-set <name>` runs, so every app follows every theme the same way.

```text
themes/tokyo-night/            themes/catppuccin/
  dark.toml                      dark.toml
  preview.png                    light.toml
  backgrounds/                   dark/   preview.png, backgrounds/
                                 light/  preview.png, backgrounds/
```

A file's name says whether its colors are dark or light; nothing is guessed from them, and `mode` isn't written in it. The theme's name is its folder's, `tokyo-night` being Tokyo Night, unless a file says `name = "Rosé Pine"`. A theme with both keeps what belongs to one half in a `dark/` or `light/` folder; what lies beside them is shared by both.

Built-in themes ship only colors, `backgrounds/` and `preview.png`. Solitude alone also has a `hyprland.lua`, for its rounded corners. Users add backgrounds of their own in `~/.config/reynard/backgrounds/<name>/`, and the active image is the `~/.local/state/reynard/current/background` symlink. The preview is drawn from `default/theme-preview.svg.tpl` by `reynard-theme-preview themes/<name>/dark.toml themes/<name>/preview.png`; draw it again after changing the theme's colors. The icons and palette the switcher shows under it come from `reynard-theme-swatches`, which caches them for every theme.

## Dark, light and auto

For a theme with both halves, `reynard-theme-mode` keeps which one shows, `dark`, `light` or `auto`, in `~/.config/reynard/theme.json`. The theme picker, _Settings > Appearance > Themes_ and `reynard theme set <name> [dark|light|auto]` all go through it. A theme with one half ignores it.

Auto is light from sunrise and dark from sunset, or from times the user sets. The sun is worked out on the computer for the city the time zone is named after. Nothing polls: one systemd timer waits for the next change, rings on waking up if that passed during sleep, and is set again at login. While a window is fullscreen the change waits for it to close, on Hyprland's own events.

The boot splash and disk unlock prompt (`rouse` inside `90reynard-splash`), the login screen, and the shutdown icon take the theme's `background`, `foreground`, `accent` and `red` (or optional `splash_background`, `splash_foreground`, `splash_accent` and `splash_error` overrides in its color file), not images a theme ships ([boot-splash.md](boot-splash.md#colors)).

Each built-in theme starts with two generated stills using the centered wordmark from `logo.svg`: `backgrounds/1-<name>.webp` puts the banded wordmark on the theme's `background`, and `backgrounds/2-<name>.webp` puts the banded wordmark on a striped background, followed by the theme's wallpapers under `3-` through `5-`. The wordmark has five equal bands. The canvas has eleven equal stripes: a dark theme's run down from light to its `background`, a light one's from both edges to its `background` in the middle. Wordmark shades are adjusted to keep at least 3:1 contrast against what is behind them. `reynard-theme-bg-generate <color file> <backgrounds-dir>` redraws a theme's two stills from its current colors (writing them as `1-reynard.webp` and `2-reynard.webp`; rename them to the theme's `1-<name>.webp` and `2-<name>.webp` to refresh a shipped theme). A theme with no built-in or user backgrounds gets the canonical pair when it is set.

A theme can pair a still background with a silent intro video using matching filenames: `backgrounds/0-winding-road.webp` and `backgrounds/intros/0-winding-road.mp4`. The video plays automatically at login, when switching to that theme with this background selected, and when this background is chosen within the current theme (`reynard-theme-bg-set`, `reynard-theme-bg-next`, the background picker, or reselecting the theme). No registration, checksum file or manual setting is needed. Supported video extensions are `mp4`, `m4v`, `mov`, `webm`, `mkv` and `avi`. Intro videos stay inside the nested `intros/` directory so the background picker does not list them as looping wallpapers. An image selected from another directory looks for its intro in that directory's own `intros/`, so a same-named custom image cannot inherit a theme's video. The built-in themes ship no intros.

Aim for a video between five and seven seconds long that opens on its scene setup and ends on the matching still. The shell provides the opening crossfade, so an added fade from black is unnecessary. Pelt owns decoding, mute and the handoff back to that image. The theme picker prepares the highlighted theme's remembered intro offscreen, paused at its opening frame. Pelt keeps one prepared clip and an idle renderer for up to one minute, then releases them. A theme switch also starts preparation while its templates render; Pelt compares the selected video with the prepared clip before resuming it. Older Pelt versions use the ordinary startup path. Hyprland and the login screen's Hyprland use a black compositor background. On a fresh login, the startup cover (`shell/startup-cover.qml`, an instance of its own that `reynard-launch-shell` starts ahead of a session's first shell) draws the boot splash's look, the theme's background with the logo and a progress bar, above the bar and wallpaper until the bar has loaded and Pelt has a moving video frame; the shell then tells it to reveal, and it fills its bar and fades out over 420 ms, showing both together. With intros disabled or unavailable, it waits for the still to be ready instead. A ten-second deadline releases the cover if a missing wallpaper or failed plugin never becomes ready. Ordinary shell restarts preload the selected still alongside the bar without mapping that login cover. Login intros use the Hyprland instance signature, so logging out and back in plays the intro again. The launcher consumes the current session before waiting up to five seconds for Pelt. Shell restarts and a daemon starting after that window cannot play a delayed intro. The shell's `BackgroundSwitch` service sequences every change that involves an intro: `reynard-theme-set` puts up its cover and hands the rest over with `reynard-shell shell playThemeIntro`, and `reynard-theme-bg-set` hands a whole background change over with `reynard-shell shell switchBackground`. Each step waits on the event that allows it: the background link moves once the cover is on screen, the new still goes in under the cover before Pelt starts the clip in its first-frame mode, and the cover fades once the clip is moving. An interrupted video supplies its currently playing frame as the outgoing snapshot. Rapid selections wait for the previous opening fade to finish before capturing it. Theme replacement and playback wait for the outgoing cover to decode and reach the compositor on every screen. A persistent layer holds that outgoing wallpaper until Pelt hides the shell background and reports a ready video with an advancing playback position and no outgoing still transition, then crossfades it over 420 ms while applying the new bar palette. The shell retains its background service and decoded wallpaper while it is hidden, so handing the still back does not recreate them. App retints wait until the opening crossfade completes, with a three-second bound, so they do not compete with its first frames. The compositor reload waits until playback finishes because reloading Hyprland pauses video presentation. A switch superseded during its intro carries its reload over until no intro plays. Failed playback releases the pending palette, and a newer theme invalidates the older handoff. A background change uses the same cover and crossfade with the unchanged palette and no compositor reload; reselecting the background already shown plays nothing. A change to a still without an intro of its own, made while an intro plays, holds the playing frame under the cover and opens it with the ordinary slanted cut once Pelt hands the desktop back. Refreshing a theme and headless setup do not trigger intros. Appearance > Animations suppresses playback along with the other animations. The `reynard theme bg intro toggle` command can toggle intros separately.

A still can also have a loop under the same name in `backgrounds/loops/`, such as `backgrounds/loops/0-winding-road.mp4`. Pelt plays it in the still's place, after the still's intro if it has one, and goes back to the still when animations are turned off or the machine runs on battery, since decoding a loop costs a laptop several watts. It resumes on AC power. The background link keeps naming the still, so the background picker, cycling, theme memory and the lock screen only ever see stills. A loop's first frame is its still and its last frame leads straight back into it, so it repeats without a jump. Keep the motion small and steady through the whole clip, since easing in or out at the ends reads as the picture starting and stopping. Keep a loop to twenty seconds or less, so its file stays small. Encode it as H.264 at no more than the still's size, with one keyframe per loop, no B-frames, and colour tags matching the matrix it was encoded with, so its first frame matches the still on screen. Starship includes an accretion disk loop.

A theme installed from a git repo is held to a much shorter list; see [What an installed theme may not ship](#what-an-installed-theme-may-not-ship).

## Theme activation flow

`reynard-theme-set <name>` builds a clean staging directory at
`~/.local/state/reynard/current/next-theme`:

1. Ask `reynard-theme-mode` which half to show, dark or light.
2. Copy the first-party theme from `themes/<name>/`, then that half's own folder over it.
3. Overlay `~/.config/reynard/themes/<name>/` the same way, in full when the user wrote it and filtered when it came from a git repo, naming anything it dropped on stderr.
4. Write the half's color file as `colors.toml`, with `mode = "dark"` or `mode = "light"` as its first line. Apps and scripts read the current theme from there and never look for the half themselves.
5. Run `reynard-theme-set-templates` to render templates into the staging theme.
6. Move the staging theme into `~/.local/state/reynard/current/theme`, write `~/.local/state/reynard/current/theme.name`, and notify the running shell.

Existing files are never overwritten by a template, so a `shell.toml` or `hyprland.lua` a theme ships wins over `default/themed/shell.toml.tpl` or `hyprland.lua.tpl`.

User templates in `~/.config/reynard/themed/*.tpl` are processed before the
built-in templates. If a user template has the same output filename as a
built-in template, the built-in output is skipped.

After activation, `reynard-theme-set` retints what is on screen first: the terminals and the programs inside them (`visible_theme_commands`), plus the Hyprland reload when no background intro is playing (an intro reloads after playback). Those run in parallel and the command waits for them. The rest of the apps — GTK, the browser policy, editors, agents, the keyboard backlight (`other_theme_commands`) — then retint in parallel, followed by the `theme-set` hook (`~/.config/reynard/hooks/theme-set*`, theme name in `$1`). During an intro they wait for its reveal first.

A switch from the theme picker, the menu or a script does not wait for that second group: the command returns and the group finishes in the background, writing its output to `~/.local/state/reynard/theme-set.log` and naming any retint that failed in a notification. Run in a terminal, or with `REYNARD_THEME_WAIT=1`, it waits for everything and reports failures on stderr, so a browser policy update can ask for a sudo password there. A systemd service or timer that sets the theme should set `REYNARD_THEME_WAIT=1` as well: when a oneshot unit finishes, systemd stops whatever is left in its cgroup, and the background group with it. A failed retint never changes the exit status. Batches from quick successive switches run one at a time, and a batch whose theme was replaced before it got its turn skips the retints (its hook still runs), so an older theme's slow write can't land after a newer one. Making a new app follow theme changes means adding its restart/retint command to one of the two lists in `bin/reynard-theme-set`. Runs serialize on a `flock`, so scripted theme changes queue instead of racing.

Last, it starts `reynard-theme-set-herdr-machines` detached. That command sets the same theme on every enabled `herdr machine list` target that runs Reynard, over SSH inside the remote's live Hyprland session, and logs each machine's result to `~/.local/state/reynard/theme-set-herdr-machines.log`. Sync is off by default. The `herdr-theme-sync` toggle turns it on, and a machine only sends and accepts themes while it is on. A mirrored change carries `REYNARD_THEME_SYNC_FROM`, so the receiving machine never sends it on.

On bootc image upgrades and rollbacks, `/usr/share/reynard/` switches atomically while `~/.local/state/reynard/current/` stays in `$HOME`. At session startup (`default/hypr/autostart.lua`), `reynard-theme-ensure` checks the rendered theme inputs and `/usr/share/reynard/build-id` and re-renders automatically when the running image changed built-in theme definitions or templates, preserving the selected `~/.local/state/reynard/current/theme.name`.

## Herdr desktop app

`herdr-app.json.tpl` generates the Herdr desktop app's terminal palette and primary-button colors, and `reynard-theme-set-herdr-app` publishes it atomically as `themes/reynard.json` in Herdr's home (`$HERDR_APP_HOME`, otherwise `$XDG_CONFIG_HOME/herdr-app`, otherwise `~/.config/herdr-app`) when that home exists. Herdr 0.1.11 and newer reload that file live. This is separate from the terminal Herdr client's remote-machine theme mirroring above.

A theme switch only replaces that file: it never contacts Herdr, touches its `settings.json` or reselects a theme, so a theme picked inside Herdr stays picked. Selecting Reynard is `reynard-theme-set-herdr-app --activate`, which runs `herdr-app do app.theme --name reynard` against the running window. The Herdr installer runs that once the freshly installed app opens. Herdr keeps one theme choice for light and one for dark and `app.theme` sets the half that matches the palette, so the other appearance keeps its own choice until Reynard is picked there too.

The helper holds the theme-switch staging lock while it reads and publishes, so a queued run can't publish an older palette. A palette with unresolved or invalid colors keeps the last good theme and skips without failing the switch.

## What an installed theme may not ship

`themes/<name>/` in this repo is Reynard's own code and is trusted. So is a theme the user wrote by hand in `~/.config/reynard/themes/<name>/`: it is their machine and their file, and both stage in full.

`reynard theme install <url>` is different. It clones a stranger's git repo straight into that same directory, so the contents are whatever the theme author pushed. `reynard-theme-set` tells the two apart the way `reynard-theme-extras` already does — a `.git` directory means it was cloned, while a plain directory or a symlink to a working copy is the user's own — and from a cloned one it drops only what can run code:

- any `*.lua` — Hyprland `require`s a theme's `hyprland.lua` at login, and Neovim loads its `neovim.lua` at startup
- `alacritty.toml`, `foot.ini`, `ghostty.conf`, `kitty.conf` — each names the program the terminal launches
- `reynard.vim`, `reynard-theme.el` — scripts that Vim and Emacs run
- `mpv.conf`, `imv.conf` — can load scripts, or bind keys to commands

Symlinks are dropped with them, at any depth; in a cloned theme they point wherever the theme author chose. Everything a cloned theme ships that is colour is kept, including files Reynard would otherwise have generated — `btop.theme`, `chromium.theme`, `helix.toml`, `shell.toml`, `keyboard.rgb` and the rest — so a theme can still say exactly how it wants each app to look. What is dropped gets generated from `default/themed/*.tpl` instead, and is named on stderr.

A denylist is only right while it is maintained. Adding a template for another terminal, or for another editor that loads Lua, means adding it to `INSTALLED_THEME_DENIED` in `bin/reynard-theme-set`; `test/shell.d/theme-staging-test.sh` fails on any `default/themed/*.tpl` whose output is recorded as neither code nor colour, so a new template cannot be added without that decision being made.

The restriction lives in `reynard-theme-set` rather than in `reynard-theme-install` on purpose. Filtering at staging also covers themes installed before the rule existed and files a theme gains later through `reynard theme update`.

What this does not cover: a theme distributed as an archive rather than a git repo, extracted into `~/.config/reynard/themes/` by hand, is indistinguishable from one the user wrote and stages in full. `reynard theme install` only takes git URLs, so the supported path is always filtered, but the check is a statement about where a theme came from and not a sandbox.

## Color files

`dark.toml` and `light.toml` provide the palette keys used by templates. Keys are grouped
semantic-first: accent/selection/muted/cursor, then the window borders, then the app icons, then the backgrounds, then the
foregrounds, then the named colors:

```toml
accent = "#7aa2f7"
selection = "#292e42"
selection_foreground = "#c0caf5"
muted = "#414868"
cursor = "#7aa2f7"

active_border = "#7aa2f7"
active_border_end = "#ad8ee6"
inactive_border = "#292e42"

icon_main = "#7aa2f7"
icon_mark = "#bb9af7"

background = "#1a1b26"
dark_background = "#13141c"
darker_background = "#0e0e14"
lighter_background = "#24283b"

foreground = "#a9b1d6"
dark_foreground = "#565f89"
light_foreground = "#b4bee6"
bright_foreground = "#c0caf5"

red = "#f7768e"
blue = "#7aa2f7"
```

Every theme Reynard ships sets the same 32 colors. A key another theme leaves out is worked out from the rest by `reynard-theme-color`: the borders from `accent` and `selection`, `cursor` and `selection_foreground` from `bright_foreground`.

The focused window's border blends from `active_border` to `active_border_end` at 45 degrees, and `inactive_border` is every other window's. A theme that wants another angle, more colors or see-through borders ships its own `hyprland.lua`.

Any key can be referenced from a template with `{{ key }}`. The foundational
shell palette is loaded from:

- `foreground` — primary readable text color
- `background` — primary background color
- `accent` — highlights, borders and the current item
- `muted` — de-emphasized elements (comments, placeholders, dividers)
- `red` — the shell's urgent role; there is no `urgent` palette key

The neutral ramp is centered on `background -> bright_foreground`. Dark themes
should read from darkest to lightest; light themes should read from lightest to
darkest. Terminal and editor cursors use `cursor`. `selection` is the
text-selection background stop in that ramp, and `selection_foreground` the text on it. Use
`reynard dev theme-preview [theme]` to inspect that ramp, including
`dark_background`, `darker_background`, and a selected-text sample.

## Template placeholders

Templates are plain files ending in `.tpl`. `reynard-theme-set-templates`
replaces placeholders with values from the staged `colors.toml`.

### Color placeholders

For a color key such as `accent = "#7aa2f7"`:

| Placeholder | Output |
|-------------|--------|
| `{{ accent }}` | `#7aa2f7` |
| `{{ accent_strip }}` | `7aa2f7` |
| `{{ accent_rgb }}` | `122,162,247` |

### Color mixing

`mix`, `mix_strip`, and `mix_rgb` blend two hex colors by a fraction or
percentage:

```text
{{ mix background foreground 15% }}
{{ mix_strip background accent 0.35 }}
{{ mix_rgb background foreground 50 }}
```

## `shell.toml`

`shell.toml` contains shell surface roles, control states, spacing, typography,
and bar sizing. The default generated file comes from
`default/themed/shell.toml.tpl`.

Themes can override the entire generated file by shipping `shell.toml`, or just
one section by shipping `shell.<section>.toml`. For example,
`shell.lock.toml` replaces only the `[lock]` section after the default
`shell.toml` has been generated:

```toml
text        = "#ffffff"
placeholder = "#ffffff"
border      = "#ffffff"
```

The filename decides the target section, so the `[lock]` header is optional.

The running shell reads `shell.toml` into two QML singletons:

- `Color` for palette and surface roles like `Commons.Color.menu.border`.
- `Style` for controls, spacing, font scale, corner radius, and bar sizing.

### Borders

Shell border tokens accept either a solid color or a gradient in the same key:

```toml
[notifications]
border = "#7aa2f7"
```

or:

```toml
[notifications]
border = "rgba(33ccffee) rgba(00ff99ee) 45deg"
```

Do not add a separate `border-gradient` key for new themes. The parser still
accepts `border-gradient` and `*-border-gradient` for compatibility with older
configs, but the canonical form is the border key itself.

Border alphas apply to solid borders and to every gradient stop:

```toml
[notifications]
border       = "rgba(33ccffee) rgba(00ff99ee) 45deg"
border-alpha = 0.8
```

If a color stop already includes alpha, the stop alpha and `border-alpha` are
combined.

### Border widths

Border widths accept CSS-style lists:

```toml
border-width = 2          # all sides
border-width = "2 4"      # top/bottom, right/left
border-width = "2 4 6"    # top, right/left, bottom
border-width = "2 4 6 8"  # top, right, bottom, left
```

Per-side keys override the list:

```toml
[notifications]
border-width = 2
border-width-left = 6
```

That gives notifications a 2px border on the top, right, and bottom, and a 6px
left edge.

State-specific borders follow the same pattern. A selected menu row can use a
different width from the card border:

```toml
[menu]
selected-border = "accent"
selected-border-width = "1 1 1 4"
```

For state-specific surfaces such as lock and polkit, the token name prefixes
the width key:

```toml
[lock]
border-active = "rgba(33ccffee) rgba(00ff99ee) 45deg"
border-active-width-left = 6
```

### Control borders

`[controls]` governs shared controls such as buttons, dropdowns, text fields,
toggles, and cursor rows. Each state has a fill color, optional border value,
border width, and border alpha:

```toml
[controls]
normal-color        = "#a9b1d6"
normal-border       = "#a9b1d6"
normal-border-width = 1
normal-border-alpha = 0.4

hover-cursor-color        = "#a9b1d6"
hover-cursor-border       = "#a9b1d6"
hover-cursor-border-width = 1
hover-cursor-border-alpha = 0.25
```

The `*-border` keys can also be gradients:

```toml
[controls]
focus-border = "rgba(33ccffee) rgba(00ff99ee) 45deg"
focus-border-width = "2 2 2 4"
```

Set a border width to `0` to keep the fill but remove that state border.

### Surface sections

Common shell sections include:

- `[bar]`
- `[controls]`
- `[popups]`
- `[tooltip]`
- `[notifications]`
- `[launcher]`
- `[menu]`
- `[polkit]`
- `[lock]`
- `[image-picker]`
- `[spacing]`
- `[font]`

Clipboard and emojis inherit menu tokens. Popups are used by bar flyouts,
dropdowns, OSD, and popup cards.

## QML border API

Plugin and shell QML should use `BorderSurface` for theme-aware borders:

```qml
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BorderSurface {
  color: Commons.Color.popups.background
  borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, 2)
  padding: Style.spacing.popupPadding

  Item {
    anchors.fill: parent
    anchors.topMargin: parent.contentTopInset
    anchors.rightMargin: parent.contentRightInset
    anchors.bottomMargin: parent.contentBottomInset
    anchors.leftMargin: parent.contentLeftInset
  }
}
```

Use `Border.surfaceSpec(section, token, fallbackColor, fallbackWidth, alphaKey)`
for shell theme tokens (the optional `alphaKey` names the alpha token, e.g.
`"border-alpha"`), `Border.controlSpec(state, foreground, accent, urgent)` for
shared controls, and `Border.flat(color, width)` for a deliberate local border
that should not be overridden by the active theme. `Commons.Color.<section>.border` is the
flat first-stop color for consumers that cannot render full border specs.

## Hyprland templates

Hyprland theme output is generated from `default/themed/hyprland.lua.tpl`.
It sets the window and group borders from `active_border`, `active_border_end` and `inactive_border`.

## Fcitx candidate window

The input method's candidate window is drawn by Fcitx's classicui, from `default/themed/fcitx5-theme.conf.tpl`. `reynard-theme-set-fcitx5` copies the rendered file to `~/.local/share/fcitx5/themes/reynard/theme.conf`, links fcitx5's neutral grey page and menu glyphs beside it, and asks a running Fcitx to reload classicui without starting one. Initial setup runs it with `--activate`, which also points `Theme` and `DarkTheme` in `~/.config/fcitx5/conf/classicui.conf` at `reynard`, writing through a symlinked file. It replaces only fcitx5's stock `default` and `default-dark`, which a configtool save writes even when only the font changed, so a theme the user installed is kept. Theme switches never reselect it, so choosing fcitx5's own theme afterwards sticks.

## RetroArch menu

The RetroArch installer sets RetroArch to RGUI, its 240-line pixel menu, with a custom preset at `~/.config/retroarch/reynard/rgui-theme.cfg`. `reynard-theme-set-retroarch` writes that preset on every theme switch, and does nothing on a machine without `~/.config/retroarch`: the menu's text colors, and a Sunset Grid wallpaper drawn from the palette for each menu aspect ratio the installer can pick (4:3, 16:9, 16:10, 21:9). RGUI silently drops a wallpaper that is not exactly its framebuffer size (320, 426, 384 and 560 by 240), and names each ratio's wallpaper with its own preset key. The sun sits low on the right so the box art RGUI shows top-right in a playlist stays clear of it. RetroArch reads the preset at startup and rewrites `retroarch.cfg` when it exits, so a switch shows on its next launch and nothing here edits `retroarch.cfg`.

## GTK apps

`reynard-theme-set-gnome` gives GTK apps the theme's colors, rendered from `default/themed/gtk4.css.tpl` and `gtk3.css.tpl`, and switches the ones that are open.

- GTK 4 and libadwaita: the colors go in `~/.config/gtk-4.0/reynard.css`, which `gtk.css` imports; the rest of `gtk.css` is the user's. GTK keeps `gtk.css` in memory but reads its imports again when the contrast setting changes, so the command changes `high-contrast` and puts it straight back. An app that was open before the import was there needs one restart.
- GTK 3: `~/.local/share/themes/` gets an `adw-gtk3` and an `adw-gtk3-dark`, each a copy of the system's with the colors added. GTK 3 loads a theme when its name changes, so the command goes by way of the other name. A theme of that name the user put there is left alone.
- GTK 4 without libadwaita: such an app looks for the theme GTK 3 uses, so each copy has its GTK 4 half too, and takes the colors from `gtk.css`.

Flatpak apps, installed for the user or the system, get read-only access to `~/.config/gtk-4.0`, `~/.config/gtk-3.0`, `~/.local/share/themes`, `~/.themes`, `~/.local/share/icons` and `~/.config/fontconfig` (the monospace font `reynard-font-set` writes there) through a global override, so they have the colors, and the user's own GTK styling, too. Flatpak never shares a folder under `/usr` in place; it shows apps the system's icons at `/run/host/share/icons` by itself, and the system's GTK 3 theme is in the copy. `flatpak override --user --nofilesystem=<folder>` refuses one of them for good. `reynard toggle skip-gtk-theme-changes` leaves the colors out, from the next theme switch.

## Qt apps

Qt apps are themed by [`moult`](../../moult/README.md), Reynard's fork of qtengine, which keeps that name inside Qt (`QT_QPA_PLATFORMTHEME=qtengine` in `default/hypr/envs.lua`), configured by `~/.config/qtengine/config.json`, seeded from `config/qtengine/config.json`. Its `style` is KDE's Breeze, from `plasma-breeze-qt6` and `plasma-breeze-qt5`; an app that can't load it gets Qt's own Fusion. Its `quickStyle` is `org.kde.desktop`, which draws Qt Quick's controls with that same style, from `kf6-qqc2-desktop-style` and `kf5-qqc2-desktop-style`. In a Qt Quick app without widgets, that takes the style's name from `widgetStyle` in `~/.config/kdeglobals`, which `reynard-theme-set-qt` writes. Its `colorScheme` points at `~/.local/state/reynard/current/theme/qtengine.colors`, a KDE color scheme rendered from `default/themed/qtengine.colors.tpl`; a theme can ship its own `qtengine.colors` instead. qtengine layers `~/.config/kdeglobals` under that file, so the template defines colour roles for both normal and inactive groups. KColorScheme selects an existing inactive subgroup instead of the normal group; omitting one would let a KDE install supply its unfocused-window colours. Content (lists, text fields, editors) sits on `background`, the color a theme's hues are drawn against in the terminal, and the window chrome around it on `dark_background`.
Switching themes needs no retint for the palette. The first Qt process to start (normally the shell) claims `org.qtengine.ConfigWatcher` on the session bus and watches the config and the color scheme file; swapping in the new theme directory replaces the file, and that process tells every Qt app to reload. QWidget and Qt Quick apps, of Qt 6 and Qt 5 alike, repaint with the new palette. KDE apps that choose Breeze and their own color scheme are left to do so.

The icon theme lives in the config rather than the theme. `moult` uses `breeze-dark` on a dark color scheme and `breeze` on a light one, whichever of them `.theme.iconTheme` names, and running apps reload their icons with the colors. Breeze's icons take their colours from the color scheme, and KDE's apps ask for icons that GTK's Adwaita doesn't have. Native file dialogs are delegated to the XDG desktop portal (`misc.dialogTheme`), and `config/xdg-desktop-portal/hyprland-portals.conf` sends the file chooser to Files (`stash chooser`), falling back to the GTK one where Files doesn't provide it, so Qt and GTK apps alike get Files' Open and Save dialogs.

Flatpak apps can't load qtengine, but KDE's Flatpak runtime has Breeze and KDE's own platform theme, and lets every app on it read `~/.config/kdeglobals`. So `reynard-theme-set-qt` puts the color scheme, Breeze and the icon theme there, keeps the rest of the file, and sets `QT_QPA_PLATFORMTHEME=kde` in the global Flatpak override, unless that names the variable already. Kdenlive chooses Breeze Dark for itself on its first run, so it gets the scheme under that name in its own data folder; the first theme switch after that run sets it to follow `kdeglobals` instead, unless another scheme was chosen in its menu, and it changes live once it is reopened. Then it tells each open Flatpak app to read the file again, with the two signals KDE itself uses: KConfig's `ConfigChanged`, which Breeze recolors menu bars and toolbars on, and the settings portal's `SettingChanged`, which KDE's platform theme listens for in a sandbox. They go to one app at a time, because a sandbox keeps KDE's broadcasts out, and so that one can be left out. Apps that choose a color scheme of their own, such as Haruna, always need reopening.

## Apps that can't change while open

An app that crashes when its colors change is named in `default/reynard/theme-live.skips`, or in the user's `~/.config/reynard/theme-live.skips`, with its toolkit. It keeps its colors while it is open, a notification says so, and it has the new ones when it is next opened. Every other app still changes at once. `reynard-theme-live-skips` reads both files, and each toolkit leaves the app out in its own way:

- `qt`: `reynard-theme-set-qt` doesn't signal the Flatpak, and in an app that isn't one `moult` ignores the change.
- `gtk4`: `reynard-theme-set-gnome` starts the Flatpak with libadwaita's `ADW_DEBUG_COLOR_SCHEME` and `ADW_DEBUG_HIGH_CONTRAST` set, in the app's own override. With them set libadwaita doesn't follow the desktop's, so nothing reloads. It works for libadwaita apps only.

GTK 3 has no way to leave one app out: it loads its theme again whenever the setting changes, even with `GTK_THEME` set.

## Editors, viewers and other apps

These get their colors from a template and a command of their own. Each command chooses the Reynard theme only where nothing is chosen yet, so what the user picked in the app, or their own config, stays.

| App | Template | Command | An open one changes |
| --- | --- | --- | --- |
| OBS Studio | `obs.ovt.tpl`, a variant of OBS's Yami | `reynard-theme-set-obs` | at once |
| Heroic | `heroic.css.tpl` | `reynard-theme-set-heroic` | when reopened |
| Vim | `reynard.vim.tpl` | `reynard-theme-set-vim`, once, at install | when it next has the focus |
| Emacs | `reynard-theme.el.tpl` | `reynard-theme-set-emacs`, once, at install | when it next has the focus |
| mpv | `mpv.conf.tpl`, included by `mpv.conf` | `reynard-theme-set-viewers` | when reopened |
| imv | `imv.conf.tpl`, which imv's `config` links to | `reynard-theme-set-viewers` | when reopened |

Satty is a GTK 4 app and takes the GTK colors.

## Mouse cursors

`reynard cursors set <name>` selects a directory under `default/cursors/sets/` or `~/.config/reynard/cursors/`. Built-in names are reserved. With no pick, Reynard uses Kite (`DEFAULT` in `bin/reynard-cursors`), and removing the set in use goes back to it. Adwaita uses the installed `adwaita-cursors` directly. Settings' Mouse Cursors page shows previews rendered in the current colors. `reynard cursors install <git-url>` takes a shallow snapshot, strips `reynard-` and `-cursors` from the repository name, validates and renders it before publishing, and refuses to overwrite a set. Remove and reinstall to replace a snapshot.

XCursor themes installed by packages or by hand (`~/.local/share/icons`, `~/.icons`, `/usr/local/share/icons`, `/usr/share/icons`, first match wins) are listed too, by directory name, and published under that name without recoloring. Only plain names (`[A-Za-z0-9][A-Za-z0-9._+-]`, up to 100 characters) are offered, because the name reaches `hyprctl eval`, the Lua session environment and child environments. A name that matches a Reynard set, `default` and Reynard's own renders are skipped. Their previews come from their own XCursor files, read with size and bounds limits. If the theme is uninstalled later, the next refresh falls back to Adwaita and keeps the pick.

### Drawing a set

Start with Kite. Its original artwork lives in its SVG templates, released under this repository's GPL-3.0 license. Each set has a flat `cursors.toml`. Keys are the standard cursor names in `default/cursors/render.py`. Coordinates are zero-based on a 24 × 24 canvas. A static shape gives its hotspot. A set may add `fixed-edge`, an arrow pointing up, which Perk shows with Kite at a window's edge that can't be moved; the resize shapes have two heads. An animation adds its frame duration in milliseconds and frame count.

```toml
default = [3, 2]
wait = [12, 12, 90, 8]
```

This example takes `default.svg.tpl` and `wait-0.svg.tpl` through `wait-7.svg.tpl`. The default shape is required. A missing shape uses the corresponding system Adwaita image or the set's default. Legacy X11 and toolkit names link to their matching shapes.

```xml
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
  <path d="M3 2L20 14L12 14L7 21Z" fill="{{ body }}" stroke="{{ edge }}" stroke-width="2"/>
  <path d="M3 2L12 14L7 21Z" fill="{{ accent }}"/>
</svg>
```

- Use ASCII and up to 32 direct paths per SVG. Spell out each absolute command (`M L H V Q C Z`) with space-separated numbers of at most two integer and two fractional digits. Each path gets up to 4096 characters of data.
- Give every path a fill. Paint is `none`, `{{ body }}`, `{{ edge }}` or `{{ accent }}`. Strokes have round joins and caps, with width 1 through 6.5 in half steps. Optional attributes are `transform="rotate(90 12 12)"` with an integer angle and `shape-rendering="crispEdges"` for pixel art.
- The renderer rebuilds the SVG using only those elements and values before handing it to librsvg and Cairo. It rejects declarations, entities, references, scripts, empty frames, links, subdirectories and extra files. Optional documentation files are `README.md`, `LICENSE` and `LICENSE.md`. The limits are 68 files, 16 KiB each, 64 total frames, 16 per shape and 40–1000 ms per frame.
- The body and outline use foreground and background with a minimum contrast ratio of 7 to 1. A lower-contrast palette gets a near-black and white pair with the same polarity. The accent moves toward the body color until small marks against the outline have at least 4.5 to 1 contrast.

### Shaking and effects

Perk (`perk/`), a Hyprland plugin, enlarges the cursor while the mouse is shaken and can have it lean as it moves. `default/reynard/cursor.toml` holds the defaults, and a theme's `shell.toml` and then the user's can set the same keys under `[cursor]`. `default/hypr/cursor.lua` reads the three and loads the plugin, or leaves it out when both are off or the package is missing. `reynard cursors shake` and `reynard cursors effect` write the user's choice.

### Publication and reload

The choice in `~/.local/state/reynard/current/cursors.name` and the name apps use in `cursors.theme` are replaced by rename under `.cursors.lock`. `reynard-theme-set-cursors` reads the choice after taking the lock, in the deferred retint batch or during headless setup. A broken selection restores Adwaita for that run and keeps the pick for a later repair. Theme changes never select a set.

The renderer writes premultiplied XCursor images at 24, 32, 48, 64 and 96 px under `$XDG_DATA_HOME/icons` (normally `~/.local/share/icons`). A digest of the renderer, resolved colors, metadata and drawings names the finished directory, so clients that cache by theme name see a new name on recolor. Publication is a single directory rename, and `Reynard` beside it is a link to the render in use. `cursors.theme`, the environment, X resources and Flatpak name the link, so an app started before a recolor still finds its cursor. Hyprland, Perk and GTK are told the render's own name, as they load a cursor again only under another one. The render before it is removed once they have been told, and kept until the next change when they could not be.

A set that draws every shape, as Kite does, is also written into the same directory in Hyprland's own cursor format, as SVG. Hyprland uses it for the shapes it draws itself, which stay sharp at any size; apps that load their own cursors use the XCursor images.

Hyprland reads the name at login. Live application uses `hyprctl setcursor` and `hl.env`, GNOME interface cursor settings, D-Bus and systemd activation variables, and XWayland resources when `xrdb` is available. The launcher rereads the name for new processes, including Qt clients. When Flatpak is installed, a per-user override sets the cursor theme and size and supplies a search path through the existing read-only host icon mounts unless one is already configured. No additional filesystem permission is needed. Flatpak doesn't mount `~/.icons`, so an app without home access shows its fallback cursor for a theme that lives only there; move the theme to `~/.local/share/icons` to cover those apps. Already-running clients that cache images or inherited environment variables may need a relaunch.

## App icons

The launcher and dock show an **icon set**: a directory of app icons, picked on its own with `reynard icons set <name>` or _Appearance > Icons_, which opens the picker the theme switcher uses over one large preview per set (`reynard-icons-switcher`). A set and a theme are separate choices. The set says what each icon looks like, the theme says which colors it is drawn in, and a theme ships no icons of its own.

Each file in a set is named after the `Icon=` of the desktop entry it is for, so a set may draw any app. Flatpak exports can use the full app ID as `Icon=`, so Papercraft includes aliases for catalog apps whose Flatpak icon name differs from the native entry:

- `<icon name>.svg.tpl` is a template, drawn in the current theme's colors and redrawn on every theme switch.
- `<icon name>.svg` is a finished drawing, used as it is under every theme.

Print Settings asks for the `printer` device icon, so its file is `printer.svg.tpl`; it shows in the launcher and dock, while GTK apps keep reading the icon theme's printer.

Folders are files of a set too. Stash shows `folder`, and `folder-documents`, `folder-download`, `folder-music`, `folder-pictures`, `folder-videos`, `folder-templates`, `folder-publicshare` and `user-desktop` for the standard folders. Folders with a well-known name (the list is `Theme::folderGlyph` in `stash/src/theme.cpp`) in the home folder or in a standard one get `folder-apps`, `folder-archives`, `folder-backups`, `folder-books`, `folder-camera`, `folder-cloud`, `folder-code`, `folder-fonts`, `folder-games`, `folder-notes`, `folder-projects`, `folder-recordings`, `folder-school`, `folder-screenshots`, `folder-themes`, `folder-wallpapers` or `folder-work`. One a set leaves out is shown as its plain `folder`. When Stash is set to Papercraft while the desktop uses another set, it fills in the templates itself from `current/icons.roles`, so a folder template keeps to the colors listed there.

A titlebar shows the icon its window's desktop entry names in `X-Reynard-Titlebar-Icon` in place of its `Icon=`, when the entry has one and that icon is installed (`reynard-hyprland-titlebars` reads it). It is for an icon drawn as a window of its own, which on a titlebar is a window inside a window: an agent's launcher icon is its logo in a terminal window, so `reynard-agent-claude.desktop` names `reynard-agent-claude-logo`, the logo alone; `foot.desktop` names `reynard-terminal-logo`, the terminal prompt and cursor without a window; `Activity Monitor.desktop` names `btop-logo`, an activity pulse without a window; and Herdr names `herdr-app`, the ram its desktop app already has. A set draws such an icon as it does any other, in a file named after it (`reynard-agent-claude-logo.svg.tpl`); under a set that doesn't draw it the titlebar shows the entry's `Icon=`. The launcher and dock never read the key. A new agent launcher gets a `-logo` drawing in each built-in set beside its framed one.

| Set | Where | What it draws |
|-----|-------|---------------|
| `papercraft` (the default) | `icons/papercraft/` | Reynard's desktop apps (`Stash`, `Snare`, `Albino`, `Warren`, `Trail`), the launcher's Terminal (`Ghostty`, `Foot`, `Kitty`), Browser (`Helium`, `Brave Origin`), Agent, Settings (`den`), and Activity Monitor (`btop`), the CLI and desktop AI launchers, system utilities (`Disks`, `Print Settings`, `CUPS`, `Fcitx`, `Neovim`, `LocalSend`, `Remote Viewer`, `Virtual Machine Manager`, `Waydroid`, `NVIDIA Settings`, `disktree`, `Voxtype`, `Fedora Media Writer`, and `Wine`, which Protontricks uses), the dock's trash (`reynard-trash` and, with something in it, `reynard-trash-full`), default web apps, and optional installs offered by `reynard software` (`Firefox`, `Brave`, `Edge`, `Zen`, `Ladybird`, `VS Code`, `Zed`, `Sublime Text`, `Helix`, `Emacs`, `Yazi`, `LM Studio`, `Signal`, `Slack`, `1Password`, `Dropbox`, `Bitwarden`, `Notion`, `Docker`, `Tailscale`, `Steam`, `RetroArch`, `Minecraft`, `Battle.net`, `Lutris`, `Heroic`, `Moonlight`, `Sunshine`, `GeForce NOW`, `Xbox Cloud Gaming`), and about 200 of the most popular apps on Flathub, each under its app ID (`org.gimp.GIMP`, `org.videolan.VLC`). A logo keeps its own shape and takes the theme's colors (`icon_main` and pale background highlights). |
| `original` | nowhere; it is the set with nothing in it | Nothing, so every app shows the icon its package installed. |
| the user's own | `~/.config/reynard/icons/<name>/` | Whatever it holds. Written by hand, or cloned by `reynard icons install <git url>`, which names the set after the repo without a leading `reynard-` and a trailing `-icons`. |

A set draws only what it holds; an app it has no file for shows its packaged icon. A user's set with the name of a built-in one is laid over it icon by icon, so `~/.config/reynard/icons/papercraft/plain.svg.tpl` redraws just Plain in the default set, and a finished `.svg` there replaces the built-in template of that name. `reynard icons list` lists the sets, `reynard icons current` names the one in use (`~/.local/state/reynard/current/icons.name`; the default until one is picked), and `reynard icons remove` deletes one of the user's, falling back to the default when it was in use. Custom sets are handled the way custom themes are: `reynard icons install` clones a git repo into `~/.config/reynard/icons/` (through a staging dir, so a clone that fails leaves the set that was there; it replaces only a set it cloned before that holds no work of the user's own (uncommitted or stashed changes, or commits no remote has, on a branch or a detached `HEAD`), and refuses one the user wrote or linked in), `reynard icons extras` lists the cloned ones, and `reynard icons update` (or Settings' Icon Sets page) pulls them and draws the set in use again. The default set is not a package of its own; it ships in `icons/` with the rest of Reynard.

A set shows in the picker by its `preview.png` (or `.jpg`, `.jpeg`, `.webp`), 2560 by 1440 in full color for the built-in ones, as a theme's preview is, with the icons kept to the middle since the picker fills its frame and crops the sides; the user's goes ahead of the built-in set of its name. A set that came without one gets a sheet of its icons (at most 99: those its `preview-icons` file names, one a line, or an even pick across the set) drawn in the current theme by `reynard-icons-preview`, cached under `~/.cache/reynard/icons-selector/` until an icon of the set or a color of the theme changes. The built-in previews are drawn the same way, in Tokyo Night: `reynard-icons-preview icons/<set> icons/<set>/preview.png themes/tokyo-night`. Original's shows the apps' own icons.

Nothing in a set is run: only its `*.svg` and `*.svg.tpl` files are read, and templates only have their color tokens filled in. A set cloned from a git repo (one with a `.git` directory, as with themes) has its symlinks left out, since they point wherever its author chose.

`reynard-theme-set-icons` draws the set in use. Drawing never holds up a theme switch: it runs alongside the terminal restarts once the shell has the new palette (and directly when a theme is set headless), so the dock's icons change with it, and `reynard icons set` runs it straight away. Draws run one at a time under `current/.icons.lock`, and each reads the set and theme once it holds the lock, so the last to run draws what is current; `reynard icons set` writes `icons.name` under the same lock, and `reynard icons remove` removes a set and clears a selection of it under that lock too. It renders the templates with `reynard-theme-set-templates --icons` into a scratch dir and renames each icon over its predecessor in `~/.local/state/reynard/current/icons/`, so anything reading an icon mid-switch gets the old one or the new one. Each is linked once by name into `$XDG_DATA_HOME/icons/hicolor/scalable/apps/` (`~/.local/share` by default), ahead of the icon the package installs in `/usr/share`; the links never change, so no icon cache needs rebuilding. An icon the user put there themselves is never replaced. An icon the set in use no longer draws is removed with its link, which brings the packaged icon back: after a switch to a set without it, or under a theme whose colors can't be read. Last it writes `current/icons.revision`, which the shell's app library watches: it rescans its icons and adds the revision to those icons' URLs, so the menu and dock redraw them. The dock keeps each icon until its successor has loaded and fades the new one in over the same 250ms as the bar's palette.

### Drawing a Papercraft icon

Papercraft should read as one set, cut from the same few sheets of paper. A new or changed icon keeps to these:

- **The app's own shape comes first.** Simplify its logo until it reads at 48 pixels; don't invent another one.
- **Three bases.** A logo that is a bold shape by itself stands free. A thin or small mark of one color is cut into a tile or disc of `icon_main`, in `icon_on_main`. A mark of two or more colors lies on a tile or disc of `icon_body`.
- **One corner.** On the 512 unit canvas a tile is 388 square with a corner of 29, 7.5% of its side, and a window or sheet of paper has a corner of about 28. That is for the tiles Papercraft adds: a logo that has a frame of its own, such as Vivaldi or LM Studio, keeps the corners it was given.
- **One size.** The longest side of the drawing is 76 to 84% of the canvas.
- **Two or three colors,** plus `icon_orange` or `icon_red` for a small accent when the real icon needs it.
- **Flat, layered paper.** Each piece has one hard shadow straight below it, 10 units for the base and 6 to 9 for what lies on it. Shapes cut into the main color have none. No gradients but `icon_main` to `icon_main_end`, no blur, and at most two tones on a solid such as a cube.
- **No fixed black or white.** Dark parts use `icon_ink`, `icon_body` or `icon_on_main`, so they follow the theme; `icon_contrast` is for pupils and other specks.
- **Neighbors must part.** Use `icon_on_paper` for main-colored shapes on paper, and `icon_mark_on_main` for the highlight where it touches the main color without a shadow between them.
- **No `clipPath`, masks or filters.** The dock and launcher draw with Qt, which ignores them; cut the path itself.

Look at it in a dark, a light and a monochrome theme (`tokyo-night`, `flexoki`, `vantablack`) on the theme's own background.

### Matching apps a set has no icon for

`reynard icons match on` recolors the packaged icon of every app the set in use doesn't draw. It is experimental and off by default. A set takes part by holding a file named `match-apps`; Papercraft does. The state is the toggle flag `match-icons`, and the apps left alone are listed one desktop ID a line in `~/.config/reynard/icons-match.skips`. The menu row, Settings, the dock's and launcher's right-click menus and the command all change those two through `reynard-icons-match`.

No icon files are written. `reynard-theme-set-icons` writes `current/icons.roles` (the theme's icon colors and the names the set draws), and `reynard-icons-match` publishes it with the skips as `current/icons.match`, or an empty file while matching is off or the set doesn't take part. Two readers follow that file:

- **The shell** watches it (`services/IconMatch.qml`). `services/IconMatch.js` studies an icon once at 64 pixels: its main hues, how light it is, whether it has a plate or frame. From that and the theme it works out a set of tones, and `Ui/shaders/match-icon.frag` draws the icon in them. `Ui/MatchedIcon.qml` is the image the dock and launcher use for it. A theme change needs only new tones, which it fades to over the bar's 250ms. The launcher's icons are studied one at a time after login, so its first opening doesn't have to.
- **Collar** does the same in C++ (`collar/iconMatch.cpp`), and reads the file again when `hl.plugin.hyprbars.refresh_icons()` is called.

A drawing of the set always wins, a user's own icon in `~/.local/share/icons` counts as a packaged one, and an icon that can't be read or a shader that can't run leaves the original on screen. Tray and notification icons are never matched. The two copies of the algorithm must change together; `test/shell.d/icon-match-test.sh` compares their output pixel by pixel.

The shader is compiled with Qt's `qsb`: by `images/build_files/install-desktop.sh` in the image, and by `reynard-launch-shell` in a writable checkout when the `.frag` is newer.

### Icon colors

The icons don't use palette keys directly, because a key means different things across themes: `magenta` is Tokyo Night's violet but Gruvbox's and Nord's pink, and `bright_foreground` is the lightest color of a dark theme but the darkest of a light one. `reynard-theme-icon-palette` derives roles from the palette instead, and templates may use them like any other key:

| Role | Drawn from |
|------|------------|
| `icon_main` | `accent`, or `blue` when the accent is grey or too close to the paper; lighter in a light theme, whose accent is dark enough to read as text |
| `icon_main_end` | `icon_main` mixed 30% toward the paper, for gradients |
| `icon_folder`, `icon_folder_end`, `icon_folder_back` | a folder's front, `icon_main` and its far end moved 18% toward the background, and its back, `icon_main` moved 42% toward `icon_shadow`; a file manager shows dozens at once, so they stay quieter than an app icon |
| `icon_mark` | handles, cursors and keys: the theme's violet, else its amber, else its most vivid other color, else a mid grey |
| `icon_mark_on_main` | the highlight flush against `icon_main`: `icon_mark`, made lighter or darker until the two part |
| `icon_paper` | sheets of paper: `bright_foreground`; in a light theme `background` tinted with a pastel of `icon_main` until it stands out from the background |
| `icon_body` | raised tiles, called cards: `background` moved toward `foreground`, or a pastel of `icon_main` in a light theme, until it stands out from the background |
| `icon_edge` | `muted` |
| `icon_ink` | `dark_foreground` |
| `icon_shadow` | `darker_background`; `dark_background` mixed toward `foreground` in a light theme |
| `icon_contrast` | what stands out most on the paper: `icon_shadow` in a dark theme, `foreground` with 30% `icon_main` in a light one |
| `icon_on_main` | shapes drawn on `icon_main`: the paper, untinted in a light theme, or `icon_contrast` in a dark theme whose accent is nearly as light as its paper |
| `icon_on_paper` | main-colored shapes drawn on the paper: `icon_main`, darkened toward `icon_contrast` until it shows there |
| `icon_red`, `icon_orange` | `red` and `orange`, whatever their hue; drawn from the accent's strength when the theme has none |

Icons sit on the theme's background in the dock and launcher, so `icon_paper` and `icon_body` are never that color; `test/shell.d/theme-templates-test.sh` holds every theme to it.

Every theme Reynard ships sets `icon_main` and `icon_mark`: its accent (a lighter shade of it in a light theme, 3.6:1 on the background at most), and the far end of its window border (`active_border_end`) or, where that is too close to the accent to tell apart, another color the theme is known for. The other roles follow from the two. A theme may set any other role the same way; that is all a theme says about icons. Any theme gets a best guess, a custom one that only sets its accent, background and foreground included: colors written as `rgb()`, `rgba()`, `0xAARRGGBB` or `#rrggbbaa` are read as `#rrggbb`; a neutral the palette leaves out, or sets to the same color as its neighbor, is mixed from the background and foreground; and a palette that names no hues of its own gets its accent turned 40 degrees for the highlight. Under a theme whose background, foreground or accent can't be read as a color, templates are not drawn and those apps show their packaged icons; a set's finished `.svg` icons still show.

## Adding or overriding theme files

- Add palette values to `themes/<name>/dark.toml` or `light.toml`.
- Hand-written overrides work everywhere except a `.lua` or a terminal config in a theme cloned from a git repo; see [What an installed theme may not ship](#what-an-installed-theme-may-not-ship).
- Prefer generated files when the theme can be expressed with templates.
- Add a hand-written file in `themes/<name>/` only when that theme needs to
  override the generated output entirely.
- Add a new built-in template under `default/themed/<file>.tpl` when every
  theme should generate that file.
- Add a user-wide template under `~/.config/reynard/themed/<file>.tpl` when a
  local customization should apply across themes.

When changing templates or theme helpers, run focused tests such as:

```bash
./test/cli
./test/shell
```
