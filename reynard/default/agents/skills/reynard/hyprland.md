# Hyprland Configuration

Read this before changing keybindings, monitors, window rules, or any other
Hyprland (window manager) configuration.

Reynard configures Hyprland in Lua. The image entry point loads optional user overrides from `${XDG_CONFIG_HOME:-$HOME/.config}/hypr`. Use `reynard config edit hypr/looknfeel` to open an override, creating it from the example if needed.

```
~/.config/hypr/
├── hyprland.lua       # Main config (loads Reynard defaults, then user files)
├── early.lua          # Switches read before Reynard's defaults
├── bindings.lua       # Keybindings
├── monitors.lua       # Display configuration
├── input.lua          # Keyboard/mouse settings
├── looknfeel.lua      # Appearance (gaps, borders, animations)
├── autostart.lua      # Startup applications
├── hyprsunset.conf    # Night light / blue light filter
└── xdph.conf          # Screen sharing / desktop portal
```

**Key behaviors (the `.lua` files):**
- Hyprland auto-reloads on config save (no restart needed for most changes)
- Use `hyprctl reload` to force reload
- After ANY Hyprland Lua config change, validate with `hyprctl reload` followed by `hyprctl configerrors`
- If `hyprctl configerrors` reports errors, address them and rerun validation until clean or until a real blocker is identified
- Use `reynard config reset hypr/looknfeel` to back up one override, or `reynard config reset hyprland` for all the Lua overrides. Log in again if you reset the main entry point.

What the user chose in Settings is in `~/.config/reynard/hyprland.json`, which loads before these files, so these win. Never edit it by hand: `reynard option`, `reynard shortcut`, `reynard login-item` and `reynard window-rule` change it, check the change with Hyprland and take it back if it is rejected. Prefer them for a simple change, as the user then sees it in Settings. They exit 1 and name the file when one of the user's own decides instead; change that file then.

