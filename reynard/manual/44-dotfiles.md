# Configuration Files (Dotfiles)

Nearly everything about Reynard is set in plain text files, and changing your setup means editing one of them. On Linux these are called dotfiles, because they live in hidden folders whose names start with a dot. There are two places to know:

- `/usr/share/reynard` holds the read-only image defaults shipped with Reynard. You never edit these directly — updates replace the OS tree atomically.
- `~/.config` holds your personal overrides. Hyprland and Reynard load image defaults first, then apply your override files on top, and upgrades never clobber `~/.config`.

The easiest way in is the Reynard menu (`Super + Space`): _Setup > Config > Keybindings_, _Setup > Config > Input_, and _Setup > Config > [file]_ (`reynard config edit <surface>`) seed `~/.config/` from the image example if absent and open it in your editor (Neovim by default; change it under _Setup > Default Apps_). When you finish editing, components that need a reload restart automatically.

### The key files

| File | Purpose |
| --- | --- |
| `~/.config/hypr/hyprland.lua` | Optional full override entry point; normally Hyprland starts directly from `/usr/share/reynard/default/hypr/reynard.lua`. [Learn more about Hyprland configs](https://wiki.hypr.land/Configuring/). |
| `~/.config/hypr/bindings.lua` | Your own hotkeys and overrides of the defaults. |
| `~/.config/hypr/monitors.lua` | Monitor settings the monitor panel and Settings don't cover, like extra modes. What it sets for a monitor by name wins over them. |
| `~/.config/hypr/input.lua` | Controls your keyboard layout, mouse, and trackpad settings. |
| `~/.config/hypr/looknfeel.lua` | Controls gaps, borders, animations, and the rest of the look. |
| `~/.config/hypr/autostart.lua` | Controls extra processes started with the session. |
| `~/.config/reynard/hyprland.json` | What you chose in Settings for windows, keyboard and mouse, with your shortcuts, login items and window rules. The Hyprland files above win over it. |
| `~/.config/reynard/shell.json` | Controls the Reynard shell: bar position, layout, and widgets, plus screensaver, lock, and idle timings. |
| `~/.config/ghostty/config` | Controls your terminal (Ghostty is the default; Foot and Kitty configs live under `foot/foot.ini` and `kitty/kitty.conf`). |
| `~/.config/XCompose` | Defines your quick-access emoji and name/email autocomplete. Make sure to run `reynard restart xcompose` after making changes. |

If you end up making a lot of tweaks, backing up `~/.config` with [GNU Stow](https://www.gnu.org/software/stow/) or Reynard Settings (`den`) Sync makes moving machines easy.

### Resetting to the defaults

If you make a mess of a configuration override, back it up and return cleanly to the image default:

| What | How | What it does |
| --- | --- | --- |
| One config surface | _Update > Troubleshooting_ in the Reynard menu or `reynard config reset <surface>` | Moves `~/.config/...` aside as `.bak.<timestamp>` so the image default applies again. Only the newest backup is kept |
| All Hyprland modules | `reynard config reset hyprland` | Backs up your `~/.config/hypr/*.lua` overrides cleanly |
| Whole OS tree | `sudo bootc rollback` + reboot | Returns `/usr` to the previous image deployment without altering `~/.config` |

### Settings or your own files

Settings never changes the Hyprland files above. What you choose there is kept apart and loads first, so a line in your own file wins, and Settings tells you when one does. The same choices can be made in a terminal:

| Command | What it does |
| --- | --- |
| `reynard option set general:gaps_in 4` | Sets any [Hyprland option](https://wiki.hypr.land/Configuring/Basics/Variables/) and keeps it. `default` instead of a value hands it back. |
| `reynard shortcut add "SUPER + E" launch foot.desktop Terminal` | Adds a hotkey of your own. `reynard shortcut off "SUPER + K"` turns off one of the defaults. |
| `reynard login-item add signal-desktop Signal` | Starts something when you log in. |
| `reynard window-rule add class="^(mpv)$" float workspace=3` | Chooses how an app's windows open. The workspace is the number you see, on the monitor in use or the one you name with `display=DP-1`. |

Each of them without anything after it lists what you have chosen.

### Changing a hotkey

Turn hotkeys off and add your own in Settings (_Keyboard > Keyboard Shortcuts_), or in a file, which can do more.

You can override any default binding from `~/.config/hypr/bindings.lua`. For example, to install and bind Joplin (`reynard software install` or Flatpak):

```lua
o.rebind("SUPER + SHIFT + O", "Joplin", "flatpak run net.cozic.joplin_desktop")
```

`o.rebind` removes the existing binding before adding its replacement. It takes the same arguments as `o.bind`, including launch helpers and binding options. Use `o.bind` to add a binding, or `hl.unbind` to remove one without replacing it.

### Starting your own apps with the session

If you want something to run every time you log in, add it in Settings (_Startup_), or put it in `~/.config/hypr/autostart.lua`:

```lua
o.launch_on_start("my-service")
```

That starts the command inside the UWSM session, so it is cleaned up when you log out.

### Adding your own shell exports, functions, and aliases

Reynard sets up zsh, Bash, Fish and Nushell with the same aliases, functions and tools. Add your own in the file of the shell you use; none of them is overwritten by OS updates:

| Shell | Your file |
| --- | --- |
| zsh | `~/.zshrc` |
| Bash | `~/.bashrc` |
| Fish | `~/.config/fish/config.fish` |
| Nushell | a `.nu` file in `~/.local/share/nushell/vendor/autoload/` |

To change which shell your terminals open, see [Shell Tools](27-shell-tools.md#choosing-your-shell).

### Setting environment variables for the desktop

Variables that the whole desktop session should see belong under `~/.config/uwsm/env.d/`. These files are sourced before Hyprland starts, so keep a working terminal handy when editing them. To disable a variable, remove or rename its file out of `env.d`.

### Adding your own menu entries

The Reynard menu (`Super + Space`) can be extended with your own rows in `~/.config/reynard/extensions/reynard-menu.jsonc`:

```jsonc
"personal": {"icon":"","label":"Personal"},
"personal.notes": {"icon":"󰎞","label":"Notes","action":"reynard-launch-editor ~/notes"},
```

Reuse an existing dotted id to override a built-in row.

### Running scripts on system events

Reynard fires hooks at system events. Scripts live in `~/.config/reynard/hooks/<event>.d/`, one directory per event, and any executable file without `.sample` runs as your user when that event occurs:

| Event | When it runs |
| --- | --- |
| `post-boot` | Right after the desktop has started |
| `post-update` | Near the end of `reynard update`, after user software updates finish |
| `theme-set` | After a theme change (theme name in `$1`) |
| `font-set` | After a font change (font name in `$1`) |
| `battery-low` | When the battery gets low (percentage in `$1`) |

Drop `.sample` from an example file to enable it, or install a script with `reynard hook install post-boot ~/my-hook`.

### Hacking on Reynard itself

Don't modify files under `/usr/share/reynard` (they belong to the read-only image). Switch to the `dev` channel via _Update > Channel > Dev_ (`reynard channel set dev`) instead to overlay your session onto the desktop source tree at `~/reynard/reynard` inside the monorepo checkout. Switch back with `reynard channel set stable`.
