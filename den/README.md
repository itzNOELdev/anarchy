# Settings

![Settings for Anarchy: the Displays pane arranging two monitors, the theme gallery, and more panes, in the current theme](docs/screenshot.png)

One window for the things you would otherwise change by hand in config files
on [Anarchy](https://anarchy.org), laid out like a desktop settings app and
drawn like the Anarchy shell's own panels, in the current theme's colors and
monospace font.

- **23 panes**, from Wi-Fi, sound, and power to the keyboard, printers, and
  the firewall, with a search that lists the matching pages and apps in every
  pane and outlines the setting it found.
- **Multiple displays**: drag displays into place edge to edge, identify
  which is which, pick the main display, mirror one onto another, choose
  which workspaces open where, and set adaptive sync, 10-bit color, and HDR.
  Each monitor keeps its settings on whatever port it is plugged into.
- **Make it yours**: themes, icon sets, fonts, wallpaper, the bar's widgets, the dock,
  window rules, and the Anarchy menu.
- **Every app Anarchy offers**, installed and removed from one list, plus
  AppImages added to the launcher with their icons and kept up to date.
- **Sync**: keep your settings, apps (Anarchy's, pacman, AUR, Flatpak, mise,
  web apps, AppImages), themes, plugins, and chosen dotfiles in a private
  GitHub repository. Changes upload on their own; another computer matches
  it with one click, after showing what will change. Hardware stays behind.
- **Always current**: change something with a keybinding, the Anarchy menu,
  or a terminal, and every page shows it at once.
- **The files behind each page**: a page whose settings live in a config
  file lists it at the bottom with an Open button, and Ctrl+E opens it in
  your default editor, for anything the page can't change itself.
- **Safe changes**: a backup before every rewrite, Ctrl+Z for everything,
  Hyprland changes rolled back if Hyprland rejects them, and display changes
  undone unless you keep them.
- **14 languages**: Arabic, Chinese (Simplified and Traditional), English,
  French, German, Italian, Japanese, Korean, Polish, Portuguese (Brazil),
  Russian, Spanish (Mexico), and Turkish, right to left included. Anarchy's
  other languages get their number and date formats and English text.
  Theme, text size, corner, and language changes show up live.
- **Scriptable**: every setting can be read and changed with the
  `den` command, for scripts and AI agents.

| Pane | What's in it |
| --- | --- |
| Wi-Fi | Networks, hidden networks, DNS servers, Wi-Fi band |
| Bluetooth, VPN | Pairing; WireGuard and OpenVPN connections (import, sign in, install support) |
| Power | Battery health, charge cycles, and charge limit; power mode now, on the adapter, and on battery; hibernation |
| General | About, updates and update channel, language, number and date formats, edition, time zone and clock, default apps and file types, where screenshots and recordings go, login items, web apps, hooks (your scripts that run after an update or a theme change), Sync, hardware check and troubleshooting, changes and backup |
| Apps | Everything Anarchy's Install and Remove menus offer (browsers, AI apps, coding agents, CLI tools, services, editors, terminals, games, dev environments, dictation, package pickers), with what's installed, so those menus can stay hidden; AppImages, added to the app launcher with their own icons and updated from where their makers publish them |
| Appearance | Theme gallery, icon sets, installing and removing themes and icon sets, corners or a radius of your own, transparency, animations, shadows, which apps follow the theme, text size, spacing, font |
| Desktop & Dock, Bar, Anarchy Menu, Plugins | Dock visibility, background, position, and pinned apps, window layout and gaps, full screen desktop, window rules, focus and the pointer; the bar's widgets, their order, and each widget's own options (the clock, weather and its place, indicators, agents, and any plugin's), the bar's size and opacity; hiding parts of the Anarchy menu, your own menu items, and every Settings page as a submenu under Settings in the menu (and in its search); shell plugins and updates |
| Displays, Wallpaper | Arranging displays by dragging them edge to edge, identifying which is which, the main display, mirroring, which workspaces open on which display; resolution, refresh, scale, rotation, adaptive sync, 10-bit color and HDR, remembered per monitor whichever port it is plugged into; Night Shift and its schedule; wallpapers and adding your own |
| Notifications, Sound | Do Not Disturb, crash reports; output and input devices and volume |
| Lock Screen, Login & Security, Firewall | Idle times; password, fingerprint, security keys, passwordless login, Secure Boot; ufw on/off and open ports |
| Keyboard, Mouse, Printers | Repeat, layouts and their variants, keyboard model, special keys, top row keys, backlight, a shortcut editor; pointer and trackpad gestures; printers |

## Getting to a page

- **From the Anarchy menu.** Turn on *Find Settings' pages in the menu
  search* in Settings › Anarchy Menu, then press Super + Space and type
  `vpn`, `monitor`, or `date`: every pane and page is there, in your
  language and in English, and opens right where you asked. The entries are
  a hidden group in `anarchy-menu.jsonc`, so they show only in search, never
  while browsing the menu.
- **From a terminal or a keybinding.** `den open vpn` opens a pane,
  and `den open general/datetime` a page inside one (the pages:
  `general/about`, `update`, `language`, `datetime`, `loginitems`,
  `webapps`, `apps`, `hooks`, `troubleshooting`, `sync`, `settingsapp`; `appearance/themes`,
  `appearance/icons`, `desktop/rules`, `keyboard/shortcuts`).
- **One window.** If Settings is already open, any of these switches that
  window to the page and brings it forward instead of opening another.

## Install

Settings ships as an Anarchy plugin. Add it and enable it:

```sh
anarchy plugin add https://github.com/ipkalid/omarchy-settings.git --enable
```

Enabling it builds the app (a minute or so) and installs it for you alone,
under `~/.local`, so no password is needed. A notification says when it's
ready, and Settings is then in the app launcher (Super + Space). After
`anarchy plugin update ipkalid.settings`, it is rebuilt the same way. If a
build tool is missing, a notification offers to add it in a terminal.

### Requirements

Anarchy with shell plugins (Quattro). Building needs `gcc`, `make`, and Qt 6
(`qt6-base`, `qt6-declarative`, `qt6-wayland`, `qt6-imageformats`); Anarchy
has them already, and the plugin offers to add any that are missing. Panes
use the tools Anarchy ships for them and say so when one is missing:
NetworkManager for Wi-Fi, `bluez-utils` for Bluetooth, `pactl` for sound,
`power-profiles-daemon` for power modes, `brightnessctl` for laptop
brightness, `ufw` for the firewall, CUPS for printers, and `squashfs-tools`
for reading an AppImage's name and icon without running it.

Settings changes your own config files (under `~/.config`) only when you
change a setting, keeps a backup before rewriting one, and lists everything
it changed under General › Changes & Backup. On first start it adds a small
theme hook (`~/.config/anarchy/hooks/theme-set.d/den-icon`) that
redraws its icon in the new theme's colors.

The plugin does nothing else in the shell. If the Arch package from
`bin/install` is installed, the plugin leaves it be.

To remove the app as well as the plugin:

```sh
~/.local/share/den/uninstall
anarchy plugin remove ipkalid.settings
```

## How it changes things

Settings never rewrites a file you wrote.

- Where Anarchy has a command for something (`anarchy theme set`,
  `anarchy hyprland corners`, `anarchy bar position`, `anarchy toggle ...`),
  Settings runs that command, so it behaves exactly as Anarchy's menus do.
- Hyprland options (keyboard, mouse, trackpad, gaps, focus, displays) go into
  one generated file, `~/.config/hypr/den.lua`, loaded after your own
  config. After every change Settings reloads Hyprland and checks
  `hyprctl configerrors`; if Hyprland rejects the change, it is rolled back.
  Delete a line there (or run `den reset <id>`) to hand that option
  back to your own files. The choices behind the file are kept in
  `~/.config/anarchy/den.json`.
- So are your own shortcuts, login items, window rules, and Night Shift's
  schedule (which also writes `~/.config/hypr/hyprsunset.conf`, after
  backing up yours). Every change Settings keeps is listed under General >
  Changes & Backup, with a reset for each.
- Idle and lock times are written into `~/.config/anarchy/shell.json` in
  place, keeping its formatting. A file with a syntax error is left alone.
- Display changes undo themselves after 15 seconds unless you keep them, and
  the last display showing its own picture can't be turned off or mirrored
  away. Moving displays in the arrangement applies at once, with an Undo.
  Displays are saved by their make, model, and serial number
  (`desc:...`), so a monitor keeps its settings on any port or dock.
- Interactive setup (passwords, fingerprint, security keys, updates) opens in
  a terminal, the way Anarchy's menus do it.

Everything is written atomically (beside the target, then renamed), and every
change can be undone with Ctrl+Z.

## Sync

General › Sync connects Settings to a private GitHub repository, through the
`gh` login (it creates one, `anarchy-sync`, if you like). The repository
holds plain files, so its history on GitHub reads like a changelog:

| Path | What it is |
| --- | --- |
| `settings.json` | Everything Export writes: settings, shortcuts, login items, window rules |
| `desktop/` | The Anarchy menu file, the dock and bar layout, apps for file types, branding |
| `hypr/` | `~/.config/hypr`: your keybindings, input, look and feel, autostart, `hyprland.lua`, and the rest, except `monitors.lua` (and backups) |
| `apps/` | Anarchy's apps, the pacman and AUR packages you added, Flatpak apps, mise tools, web apps, AppImages that publish updates |
| `themes.json`, `icons.json`, `wallpapers/` | Themes and icon sets added by git URL, wallpapers you added |
| `plugins.json` | Shell plugins by git URL, and which are on |
| `git.json` | The name and email on your commits |
| `dotfiles/` | Files and folders from your home you chose to sync |

- **Uploading** happens half a minute after a change and every 15 minutes
  while Settings is open; a change still waiting goes when it closes. It never overwrites something newer: if another
  computer uploaded since this one last synced, it waits until that's applied
  (or you choose Upload Anyway, which keeps theirs in the history).
- **Applying** lists every change first. Plugins, themes, wallpapers, web
  apps, the menu, the dock and bar, file types, and dotfiles are put in
  place (a file it replaces is kept beside it), then settings. Missing apps
  install in one terminal, which asks for your password once. Nothing is
  ever removed.
- **What stays behind**: displays, sound devices, Wi-Fi and Bluetooth,
  power profiles, the keyboard backlight, touchpad on/off, printers, the
  firewall, the computer's name and time zone, and packages that belong to
  the hardware (kernels, firmware, microcode, graphics drivers).
- Each part can be turned off for one computer; the repository keeps it for
  the others. Folders that hold keys (`~/.ssh`, `~/.gnupg`,
  `~/.password-store`, `~/.local/share/keyrings`, `~/.pki`, `~/.aws`,
  `~/.kube`, `~/.docker`) can't be added as dotfiles, and they never travel
  either way: not on upload, not on apply.
- **Public repositories**: for a GitHub repository, when `gh` is installed,
  Sync asks GitHub whether it is public and refuses it if so. A repository
  on any other host, or on GitHub without `gh`, is used as given, so make
  sure it's private yourself.
- The local copy (`~/.local/share/den/sync`) can only be opened by
  your account.

## Privileges

Settings runs as you. It never runs as root, and `plugin/install` and
`plugin/uninstall` refuse to. These are the only places it asks for more:

- **pkexec**, which shows the system's password prompt: turning the
  firewall on and off and opening or closing a port (`ufw enable`,
  `ufw disable`, `ufw allow`, `ufw delete`), removing a printer
  (`lpadmin -x`), and listing and taking snapshots (`snapper list`,
  `snapper create`).
- **sudo in a terminal**: these run Anarchy's own script in a floating
  terminal, and sudo asks for your password there: sudo without a
  password, Docker without sudo (the docker group; the change takes effect
  after a restart), switching the kernel, factory reset,
  Secure Boot, passwordless login, switching editions, top row keys, booting or restoring snapshots,
  setting up and removing hibernation, and installing a font.
  The other setup that opens a terminal (the SSH server, fingerprint and
  security keys, updates, firmware, the drive password, hybrid graphics,
  and adding printing, firewall, or VPN tools) works the same way.
- **Sync's Apply**: after you review the list, missing apps install in one
  terminal through Anarchy's scripts, which ask for sudo once: pacman
  packages with `anarchy-pkg-add` (`sudo pacman -S`), AUR packages with
  `anarchy-pkg-aur-add` (`yay -S --noconfirm`), and Anarchy's apps with the
  install action from Anarchy's menu.
- **The plugin** builds and installs under `~/.local` without a password.
  Only when a build tool is missing does it add it with `anarchy-pkg-add`,
  in a terminal.
- **`bin/install`** is for working on Settings, not used by the plugin: it
  builds the working tree with `makepkg` and installs the package with
  `sudo pacman -U` (makepkg's `-si`, which also installs missing build
  tools with sudo).

## Keyboard

| Key | Does |
| --- | --- |
| `?` | Show every shortcut |
| `Ctrl+F` or `/` | Search settings |
| `↑` `↓` | Move between panes in the sidebar |
| `Ctrl+↑` `Ctrl+↓` | Previous or next pane from anywhere |
| `Tab`, `Space` | Move between controls, toggle or press the focused one |
| `Alt+←` `Alt+→`, mouse side buttons | Back and forward |
| `Esc` | Clear the search, or go back |
| `Ctrl+Z`, `Ctrl+Shift+Z` | Undo and redo |
| `Ctrl+R` | Reload what the pane shows |
| `Ctrl+E` | Open the page's config file in your editor |
| `Q` | Quit |

## For scripts and agents

Every setting in the window can be read and changed without a display:

```sh
den list --json                 # every setting: type, range, choices, value
den get keyboard.repeatRate
den set keyboard.repeatRate 45 --json
den reset keyboard.repeatRate   # back to your own config
den data monitors --json        # wifi, bluetooth, sinks, monitors, themes, ...
den act shortcut.add "SUPER + E" Files launch org.gnome.Nautilus.desktop
den export ~/Documents           # settings, shortcuts, login items, rules
den import ~/Documents/anarchy-settings-2026-11-06.json
den sync status                 # Sync: connected? newer settings waiting?
den sync upload                 # or: apply, check, connect <url>, create
den open displays               # open the window on a pane
den open general/datetime       # or on a page inside one
den skill install               # a short skill so agents know how
```

Commands exit 0 on success and 1 on failure, with the reason on stderr.

## Build

Everything it needs is part of Anarchy.

```sh
bin/build      # build/den
bin/test       # the Qt Test suite, offscreen
bin/install    # makepkg -fsi, so it shows up in the app launcher (Super + Space)
```

## Translations

Catalogs are `src/i18n/<code>.json`, one per Anarchy language code, mapping
English text to its translation; counted strings map to their plural forms.
`ar.json` holds every string Settings shows, and the test suite fails if any
other catalog misses one, changes a placeholder, or lacks a plural form its
language uses.

```sh
tools/i18n.py extract        # strings in the source that ar.json lacks
tools/i18n.py check          # every catalog complete and well formed
tools/i18n.py todo de        # what de.json still needs, as JSON
DEN_LANGUAGE_FILE=/tmp/lang build/den   # /tmp/lang holds a code, e.g. de
```

A new catalog also needs a line in `src/resources.qrc`. Use Anarchy's own
terms for the language, from `$ANARCHY_PATH/default/i18n/<code>/`.

## License

MIT. The theme and translator code follows Omacut and Monologue by David
Heinemeier Hansson.
