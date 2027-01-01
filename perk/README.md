# perk

A Hyprland plugin for Reynard's mouse cursor. Shake the mouse and the cursor grows until you stop, so it is easy to find. It can also lean as it moves: tilt, trail behind the hand, or stretch. On the edge of a window the resize arrow turns with the edge and the curve of its corners. It has two heads where the edge can be moved and one, pointing out, where it can't. One shape melts into the next, and can turn back at any point on the way.

Hyprland loads a plugin only if it was built for that exact Hyprland, so perk ships as its own RPM package, `perk`, rebuilt by [reynard-linux/packages](https://github.com/reynard-linux/packages) whenever Hyprland moves. Reynard's `default/hypr/cursor.lua` loads it from a fixed path, `/usr/lib64/perk/perk.so`, and leaves the cursor to Hyprland when the file is missing or refuses to load.

## Options

Under `plugin.perk` in Hyprland's config. Reynard sets them from `default/reynard/cursor.toml` and `reynard cursors`.

| Option | Default | What it does |
| --- | --- | --- |
| `shake` | `true` | Enlarge the cursor while the mouse is shaken |
| `size` | `4` | How many times its size it grows to |
| `needed` | `3.5` | How many times over the pointer has to cross its own ground within 600 ms to count as a shake |
| `effect` | `none` | How the cursor leans as it moves: `none`, `tilt`, `rotate` or `stretch` |
| `fluid` | `false` | Turn the resize arrow with the edge under it. Only for a cursor set whose resize arrows are one drawing at different angles, as Kite's are; Reynard turns it on for Kite alone. A set can draw the arrow for an edge that can't be moved, pointing up, as `fixed-edge` |
| `melt` | `true` | Melt one shape into the next while `fluid` is on |

`hl.plugin.perk.preview()` enlarges the cursor for a moment where it is.

A shake doesn't count while a mouse button is held or while the monitor under the pointer shows a fullscreen window.

## How it works

- **Nothing in Hyprland is replaced.** Perk listens to Hyprland's own events and hands its pointer manager a picture, as an app does. It has no function hooks.
- **It rests when the cursor does.** It looks at where the pointer is at most every 8 ms, and only when it moved. Its one timer is armed only while the cursor grows, shrinks, leans, turns or melts.
- **The normal cursor stays Hyprland's.** The hardware cursor is given up on the monitor under the pointer only while the cursor is enlarged.
- **The picture is drawn at the size it is shown.** It comes from the cursor set's SVG drawings, or its largest picture if it has none. GTK 3 apps send a picture without saying which shape it is, so it is looked up among the set's own. A cursor an app drew itself, such as a brush, becomes the set's arrow while enlarged.

`motion.cpp` recognizes a shake and works out how the cursor leans and where the arrow points, `picture.cpp` draws it, `melt.cpp` turns one shape into another, and `cursor.cpp` ties them to Hyprland.

## Building

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
```

It needs the development files of the Hyprland it is to run in. Try a build in a nested Hyprland (`test/headless` in `reynard/`), never in the desktop you are using: a crash in a plugin takes Hyprland with it. `tools/app-cursor.c` is a window whose app draws its own cursor, for trying the cases above.

## Origin and license

The effects and the way a shake is recognized are adapted from [hypr-dynamic-cursors](https://github.com/VirtCode/hypr-dynamic-cursors) by Virt. GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE).
