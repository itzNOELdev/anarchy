# Settings

![Settings for Reynard: the Displays pane arranging two monitors, the theme gallery, and more panes, in the current theme](docs/screenshot.png)

One window for the things you would otherwise change by hand in config files
on [Reynard](https://github.com/reynard-linux/reynard), laid out like a desktop settings app and
drawn like the Reynard shell's own panels, in the current theme's colors and
monospace font.

- **26 panes**, from Wi-Fi, Ethernet, sound, and power to coding agents, the
  camera, keyboard, printers, and the firewall, with a search that lists the
  matching pages and apps in every pane and outlines the setting it found.
- **Multiple displays**: drag displays into place edge to edge, identify
  which is which, pick the main display, mirror one onto another, choose
  which workspaces open where, and set adaptive sync, 10-bit color, and HDR.
  Each monitor keeps its settings on whatever port it is plugged into.
- **Make it yours**: themes, icon sets, mouse cursors, screensavers, fonts, wallpaper, the bar's widgets, the dock,
  window rules, and the Reynard menu.
- **Every app Reynard offers**, installed and removed from one list, plus
  AppImages added to the launcher with their icons and kept up to date.
- **Sync**: keep your settings, apps (Reynard's, Flatpak, mise,
  web apps, AppImages), themes, plugins, and chosen dotfiles in a private
  GitHub repository. Changes upload on their own; another computer matches
  it with one click, after showing what will change. Hardware stays behind.
- **Always current**: change something with a keybinding, the Reynard menu,
  or a terminal, and every page shows it at once.
- **The files behind each page**: a page whose settings live in a config
  file lists it at the bottom with an Open button, and Ctrl+E opens it in
  your default editor, for anything the page can't change itself.
- **Safe changes**: a backup before every rewrite, Ctrl+Z for everything,
  Hyprland changes rolled back if Hyprland rejects them, and display changes
  undone unless you keep them.
- **Live**: theme, text size, and corner changes show up right away, and
  numbers and dates follow the region's formats.
- **Scriptable**: every setting can be read and changed with the
  `den` command, for scripts and AI agents.

| Pane | What's in it |
| --- | --- |
| Wi-Fi, Ethernet | Networks, hidden networks, DNS servers, Wi-Fi band; wired status, DHCP, a static IPv4 address, saved profiles |
| Bluetooth, VPN | Pairing; Tailscale, WireGuard and OpenVPN connections (import, sign in) |
| Power | Battery health, charge cycles, charge limit, and a usage test; power mode now, on the adapter, and on battery |
| General | About and software updates, number and date formats, edition, time zone and clock, default apps and file types, where screenshots and recordings go, web apps, hooks (your scripts that run after an update or a theme change), Sync, hardware check and troubleshooting, changes and backup |
| Startup | Whether your last session reopens when you log in, what always opens, apps with their own rule, and sessions saved under a name |
| Backstage | What happens to apps nobody can see, plugged in and on battery; what is never paused; which cores apps get and when memory is handed back; apps with their own rule |
| Apps | Everything Reynard's Install and Remove menus offer (browsers, AI apps, coding agents, CLI tools, services, editors, terminals, games, dev environments, package pickers), with what's installed, so those menus can stay hidden; AppImages, added to the app launcher with their own icons and updated from where their makers publish them |
| Agents | Claude, Codex, Grok, and Gemini accounts: switching, adding, and copying them to another computer, and when to warn that one is running out; the `AGENTS.md` instructions they share |
| Appearance | Theme gallery, icon sets, installing and removing themes and icon sets, corners or a radius of your own, how see-through windows are, blur, animations and their speed, shadows, which apps follow the theme, text size, spacing, font |
| Dock & Launcher, Bar, Reynard Menu, Windows, Plugins | Dock visibility, background, position, size, magnification, previews, badges, trash, and pinned apps, window layout and gaps, full screen desktop, window rules, focus and the pointer; which bar is used, the bar's widgets, their order, and each widget's own options (the clock, weather and its place, indicators, agents, and any plugin's), the bar's size and opacity; hiding parts of the Reynard menu, your own menu items, and every Settings page as a submenu under Settings in the menu (and in its search); shell plugins and updates |
| Displays, Wallpaper | Arranging displays by dragging them edge to edge, identifying which is which, the main display, mirroring, which workspaces open on which display; resolution, refresh, scale, rotation, brightness, adaptive sync, 10-bit color and HDR, remembered per monitor whichever port it is plugged into; Night Shift and its schedule; wallpapers and adding your own |
| Dictation | Turning it on and off, how accurate it is and which languages it understands, downloading and removing its models, running them on the processor or the graphics card, what music does while you talk, names and words to spell right, Voxtype's own settings |
| Notifications, Sound, Camera | Do Not Disturb, crash reports; output and input devices and volume, laptop speaker tuning, the Shure MV7+ microphone's own settings; the webcam's privacy switch, laptop camera tuning, and its picture |
| Lock Screen, Login & Security, Firewall | Idle times; password, fingerprint, Face Unlock and what a face may open, security keys, the SSH server and agent, SSH keys on GitHub; firewalld on/off and open ports |
| Keyboard, Mouse, Printers | Repeat, layouts and their variants, keyboard model, special keys, top row keys, backlight, a shortcut editor; pointer and trackpad gestures; printers |

## Getting to a page

- **From the Reynard menu.** Turn on *Find Settings' pages in the menu
  search* in Settings › Reynard Menu, then press Super + Space and type
  `vpn`, `monitor`, or `date`: every pane and page is there, and opens
  right where you asked. The entries are
  a hidden group in `reynard-menu.jsonc`, so they show only in search, never
  while browsing the menu.
- **From a terminal or a keybinding.** `den open vpn` opens a pane,
  and `den open general/datetime` a page inside one (the pages:
  `general/about`, `update`, `region`, `datetime`, `loginitems`,
  `webapps`, `apps`, `hooks`, `troubleshooting`, `sync`, `settingsapp`; `appearance/themes`,
  `appearance/icons`, `appearance/cursors`, `desktop/rules`, `desktop/workspaces`, `keyboard/shortcuts`).
- **One window.** If Settings is already open, any of these switches that
  window to the page and brings it forward instead of opening another.

## Install

Settings is part of Reynard: every image ships it as `/usr/bin/den`, built by
[reynard-linux/packages](https://github.com/reynard-linux/packages) from this
folder, and `reynard update` updates it with the image. It is in the app
launcher (Super + Space).

### Requirements

Reynard with its Quickshell desktop. Building needs `gcc`, `make`, and Qt 6
(`qt6-qtbase-devel`, `qt6-qtdeclarative-devel`); Reynard carries Settings as a
system package. Panes use the tools Reynard ships for them and say so when one
is missing:
NetworkManager for Wi-Fi, BlueZ for Bluetooth, `pactl` for sound,
`power-profiles-daemon` for power modes, `brightnessctl` for laptop
brightness, `firewalld` for the firewall, CUPS for printers, and `squashfs-tools`
for reading an AppImage's name and icon without running it.

Settings changes your own config files (under `~/.config`) only when you
change a setting, keeps a backup before rewriting one, and lists everything
it changed under General › Changes & Backup. On first start it adds a small
theme hook (`~/.config/reynard/hooks/theme-set.d/den-icon`) that
redraws its icon in the new theme's colors.

## How it changes things

Settings never rewrites a file you wrote.

- Where Reynard has a command for something (`reynard theme set`,
  `reynard hyprland corners`, `reynard bar position`, `reynard toggle ...`),
  Settings runs that command, so it behaves exactly as Reynard's menus do.
- Hyprland options (keyboard, mouse, trackpad, gaps, focus, displays) go into
  one generated file, `~/.config/hypr/den.lua`, loaded after your own
  config. After every change Settings reloads Hyprland and checks
  `hyprctl configerrors`; if Hyprland rejects the change, it is rolled back.
  Delete a line there (or run `den reset <id>`) to hand that option
  back to your own files. The choices behind the file are kept in
  `~/.config/reynard/den.json`.
- So are your own shortcuts, login items, window rules, and Night Shift's
  schedule (which also writes `~/.config/hypr/hyprsunset.conf`, after
  backing up yours). Every change Settings keeps is listed under General >
  Changes & Backup, with a reset for each.
- Idle and lock times are written into `~/.config/reynard/shell.json` in
  place, keeping its formatting. A file with a syntax error is left alone.
- Display changes undo themselves after 15 seconds unless you keep them, and
  the last display showing its own picture can't be turned off or mirrored
  away. Moving displays in the arrangement applies at once, with an Undo.
  Displays are saved by their make, model, and serial number
  (`desc:...`), so a monitor keeps its settings on any port or dock.
- Interactive setup (passwords, fingerprint, security keys, updates) opens in
  a terminal, the way Reynard's menus do it.

Everything is written atomically (beside the target, then renamed), and every
change can be undone with Ctrl+Z.

## Sync

General › Sync connects Settings to a private GitHub repository, through the
`gh` login (it creates one, `reynard-sync`, if you like). The repository
holds plain files, so its history on GitHub reads like a changelog:

| Path | What it is |
| --- | --- |
| `settings.json` | Everything Export writes: settings, shortcuts, login items, window rules |
| `desktop/` | The Reynard menu file, the dock and bar layout, apps for file types, branding |
| `hypr/` | `~/.config/hypr`: your keybindings, input, look and feel, autostart, `hyprland.lua`, and the rest, except `monitors.lua` (and backups) |
| `apps/` | Reynard's apps, Flatpak apps, mise tools, web apps, AppImages that publish updates |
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
  firewall on and off (`systemctl enable --now firewalld`,
  `systemctl disable --now firewalld`), opening or closing a port while it
  is off (`firewall-offline-cmd`) and removing a printer (`lpadmin -x`).
- **firewalld's own password prompt**: opening or closing a port while the
  firewall is on. It is remembered for a few minutes.
- **sudo in a terminal**: these run Reynard's own script in a floating
  terminal, and sudo asks for your password there: sudo without a
  password, Docker without sudo (the docker group; the change takes effect
  after a restart), switching editions, top row keys, and installing a font.
  The other setup that opens a terminal (the SSH server, fingerprint and
  security keys, updates, firmware, the drive password,
  and adding printing, firewall, or VPN tools) works the same way.
- **Sync's Apply**: after you review the list, missing apps install in one
  terminal through Reynard's installers (`flatpak`, `mise`, AppImages, and
  Reynard's menu install actions), asking once if elevated permissions are
  needed.
- **The plugin** builds and installs under `~/.local` without a password.
- **The local build** builds with `./bin/build`.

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
den import ~/Documents/reynard-settings-2026-11-06.json
den sync status                 # Sync: connected? newer settings waiting?
den sync upload                 # or: apply, check, connect <url>, create
den open displays               # open the window on a pane
den open general/datetime       # or on a page inside one
den skill install               # a short skill so agents know how
```

Commands exit 0 on success and 1 on failure, with the reason on stderr.

## Build

Building needs `make`, `gcc-c++`, `qt6-qtbase-devel` and `qt6-qtdeclarative-devel`, which the read-only image doesn't carry: build in an Otter container of the same Fedora release.

```sh
bin/build      # build/den
bin/test       # the Qt Test suite, offscreen
```

## Strings

Settings speaks English. `src/i18n/en.json` holds only the English plural forms of counted strings (`qsTr("%n apps", "", n)`), and the test suite fails when a counted string has none.

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE). The theme and translator code is adapted from Omarchy's apps (Omacut and
Monologue) by David Heinemeier Hansson.