The two `.conf` files are read by separate processes, so `hyprctl` neither
applies nor validates them:
- `hyprsunset.conf` (the user's own night light times, read only while `reynard nightlight schedule` is off): apply changes with `reynard restart hyprsunset`; reset with `reynard config reset hypr/hyprsunset.conf`
- `xdph.conf` (screen-sharing portal): applies when the portal restarts, e.g. on next login

## Keybindings

For an app, command, web app or menu, use `reynard shortcut add "SUPER + E" launch|command|webapp|menu <what> "<name>"`; `reynard shortcut off "SUPER + K"` turns off a default. For anything else, edit `~/.config/hypr/bindings.lua`. The defaults it loads live in `$REYNARD_PATH/default/hypr/bindings/*.lua` and are the best examples. Format:
```lua
o.bind("SUPER + SHIFT + R", "SSH", "xdg-terminal-exec -e ssh your-server")  -- a plain command; xdg-terminal-exec opens the default terminal
o.bind("SUPER + SHIFT + B", "Browser", { reynard = "browser" })     -- runs reynard-launch-browser (the default browser)
o.bind("SUPER + SHIFT + O", "Obsidian", { launch = "obsidian" })    -- launch wraps with uwsm-app
o.bind("SUPER + SHIFT + O", "Obsidian", { launch = "obsidian", focus = "^obsidian$" })  -- focus the window if it's already open
o.bind("SUPER + SHIFT + E", "Email", { webapp = "https://mail.google.com" })  -- open a URL as a web app (add focus = true to reuse its window)
o.bind("SUPER + SHIFT + D", "Docker", { tui = "lazydocker" })       -- run a TUI in the default terminal (add focus = true to reuse its window)
o.bind("SUPER + Y", "Theme menu", { menu = "theme" })              -- toggle a Reynard menu route
o.bind("SUPER + N", "Network", { panel = "reynard.network" })      -- toggle a shell panel
```

Launch the user's chosen defaults through `{ reynard = "browser" }`, `{ reynard = "editor" }` and `o.launch_terminal()` rather than naming an app, so the binding follows `reynard default ...` (see [`apps.md`](apps.md)). `{ reynard = "files" }` always opens Stash, whatever `inode/directory` is set to; to bind another file manager, name it with `{ launch = ... }`.

Prefer `{ menu = ... }` and `{ panel = ... }` over running `reynard-menu toggle ...` or `reynard-shell shell toggle ...` as a command. Routes and panels listed in `$REYNARD_PATH/default/reynard/shortcuts` go straight to the running shell as Hyprland global shortcuts, with no process started on each press; any other route or panel still works, through the command.

View current bindings: `reynard menu keybindings --print`

**IMPORTANT: When re-binding an existing key:**

1. First check existing bindings: `reynard menu keybindings --print`
2. If the key is already bound, use `o.rebind(...)` to remove the existing binding and add its replacement. It takes the same arguments as `o.bind(...)`.
3. Inform the user what the key was previously bound to

Example - rebinding SUPER+F (which is bound to fullscreen by default):
```lua
-- Replace SUPER+F (was: fullscreen) with the file manager.
o.rebind("SUPER + F", "File manager", { reynard = "files" })
```

Tell the user which action was replaced. Use `hl.unbind(...)` to remove a binding. Run `reynard config edit hypr/early` and set `reynard_default_bindings = false` to drop every Reynard binding.

Keys that work only while something is shown over the windows (`switcher` for `Alt + Tab`, `layouts` for the layouts to choose from, `overview` for the whole of an Atlas or a Canvas, `region` for a screenshot's region) are bound with `o.bind_in(view, keys, action)` and removed with `o.unbind_in(view, keys)`; `$REYNARD_PATH/default/hypr/bindings/views.lua` has the defaults and the actions.

## Look and Feel

Common appearance changes have commands, which save the choice so `looknfeel.lua` needn't be edited:

```bash
reynard hyprland corners [theme|sharp|rounded]                 # Window corners
reynard hyprland window transparency [opaque|transparent|glassy]
reynard hyprland window gaps toggle                            # No gaps <-> default gaps
reynard hyprland workspace layout default [dwindle|floating|scrolling|orbit|grid|atlas|canvas|deck|duo|zones]
reynard hyprland workspace tiling [dwindle|master]              # How Tiling arranges windows here; --default for every other workspace
reynard hyprland workspace master side [left|right]             # Where Tiling's Master has the large window; `new [large|stack]` for where a new one goes
reynard hyprland workspace scrolling [sideways|down]            # Which way Scrolling goes here; --default for every other workspace
reynard toggle fullscreen-desktop                              # Hide the bar and remove gaps together
reynard hyprland window opacity glassy 60                      # Or active/inactive (Transparent), or default
reynard toggle animations                                      # Animations off (slow GPUs)
reynard toggle blur                                            # Blur behind Glassy windows, the bar and the dock
reynard motion [instant|fast|default|relaxed]                  # How fast windows, panels and menus open and close
```

Gap sizes, border width and any other single option: `reynard option set general:gaps_in 4 general:border_size 2`, with `default` to hand one back. For border colors, blur strength and animation curves, edit `~/.config/hypr/looknfeel.lua`.

## Keyboard, Mouse, and Touchpad

Keyboard layouts: `reynard setup keyboard us de:nodeadkeys` (`default` goes back to those of the install), which keeps input methods in step. Repeat rate, mouse sensitivity, and touchpad behavior are options (`reynard option set input:repeat_rate 50 input:touchpad:natural_scroll true`). Settings for one device go in `~/.config/hypr/input.lua`; it ships with commented examples:

```lua
hl.config({
  input = {
    kb_layout = "us,dk",
    kb_options = "reynard:shift_caps_compose,grp:alts_toggle",  -- Left Alt + Right Alt switches layouts
    touchpad = { natural_scroll = true },
  },
})
```

- `reynard setup keyboard` picks the layouts interactively, and `reynard setup input [mozc|hangul|pinyin|chewing|cangjie5]` adds a Japanese, Korean or Chinese input method (fcitx5, configured in `~/.config/fcitx5/`).
- Compose sequences go in `~/.config/XCompose`; apply with `reynard restart xcompose`.
- `reynard device keyboard toprow [mediakeys|fnkeys]` picks what the top row sends; `reynard device touchpad|touchscreen [on|off|toggle]` turns those off.
- To drop Reynard's touchpad gestures, run `reynard config edit hypr/early` and uncomment `reynard_default_gestures = false`.

## Display/Monitors

Set a monitor's scale, resolution and position with the commands the monitor panel uses. They apply at once and save the choice for that physical monitor in `~/.local/state/reynard/monitors/settings`, which wins over `monitors.lua`:
```bash
reynard hyprland monitor scaling --monitor DP-1 1.5
reynard hyprland monitor resolution --monitor DP-1 3840x2160@60
reynard hyprland monitor rotate --monitor DP-1 90
reynard-hyprland-monitor-layout eDP-1=0x0 DP-1=1280x0   # logical pixels, after scale
reynard hyprland monitor internal [on|off|toggle]      # The laptop's own display
reynard hyprland monitor internal mirror [on|off|toggle]  # Mirror it to every external monitor
reynard display                                        # Every display and what was chosen for it
reynard display off DP-1                               # on, off, mirror <display> <other>|none, main <display>
reynard display set DP-1 hdr=on                        # sync, depth, color, hdr and more: reynard display --help
reynard display text size [9-20|reset]                 # Scale text in the shell, GTK apps and terminals together
```

A monitor only takes scales its mode divides evenly by; `scaling` refuses any other and names the nearest two. One that leaves under 640x360 to work in, or is half the recommended one or less, is undone after 15 seconds unless `reynard hyprland monitor scaling keep` is run.

Edit `~/.config/hypr/monitors.lua` only for what those don't cover: a mode the monitor panel doesn't offer (it already sets resolution, refresh rate and rotation), the default scale for monitors without a choice, or `GDK_SCALE`. What a rule there sets for a monitor it names wins over the commands above, which then don't last past a reload. The file ships with commented examples. If the user wants that file alone to set their monitors, overriding the monitor panel, add `reynard_monitor_panel_settings = false` to it. Format:
```lua
hl.monitor({ output = "DP-2", mode = "2560x1440@144", position = "auto", scale = 1.5 })
```

List monitors and supported modes: `hyprctl monitors all`

## Window Rules

`reynard window-rule add class="^(mpv)$" float width=1280 height=720 workspace=3 display=DP-1` covers floating, tiling, centering, full screen, pinning, size, opacity and workspace, where the workspace is the number the user sees. Its `--help` lists the choices, and nothing below is needed for it.

**CRITICAL: Hyprland window rules syntax changes frequently between versions.**

Before writing ANY window rules, you MUST fetch the current documentation from the official Hyprland wiki:
- https://wiki.hypr.land/Configuring/Basics/Window-Rules/

DO NOT rely on cached or memorized window rule syntax. The format has changed multiple times and using outdated syntax will cause errors or unexpected behavior.

Window rules go in `~/.config/hypr/hyprland.lua` or a required Lua module. Prefer Reynard's `o.window(match, rules)` helper — see examples in `$REYNARD_PATH/default/hypr/windows.lua`.
