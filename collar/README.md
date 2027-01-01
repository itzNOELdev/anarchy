# collar

A native Hyprland plugin that gives Reynard's floating workspace mode its window titlebars. It draws theme-neutral titlebars on floating windows; dragging one moves the window, and a maximized window dragged by its titlebar comes back to its floating size under the pointer.

Reynard core has no build step, so the plugin ships as its own RPM package, `collar`, which [reynard-linux/packages](https://github.com/reynard-linux/packages) builds from this folder. Reynard loads it from its Lua config only while a workspace floats, from a fixed path:

```lua
hl.plugin.load("/usr/lib64/collar/collar.so")
```

That path is a contract with Reynard core. The plugin still registers itself with Hyprland as `hyprbars` and keeps the `hl.plugin.hyprbars.add_button()` Lua interface and the `plugin.hyprbars.*` options, because Reynard's config is written against those names.

## Origin and license

This is a fork of Hypr Development's [BSD-licensed hyprbars](https://github.com/hyprwm/hyprland-plugins/tree/main/hyprbars). The source was adapted from the Reynard Windows 98 theme's `vendor/hyprbars` fork ([theme project](https://github.com/omacom/omarchy-98-theme)), which supplies Hyprland 0.56 Lua API support and safe coexistence with the earlier Windows XP fork. Colors, font, rounding, and actions are supplied by Reynard's configuration; no theme styling is embedded in the renderer.

Collar is under GPL-3.0, in [LICENSE](LICENSE). The original hyprbars license (BSD-3-Clause) and that of the changes Omarchy made to it (MIT) are kept in [NOTICE](NOTICE). The package installs both under `/usr/share/licenses/collar/`.

## Added options

These are in addition to the upstream `plugin.hyprbars` titlebar settings.

| Option | Default | Behavior |
| --- | --- | --- |
| `enabled` | false | Upstream defaults to true. Off here, so a plugin left loaded after the config stops configuring it draws nothing. |
| `bar_app_icon` | false | Shows the app's icon in the titlebar, with the title or on its own when `bar_title_enabled` is false. Unclaimed `org.reynard.*` windows fall back to the `reynard` icon; windows without an icon stay blank. |
| `bar_color_inactive` | transparent | Inactive titlebar color; transparent falls back to `bar_color`. |
| `workspace_tag` | empty | When set, titlebars apply only to floating windows with this tag. Removing the tag or tiling the window immediately releases titlebar space. |
| `endless_tag` | empty | Windows with this tag stay where they are dropped, with their titlebar off the screen as well. |
| `card_tag` | empty | Tiled windows with this tag get a bar with the app's icon and name, without buttons. |
| `card_height` | `24` | The height of that bar. |
| `more_tag`, `covered_tag` | empty | Of those, the one with the first tag shows the icons and number of the ones with the second. |
| `on_more_click` | empty | Command to run on a click on that number. |

## Following a window's own decorations

The `hyprbars:no_bar` window rule hides the titlebar outright when true. Set to `"csd"`, it hides it only while the window draws its own decorations:

```lua
hl.window_rule({ match = { class = "google-chrome" }, ["hyprbars:no_bar"] = "csd" })
```

A window that asks the compositor for server-side decorations through xdg-decoration then gets a titlebar, and one that asks for client-side ones, or does not ask, gets none. A Chromium browser asks according to its "Use system title bar and borders" setting, so the titlebar follows that setting, live, and never doubles the browser's own frame.

## Titles

A titlebar shows the name of the app the window belongs to, when a desktop entry claims the window's class through `StartupWMClass` or its file name, and the window's own title otherwise. A web app titles its window with its page or just its domain, so this is what keeps `web.whatsapp.com` reading WhatsApp. A web app's window is named after the address it opened at, and its entry names only the window the app starts at, so a window opened further into the app, such as `chrome-mail.google.com__mail_u_0-Default` from a link into a mailbox, goes to the entry whose `StartupWMClass` is on the same host (`chrome-mail.google.com__-Default`) when none names it outright. Entries are read from `$XDG_DATA_HOME/applications` and then `$XDG_DATA_DIRS`, so a user's own entry wins, and an entry added while Hyprland runs is picked up within a couple of seconds.

## Icons

With `bar_app_icon` on, the icon is the `Icon` of the desktop entry that claims the window, looked up under hicolor in the same data directories: `scalable/apps` first, then the largest fixed size, then `/usr/share/pixmaps`.

An entry may name another icon for titlebars with `X-Reynard-Titlebar-Icon`. A launcher icon is often drawn as a window of its own, such as a terminal with the app's logo in it, which reads as a window inside a window on a titlebar, so the entry can point at the logo alone:

```ini
Icon=reynard-agent-claude
X-Reynard-Titlebar-Icon=reynard-agent-claude-logo
```

The value is an icon name or an absolute path, as `Icon` is. When it names nothing that is installed, the titlebar shows the entry's `Icon`, so an entry can name an icon only some icon sets draw.

## Resizing from the top

A titlebar sits over the window's top border, and Hyprland measures the band it resizes from out of the window's content, so that band lands under the titlebar, where a press drags the window instead. With `general:resize_on_border` on, the titlebar takes over the top edge itself: a press in the band from the titlebar's top 4 pixels out over the border and `general:extend_border_grab_area` resizes the window from its top, or from a top corner past either end. Hyprland doesn't point that band out either, so the titlebar shows the resize cursor over it.

On Reynard an icon may be drawn in the theme's colors, for an app the icon set in use has no drawing for. `reynard icons match` decides that, and writes what to match to `~/.local/state/reynard/current/icons.match`: the theme's colors, the icons the set draws itself, and the apps left alone. The plugin has no setting of its own; it reads that file, and draws every icon as it is when the file is empty, missing or unreadable. The recoloring is in `iconMatch.cpp`, on the CPU and in memory, about 3 ms for an icon each time its colors change. It is the same as the shell's shader, and `reynard/test/shell.d/icon-match-test.sh` holds the two together.

`hl.plugin.hyprbars.refresh_icons()` reads the icons and that file again and redraws the titlebars. Nothing is watched or polled: `reynard-icons-match` and the icon and theme switches call it.

## Drawn button icons

A button's `icon` is text, drawn in whichever font has the glyph, so a row of them never quite shares a box, a baseline or a stroke. A button may name a `shape` instead, which the plugin draws itself: `minimize`, `maximize` or `close`.

```lua
hl.plugin.hyprbars.add_button({
  bg_color = "rgb(24283b)", fg_color = "rgb(c0caf5)", size = 20, icon = "□", shape = "maximize",
  action = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle", window = "address:%WINDOW%" })']],
})
```

The shapes share one frame, half the button's size, and one stroke, a twentieth of it, laid out in whole physical pixels at every monitor scale. `icon` stays required: it is what a shape this build doesn't know falls back to, and what an older build shows.

## Button hover

A button under the pointer is highlighted in its own icon color at low opacity, so the effect follows any theme without a setting of its own.

## Window targeting with `%WINDOW%`

Button `action` commands and `on_double_click` may contain `%WINDOW%`. Every occurrence is replaced synchronously with the clicked titlebar's window address, such as `0x1234abcd`, before the command is spawned. Use it to keep asynchronous actions targeted at the clicked window when focus changes before the command runs:

```lua
hl.plugin.hyprbars.add_button({
  bg_color = "rgb(f7768e)", fg_color = "rgb(1a1b26)", size = 18, icon = "×",
  action = [[hyprctl dispatch 'hl.dsp.window.close({ window = "address:%WINDOW%" })']],
})
```

The replacement contains only `0x` and hexadecimal digits; no window title or other application-controlled text enters the command.

## Dragging

The plugin calls `o.snap.dragged()` as a titlebar drag begins and `o.snap.dropped()` as it ends, when Reynard's config has them. That config follows the drag with these:

| Function | Answer |
| --- | --- |
| `hl.plugin.hyprbars.dragged()` | The address of the window being dragged, by its titlebar or otherwise |
| `hl.plugin.hyprbars.resize_dragged(width, height)` | Gives that window another size and keeps it under the pointer |
| `hl.plugin.hyprbars.frame(address)` | How much the border and titlebar take on the left, top, right and bottom |

## Hyprland ABI

A Hyprland plugin is only compatible with the exact Hyprland build whose headers it was compiled against, and Hyprland refuses to load a mismatched build. The RPM package is rebuilt whenever `hyprland` changes so it always matches the compositor it loads into.

Plugin-owned C++ symbols have a `ReynardFloating` prefix and the library is built with `-fno-gnu-unique`, so it can be unloaded and reloaded cleanly alongside other hyprbars forks such as the Windows XP theme's. Do not use whole-library hidden visibility: Hyprland shares inline state through its headers.

## Layout

The plugin source sits at the top level and builds with CMake. `tools/verify.py` is a nested-compositor verifier, with `pointer.c` and the wlr virtual pointer protocol it uses to drive real pointer input; it is not part of the build.

## Building

With the Hyprland headers from the `hyprland` package installed:

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
```

To build an RPM release for Reynard's images, update `collar/build.sh` in `reynard-linux/packages`.

## Verifying

```bash
python3 tools/verify.py build/collar.so
```

The verifier needs a running Hyprland session with exactly one Hyprland instance, plus `foot`, `grim`, `wayland-scanner`, `wayland-protocols`, `pkg-config`, and a C compiler. It starts a disposable nested Hyprland with its own runtime directory and never loads the candidate library into the parent compositor. It checks repeated load/reload/unload, interleaved with the Windows XP fork when `/usr/lib/reynard-windows-xp/hyprbars.so` is installed, and that a loaded plugin the config no longer configures reserves no titlebar space. It then exercises real pointer titlebar dragging to the screen edges without snapping or losing the titlebar off the top, double-click maximize, and restoring a maximized window by dragging its titlebar. A two-window regression check deliberately delays button and double-click commands and changes focus before they run, to verify that actions keep the clicked window as their target. A final check confirms that `workspace_tag`-scoped titlebars release their space immediately when a window is tiled or untagged.

Screenshots and logs go to `/tmp/collar-verification` by default; pass `--artifacts DIR` to change it.
