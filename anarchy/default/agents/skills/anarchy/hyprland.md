# Hyprland Configuration

Read this before changing keybindings, monitors, window rules, or any other
Hyprland (window manager) configuration.

Anarchy configures Hyprland in Lua. The image entry point loads optional user overrides from `${XDG_CONFIG_HOME:-$HOME/.config}/hypr`. Use `anarchy config edit hypr/looknfeel` to open an override, creating it from the example if needed.

```
~/.config/hypr/
├── hyprland.lua       # Main config (loads Anarchy defaults, then user files)
├── early.lua          # Switches read before Anarchy's defaults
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
- Use `anarchy config reset hypr/looknfeel` to back up one override, or `anarchy config reset hyprland` for all the Lua overrides. Log in again if you reset the main entry point.

After reloading a saved keybinding edit, use `hyprctl binds` to check the registered chord and try the shortcut when safe to confirm what it does. For an input edit, query the specific option with `hyprctl getoption <option>` and compare it with the saved value. For example, query `input:touchpad:natural_scroll` for touchpad scrolling or `input:kb_layout` for the configured keyboard layout list. Use `hyprctl devices` for the active layout on each keyboard and `hyprctl monitors all` for displays. Use read-only queries for verification because `keyword`, mutating `eval`, and `dispatch` can change the session independently of the saved file. If you cannot check the live effect, report what you verified and which check remains.

The two `.conf` files are read by separate processes, so `hyprctl` neither
applies nor validates them:
- `hyprsunset.conf` (night light): apply changes with `anarchy restart hyprsunset`; reset with `anarchy config reset hypr/hyprsunset.conf`
- `xdph.conf` (screen-sharing portal): applies when the portal restarts, e.g. on next login

## Keybindings

Edit `~/.config/hypr/bindings.lua`. The defaults it loads live in `$ANARCHY_PATH/default/hypr/bindings/*.lua` and are the best examples. Format:
```lua
o.bind("SUPER + SHIFT + R", "SSH", "xdg-terminal-exec -e ssh your-server")  -- a plain command; xdg-terminal-exec opens the default terminal
o.bind("SUPER + SHIFT + B", "Browser", { anarchy = "browser" })     -- runs anarchy-launch-browser (the default browser)
o.bind("SUPER + SHIFT + O", "Obsidian", { launch = "obsidian" })    -- launch wraps with uwsm-app
o.bind("SUPER + SHIFT + O", "Obsidian", { launch = "obsidian", focus = "^obsidian$" })  -- focus the window if it's already open
o.bind("SUPER + SHIFT + E", "Email", { webapp = "https://mail.google.com" })  -- open a URL as a web app (add focus = true to reuse its window)
o.bind("SUPER + SHIFT + D", "Docker", { tui = "lazydocker" })       -- run a TUI in the default terminal (add focus = true to reuse its window)
o.bind("SUPER + M", "Theme menu", { menu = "theme" })              -- toggle an Anarchy menu route
o.bind("SUPER + N", "Network", { panel = "anarchy.network" })      -- toggle a shell panel
```

Launch the user's chosen defaults through `{ anarchy = "browser" }`, `{ anarchy = "editor" }` and `o.launch_terminal()` rather than naming an app, so the binding follows `anarchy default ...` (see [`apps.md`](apps.md)). `{ anarchy = "files" }` always opens Stash, whatever `inode/directory` is set to; to bind another file manager, name it with `{ launch = ... }`.

Prefer `{ menu = ... }` and `{ panel = ... }` over running `anarchy-menu toggle ...` or `anarchy-shell shell toggle ...` as a command. Routes and panels listed in `$ANARCHY_PATH/default/anarchy/shortcuts` go straight to the running shell as Hyprland global shortcuts, with no process started on each press; any other route or panel still works, through the command.

View current bindings: `anarchy menu keybindings --print`

**IMPORTANT: When re-binding an existing key:**

1. First check existing bindings: `anarchy menu keybindings --print`
2. If the key is already bound, use `o.rebind(...)` to remove the existing binding and add its replacement. It takes the same arguments as `o.bind(...)`.
3. Inform the user what the key was previously bound to

Example - rebinding SUPER+F (which is bound to fullscreen by default):
```lua
-- Replace SUPER+F (was: fullscreen) with the file manager.
o.rebind("SUPER + F", "File manager", { anarchy = "files" })
```

Tell the user which action was replaced. Use `hl.unbind(...)` to remove a binding. Run `anarchy config edit hypr/early` and set `anarchy_default_bindings = false` to drop every Anarchy binding.

## Look and Feel

Common appearance changes have commands, which save the choice so `looknfeel.lua` needn't be edited:

```bash
anarchy hyprland corners [theme|sharp|rounded]                 # Window corners
anarchy hyprland window transparency [opaque|transparent|glassy]
anarchy hyprland window gaps toggle                            # No gaps <-> default gaps
anarchy hyprland workspace layout default [dwindle|floating|scrolling]
anarchy toggle fullscreen-desktop                              # Hide the bar and remove gaps together
anarchy toggle animations                                      # Animations, blur and shadows off (slow GPUs)
```

For anything else (gap sizes, border width and colors, blur strength, animation curves), edit `~/.config/hypr/looknfeel.lua`.

## Keyboard, Mouse, and Touchpad

Keyboard layouts, repeat rate, mouse sensitivity, and touchpad behavior go in `~/.config/hypr/input.lua`; it ships with commented examples:

```lua
hl.config({
  input = {
    kb_layout = "us,dk",
    kb_options = "anarchy:shift_caps_compose,grp:alts_toggle",  -- Left Alt + Right Alt switches layouts
    touchpad = { natural_scroll = true },
  },
})
```

- `anarchy setup keyboard` picks the layouts interactively, and `anarchy setup input [mozc|hangul|pinyin|chewing|cangjie5]` adds a Japanese, Korean or Chinese input method (fcitx5, configured in `~/.config/fcitx5/`).
- Compose sequences go in `~/.XCompose`; apply with `anarchy restart xcompose`.
- `anarchy device keyboard toprow [mediakeys|fnkeys]` picks what the top row sends; `anarchy device touchpad|touchscreen [on|off|toggle]` turns those off.
- To drop Anarchy's touchpad gestures, run `anarchy config edit hypr/early` and uncomment `anarchy_default_gestures = false`.

## Display/Monitors

Set a monitor's scale, resolution and position with the commands the monitor panel uses. They apply at once and save the choice for that physical monitor in `~/.local/state/anarchy/monitors/settings`, which wins over `monitors.lua`:
```bash
anarchy hyprland monitor scaling --monitor DP-1 1.6
anarchy hyprland monitor resolution --monitor DP-1 3840x2160@60
anarchy hyprland monitor rotate --monitor DP-1 90
anarchy-hyprland-monitor-layout eDP-1=0x0 DP-1=1280x0   # logical pixels, after scale
anarchy hyprland monitor internal [on|off|toggle]      # The laptop's own display
anarchy hyprland monitor internal mirror [on|off|toggle]  # Mirror it to every external monitor
anarchy display text size [9-20|reset]                 # Scale text in the shell, GTK apps and terminals together
```

Edit `~/.config/hypr/monitors.lua` only for what those don't cover: a mode the monitor panel doesn't offer (it already sets resolution, refresh rate and rotation), keeping a monitor off (`disabled = true`), 10-bit color, variable refresh rate, the default scale for monitors without a choice, or `GDK_SCALE`. The file ships with commented examples. If the user wants that file alone to set their monitors, overriding the monitor panel, add `anarchy_monitor_panel_settings = false` to it. Format:
```lua
hl.monitor({ output = "DP-2", mode = "2560x1440@144", position = "auto", scale = 1.5 })
```

List monitors and supported modes: `hyprctl monitors all`

For text size, read `anarchy display text size` before and after setting it with `anarchy display text size <size>`, then check the affected app. A running Foot instance picks up the change when relaunched.

For whole-display scale, read the current scale with `anarchy hyprland monitor scaling --monitor <name>`. With panel settings enabled, append the desired numeric scale (1–4). For an increase, choose a value above the current scale and stop if none is available. The setter adjusts the request to fit the current mode and can apply it even if saving fails. Query the same output and confirm the effective scale matches the requested scale after adjustment, or that it moved in the requested direction if the user asked for an increase or decrease without specifying a value. Match the last tab-separated field in `${XDG_STATE_HOME:-$HOME/.local/state}/anarchy/monitors/settings` against `anarchy-hyprland-monitor-identity <name>` and confirm the third field matches the new live scale. With `anarchy_monitor_panel_settings = false`, edit the output's rule directly in `monitors.lua` and skip the setter. Run `hyprctl reload` and confirm the same output matches the saved scale or monitor rule.

## Window Rules

**CRITICAL: Hyprland window rules syntax changes frequently between versions.**

Before writing ANY window rules, you MUST fetch the current documentation from the official Hyprland wiki:
- https://wiki.hypr.land/Configuring/Basics/Window-Rules/

DO NOT rely on cached or memorized window rule syntax. The format has changed multiple times and using outdated syntax will cause errors or unexpected behavior.

Window rules go in `~/.config/hypr/hyprland.lua` or a required Lua module. Prefer Anarchy's `o.window(match, rules)` helper — see examples in `$ANARCHY_PATH/default/hypr/windows.lua`.
