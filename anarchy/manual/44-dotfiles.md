# Configuration Files (Dotfiles)

Nearly everything about Anarchy is set in plain text files, and changing your setup means editing one of them. On Linux these are called dotfiles, because they live in hidden folders whose names start with a dot. There are two places to know:

- `/usr/share/anarchy` holds the read-only image defaults shipped with Anarchy. You never edit these directly — updates replace the OS tree atomically.
- `~/.config` holds your personal overrides. Hyprland and Anarchy load image defaults first, then apply your override files on top, and upgrades never clobber `~/.config`.

The easiest way in is the Anarchy menu (`Super + Space`): _Setup > Config > Keybindings_, _Setup > Config > Input_, and _Setup > Config > [file]_ (`anarchy config edit <surface>`) seed `~/.config/` from the image example if absent and open it in your editor (Neovim by default; change it under _Setup > Default Apps_). When you finish editing, components that need a reload restart automatically.

### The key files

| File | Purpose |
| --- | --- |
| `~/.config/hypr/hyprland.lua` | Optional full override entry point; normally Hyprland starts directly from `/usr/share/anarchy/default/hypr/anarchy.lua`. [Learn more about Hyprland configs](https://wiki.hypr.land/Configuring/). |
| `~/.config/hypr/bindings.lua` | Your own hotkeys and overrides of the defaults. |
| `~/.config/hypr/monitors.lua` | Monitor settings the monitor panel doesn't cover, like rotation, extra modes, or keeping a monitor off. |
| `~/.config/hypr/input.lua` | Controls your keyboard layout, mouse, and trackpad settings. |
| `~/.config/hypr/looknfeel.lua` | Controls gaps, borders, animations, and the rest of the look. |
| `~/.config/hypr/autostart.lua` | Controls extra processes started with the session. |
| `~/.config/anarchy/shell.json` | Controls the Anarchy shell: bar position, layout, and widgets, plus screensaver, lock, and idle timings. |
| `~/.config/ghostty/config` | Controls your terminal (Ghostty is the default; Foot and Kitty configs live under `foot/foot.ini` and `kitty/kitty.conf`). |
| `~/.config/XCompose` | Defines your quick-access emoji and name/email autocomplete. Make sure to run `anarchy restart xcompose` after making changes. |

If you end up making a lot of tweaks, backing up `~/.config` with [GNU Stow](https://www.gnu.org/software/stow/) or Anarchy Settings (`den`) Sync makes moving machines easy.

### Resetting to the defaults

If you make a mess of a configuration override, back it up and return cleanly to the image default:

| What | How | What it does |
| --- | --- | --- |
| One config surface | _Update > Troubleshooting_ in the Anarchy menu or `anarchy config reset <surface>` | Moves `~/.config/...` aside as `.bak.<timestamp>` so the image default applies again |
| All Hyprland modules | `anarchy config reset hyprland` | Backs up your `~/.config/hypr/*.lua` overrides cleanly |
| Whole OS tree | `sudo bootc rollback` + reboot | Returns `/usr` to the previous image deployment without altering `~/.config` |

### Changing a hotkey

You can override any default binding from `~/.config/hypr/bindings.lua`. For example, to install and bind Joplin (`anarchy software install` or Flatpak):

```lua
o.rebind("SUPER + SHIFT + O", "Joplin", "flatpak run net.cozic.joplin_desktop")
```

`o.rebind` removes the existing binding before adding its replacement. It takes the same arguments as `o.bind`, including launch helpers and binding options. Use `o.bind` to add a binding, or `hl.unbind` to remove one without replacing it.

### Starting your own apps with the session

If you want something to run every time you log in, put it in `~/.config/hypr/autostart.lua`:

```lua
o.launch_on_start("my-service")
```

That starts the command inside the UWSM session, so it is cleaned up when you log out.

### Adding your own shell exports, functions, and aliases

Anarchy sets up zsh, Bash, Fish and Nushell with the same aliases, functions and tools. Add your own in the file of the shell you use; none of them is overwritten by OS updates:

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

The Anarchy menu (`Super + Space`) can be extended with your own rows in `~/.config/anarchy/extensions/anarchy-menu.jsonc`:

```jsonc
"personal": {"icon":"","label":"Personal"},
"personal.notes": {"icon":"󰎞","label":"Notes","action":"anarchy-launch-editor ~/notes"},
```

Reuse an existing dotted id to override a built-in row.

### Running scripts on system events

Anarchy fires hooks at system events. Scripts live in `~/.config/anarchy/hooks/<event>.d/`, one directory per event, and any executable file without `.sample` runs as your user when that event occurs:

| Event | When it runs |
| --- | --- |
| `post-boot` | Right after the desktop has started |
| `post-update` | Near the end of `anarchy update`, after user software updates finish |
| `theme-set` | After a theme change (theme name in `$1`) |
| `font-set` | After a font change (font name in `$1`) |
| `battery-low` | When the battery gets low (percentage in `$1`) |

Drop `.sample` from an example file to enable it, or install a script with `anarchy hook install post-boot ~/my-hook`.

### Hacking on Anarchy itself

Don't modify files under `/usr/share/anarchy` (they belong to the read-only image). Switch to the `dev` channel via _Update > Channel > Dev_ (`anarchy channel set dev`) instead to overlay your session onto the desktop source tree at `~/anarchy/anarchy` inside the monorepo checkout. Switch back with `anarchy channel set stable`.
