# roam

A Hyprland plugin for Reynard's two endless layouts, Atlas and Canvas. It is a camera over the windows: it zooms out to show them all and moves about, while every window keeps its size and place and stays usable.

Hyprland loads a plugin only if it was built for that exact Hyprland, so roam ships as its own RPM package, `roam`, rebuilt by [reynard-linux/packages](https://github.com/reynard-linux/packages) whenever Hyprland moves. Reynard's `default/hypr/camera.lua` loads it from a fixed path, `/usr/lib64/roam/roam.so`. Without it, Atlas still tiles and Canvas is a floating workspace.

## From the touchpad and mouse

| Input | What it does |
| --- | --- |
| Three-finger swipe | Moves the camera, and a flick carries on |
| Three-finger pinch | Zooms, about the pointer |
| Two-finger pinch | Zooms while zoomed out, with Super, or away from a window |
| Four-finger swipe | Goes to the next window that way |
| Super + two-finger scroll | Moves the camera |

This applies only on a workspace with one of the two layouts, and not over a panel.

## Lua functions

Under `hl.plugin.roam`, for `default/hypr/`.

| Function | What it does |
| --- | --- |
| `show(monitor, zoom, x, y, ms, free)` | Moves the camera, in `ms` milliseconds; `free` leaves the windows usable there |
| `hide(ms)` | Brings it back to full size |
| `view()` | The zoom, and where the corner of the monitor is drawn |
| `pointer()` | Where the pointer is among the windows |
| `own_gestures(layout, ...)` | The layouts that take every swipe for themselves |
| `canvases(by_default, workspace, ...)` | The workspaces that are a canvas, or, when that is the default, the ones that aren't |

It calls `o.layouts.camera_taken`, `camera_clicked` and `camera_let_go` when a hand takes the camera, clicks a window, and lets go near full size.

## How it works

Only the drawing changes. Roam hooks the few places in Hyprland that decide which windows are drawn, how much of the screen is redrawn, and where the pointer is, and does nothing in any of them while the camera is at rest. At full size nothing is scaled.

## Building

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
```

It needs the development files of the Hyprland it is to run in. Try a build in a nested Hyprland (`test/headless` in `reynard/`), never in the desktop you are using: a crash in a plugin takes Hyprland with it.

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE).
