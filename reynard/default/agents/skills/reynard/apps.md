# Apps: Defaults, Launchers, and Installing

Read this before changing which app opens something, adding a web app or TUI launcher, or installing or removing software.

## Default Applications

| Role | Default | Change it with |
|------|---------|----------------|
| Terminal | Ghostty | `reynard default terminal <foot\|ghostty\|kitty>` |
| Browser | Helium | `reynard default browser <chromium\|chrome\|brave\|brave-origin\|edge\|firefox\|zen\|ladybird>` |
| Editor (GUI and `$EDITOR`) | None until one is installed (`vi` for `$EDITOR` until then) | `reynard default editor <nvim\|code\|cursor\|zed\|sublime\|helix\|vim\|emacs>` |
| Dictation | Voxtype | `reynard dictation model high` |
| Coding agent | chosen at first use | `reynard default agent <claude\|codex\|opencode\|pi\|...>` |
| Quake console | a terminal | `reynard default qconsole <terminal\|agent>` |
| Files | Stash | `reynard default file-manager <stash\|yazi>`; Super+Shift+F follows the choice, and removing Yazi falls back to Stash |
| Images | imv | `xdg-mime default <app>.desktop image/png` (and the other image types) |
| Video and audio | mpv | `xdg-mime default <app>.desktop video/mp4` (and the other media types) |
| PDF | Papers | `xdg-mime default <app>.desktop application/pdf` |
| Markdown | the editor | `xdg-mime default <app>.desktop text/markdown` |
| Email links | none until one is picked | `xdg-mime default <app>.desktop x-scheme-handler/mailto` |

Each `reynard default` command prints the current choice when run without an argument, and the same choices are in the menu under Setup > Defaults. The three terminals are in the image. `reynard software install <name>` only installs a browser, so change the browser with `reynard default browser <name>`, which installs a missing one first. The terminal is reached through `xdg-terminal-exec` (`$TERMINAL`), and every editor through `reynard-launch-editor` (`$EDITOR`), so bindings and scripts that use those follow the choice.

`xdg-mime default` writes `~/.config/mimeapps.list`, which overrides Reynard's defaults in `/usr/share/applications/mimeapps.list`. Leave `~/.config/hyprland-mimeapps.list` alone: it routes web links through `reynard-browser.desktop`, which opens them in whichever browser is the default.

Reynard also ships Stash, Den, Snare, Albino, imv, mpv, Papers and btop (Activity); other apps come from `reynard software`. `reynard menu keybindings --print` shows which of them have hotkeys.

## Web Apps and TUIs

A web app opens a site in its own browser window with its own launcher entry; a TUI launcher opens a terminal program in its own window. Both write a `.desktop` file to `~/.local/share/applications/`, so they show in the app launcher:

```bash
reynard webapp install "YouTube" https://youtube.com https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/youtube.png
reynard webapp remove YouTube
reynard tui install "Disk Usage" "dust" float <icon-url-or-name>   # window style: float or tile
reynard tui remove "Disk Usage"
```

Run either without arguments for an interactive prompt. To put one on a key, use the `{ webapp = ... }` or `{ tui = ... }` binding forms in [`hyprland.md`](hyprland.md).

## Installing and Removing Software

The system image is read-only and updated as a whole by `reynard update`, so software outside it goes where the user owns it. `reynard software` installs and removes the curated catalog through each entry's supported route, setting the app up the Reynard way (theme, defaults, launcher):

```bash
reynard software list                  # Every entry and whether it is installed
reynard software install firefox       # Flatpak from Flathub, in user scope
reynard software install ruby          # Runtimes through mise; also node, python, go, rust, ...
reynard software install gh            # Tools that aren't runtimes, through mise
reynard software install tailscale     # Upstream installers; also 1password, steam, sunshine, ...
reynard software remove firefox        # Removes the app and keeps its data
reynard software install node go zed   # Several at once
```

The menu's Install and Remove sections hold the same entries. Software the catalog lacks comes from the same places directly, in preference order mise first, then brew, then the vendor's installer: `mise use -g <tool>` for runtimes and most tools, `brew install <formula>` for the few mise doesn't carry well (vim), `flatpak install --user flathub <app-id>` for desktop apps. Never `dnf install`: it cannot change the image, and `rpm-ostree install` layering is not how Reynard adds software.
