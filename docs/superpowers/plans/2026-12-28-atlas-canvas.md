# Atlas and Canvas: two endless layouts

Approved 2026-12-28. Two layouts picked per workspace beside Tiling, Floating, Scrolling, Orbit and Grid, sharing one small Hyprland plugin for zoom and panning. Existing layouts and hotkeys stay as they are. Everything is marked experimental.

- **Atlas:** an endless tiled grid in all four directions. The view settles on a window, with its neighbours peeking in at the edges.
- **Canvas:** an endless free canvas after driftwm. Windows float anywhere at their own size with Collar's titlebars, and the view glides and stops anywhere.
- **Roam:** the plugin (C++, its own folder, like `collar/` and `perk/`). It draws the zoomed-out view and follows the fingers.

## Steps

The user tries each step before the next begins. Nothing is pushed until they say so.

1. **Atlas in Lua.** Opening, focusing, moving, resizing, peeking edges, remembered after a reload. Usable with no plugin.
2. **A test plugin that only zooms out.** Go or no-go: do off-screen windows keep drawing, and do Collar's titlebars shrink with their windows? If not, stop here and keep Atlas.
3. **Roam.** Pinch or a key zooms out, arrows or a click pick, Enter goes, Esc returns; fingers pan. Atlas gets its map.
4. **Canvas.** Free placement, a gliding pan, positions remembered.
5. **Using apps while zoomed out.** Clicks, menus and drags land in the right place.
6. **Finish.** Settings, menu, manual, packaging and pins.

## Behaviour

- A new window takes the next free cell to the right in Atlas, and a free spot near the view in Canvas.
- Moving into a taken cell swaps the two windows; moving into a free one leaves the hole.
- Without Roam, Atlas still tiles and Canvas acts as Floating. Roam does nothing unless a workspace uses one of the two.
- New hotkeys are only for zooming and panning, on free keys, and the user sees the list first.

## Left out at first

A minimap, lens effects, one canvas across every monitor, finding a window by typing, and Tiny mode.

## Where Atlas goes in

- `anarchy/default/hypr/layouts.lua` holds Orbit and Grid. Their provider takes a window's place from Hyprland's window order. Atlas needs a cell for each window instead, so it gets a file of its own, registered from `hyprland_name`.
- `Super + arrows` and `Super + Shift + arrows` in `bindings/tiling.lua` use Hyprland's own directions. Check whether those reach windows off the screen; if not, wrap them as `layouts.resize` wraps the native resize, leaving every other layout on the native action.
- `layouts.resize` and the two mouse bindings work from dividers, which Atlas has none of.
- Every place that lists the layouts: `anarchy-hyprland-workspace-layout-{current,default,toggle}`, `anarchy-workspace`, `workspace-modes.lua`, the menu, `cli.json` and `shell.json`, `Workspaces.qml`, `DockWindow.qml`, `kit/status/kit-status.c`, Den (`features.cpp`, `store.cpp`, `PaneDesktop.qml`, `DesktopWorkspaces.qml`), manual pages 08 and 10, and the skill's `hyprland.md`.
- Tests extend `test/shell.d/hyprland-workspace-layout-test.sh`; the cell and camera rules are plain Lua, tested without Hyprland.

## What is known about the others

- hyprscroll2d (MIT) is this grid in pure Lua, tested by its author on Hyprland 0.56 only, with no zoom, panning by touch or memory across reloads. Its rules can be reused with credit.
- Phantomat (BSD-3-Clause, C++) shows a zoomable canvas of floating windows works as a Hyprland plugin. Its code can be reused with credit.
- driftwm is GPL-3.0-or-later: ideas only, no code.
- Hyprland's Lua layouts place and size windows. They cannot draw one smaller, which is why zoom needs a plugin. Its Lua gestures take a function, but nothing found says they report the fingers' movement as it happens.
