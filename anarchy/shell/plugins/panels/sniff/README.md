# Sniff

Anarchy's task manager in the bar: what is running and what it costs, the apps and services that start at sign-in, and live performance pages.

## Features

- Click the bar icon for a quick view of CPU, GPU, memory, swap, network and disk; right-click for the full manager
- Processes grouped by app, with their windows' workspaces; search, sort, and choose, reorder and resize columns
- End or force-quit a process after a confirmation, with the process rechecked before the signal is sent
- Performance pages for CPU (per core), memory, GPU, disks, network and battery, with history graphs
- Startup apps (XDG autostart entries and `o.launch_on_start` lines in `~/.config/hypr/autostart.lua`) and user services: enable, disable, start, stop or restart them. Session-critical units are shown but not offered for changes

Sniff reads `/proc` and `/sys` through a small Python helper that runs only while its panel is open. Column layout and other view settings are kept in `~/.local/state/anarchy/settings/sniff.ini`.

## Keys

`Super + Ctrl + U` opens the full manager, like the other bar panels' hotkeys; `Super + Shift + T` stays with btop. Scripts can open it with `anarchy-shell anarchy.sniff open`.

## Origin

Sniff is adapted from [Taskline](https://github.com/Foxems/omarchy-taskline) 0.3.2 by Foxems, under the MIT license kept here as upstream ships it (`LICENSE`); Anarchy's changes are under its own GPL-3.0, at upstream commit `87043de`. Anarchy's copy drops Taskline's own catalogs for the shell's, its option to rewrite the user's bindings to take over `Super + Shift + T`, and its Switchboard embedding. Upstream is mirrored at `itzNOELdev/omarchy-taskline-fork`.
