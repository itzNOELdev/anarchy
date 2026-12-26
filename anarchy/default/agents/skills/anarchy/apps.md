# Apps: Defaults, Launchers, and Installing

Read this before changing which app opens something, adding a web app or TUI launcher, or installing or removing software.

## Default Applications

| Role | Default | Change it with |
|------|---------|----------------|
| Terminal | foot | `anarchy default terminal <foot\|ghostty\|kitty>` |
| Browser | Helium | `anarchy default browser <chromium\|chrome\|brave\|brave-origin\|edge\|firefox\|zen\|ladybird>` |
| Editor (GUI and `$EDITOR`) | Neovim | `anarchy default editor <nvim\|code\|cursor\|zed\|sublime\|helix\|vim\|emacs>` |
| Dictation | none (configured on setup) | `anarchy default dictation voxtype` |
| Coding agent | chosen at first use | `anarchy default agent <claude\|codex\|opencode\|pi\|...>` |
| Files | Stash | `anarchy default file-manager <stash\|yazi>`; Super+Shift+F follows the choice, and removing Yazi falls back to Stash |
| Images | imv | `xdg-mime default <app>.desktop image/png` (and the other image types) |
| Video and audio | mpv | `xdg-mime default <app>.desktop video/mp4` (and the other media types) |
| PDF | Papers | `xdg-mime default <app>.desktop application/pdf` |
| Markdown | the editor | `xdg-mime default <app>.desktop text/markdown` |
| Email links | none until one is picked | `xdg-mime default <app>.desktop x-scheme-handler/mailto` |

Each `anarchy default` command prints the current choice when run without an argument, and the same choices are in the menu under Setup > Defaults. `anarchy install terminal <name>` installs a terminal and switches to it; `anarchy install browser <name>` only installs, so change the browser with `anarchy default browser <name>`, which installs a missing one first. The terminal is reached through `xdg-terminal-exec` (`$TERMINAL`), and every editor through `anarchy-launch-editor` (`$EDITOR`), so bindings and scripts that use those follow the choice.

`xdg-mime default` writes `~/.config/mimeapps.list`, which overrides Anarchy's defaults in `/usr/share/applications/mimeapps.list`. Leave `~/.config/hyprland-mimeapps.list` alone: it routes web links through `anarchy-browser.desktop`, which opens them in whichever browser is the default.

Anarchy also ships Stash, Den, Snare, Albino, imv, mpv, Papers and btop (Activity); other apps come from `anarchy software`. `anarchy menu keybindings --print` shows which of them have hotkeys.

## Web Apps and TUIs

A web app opens a site in its own browser window with its own launcher entry; a TUI launcher opens a terminal program in its own window. Both write a `.desktop` file to `~/.local/share/applications/`, so they show in the app launcher:

```bash
anarchy webapp install "YouTube" https://youtube.com https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/youtube.png
anarchy webapp remove YouTube
anarchy tui install "Disk Usage" "dust" float <icon-url-or-name>   # window style: float or tile
anarchy tui remove "Disk Usage"
```

Run either without arguments for an interactive prompt. To put one on a key, use the `{ webapp = ... }` or `{ tui = ... }` binding forms in [`hyprland.md`](hyprland.md).

## Installing and Removing Software

The system image is read-only and updated as a whole by `anarchy update`, so software outside it goes where the user owns it. `anarchy software` installs and removes the curated catalog through each entry's supported route, setting the app up the Anarchy way (theme, defaults, launcher):

```bash
anarchy software list                  # Every entry and whether it is installed
anarchy software install firefox       # Flatpak from Flathub, in user scope
anarchy software install ruby          # Runtimes through mise; also node, python, go, rust, ...
anarchy software install gh            # Tools that aren't runtimes, through mise
anarchy software install tailscale     # Upstream installers; also 1password, steam, sunshine, ...
anarchy software remove firefox        # Removes the app and keeps its data
anarchy software install node go zed   # Several at once
```

The menu's Install and Remove sections hold the same entries. Software the catalog lacks comes from the same places directly, in preference order mise first, then brew, then the vendor's installer: `mise use -g <tool>` for runtimes and most tools, `brew install <formula>` for the few mise doesn't carry well (vim), `flatpak install --user flathub <app-id>` for desktop apps. Never `dnf install`: it cannot change the image, and `rpm-ostree install` layering is not how Anarchy adds software.
