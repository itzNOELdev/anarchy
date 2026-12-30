# Hob

A control center in one panel, for people who would rather have one icon than six: Wi-Fi and network details, Bluetooth, sound, display and night light, system usage, and quick actions. It is not on the bar by default; add it from the bar settings next to, or instead of, the separate panels.

## Features

- Tiles for Wi-Fi, Bluetooth, Do Not Disturb, night light and stay awake, with sub-pages for each connection
- Sound: output and input devices, per-app volume, a live microphone meter, and the hardware switches of USB audio interfaces that have them
- Display: brightness, resolution, refresh rate, scale and text size per monitor, night light warmth, and HDR
- Network: live ping, rates and addresses, Wi-Fi band, DNS provider (through `anarchy-dns`), a Wi-Fi QR code and a speed test (through the shell's own panels)
- System: CPU, GPU, memory, disk and network usage with graphs, and the busiest apps, which can be ended
- Quick actions: screenshot, screen recording, the appearance menu, and lock
- Rearrange or hide its sections and tiles from its Customize page (right-click the bar icon); the layout is kept in `~/.local/state/anarchy/settings/hob.json`

Nothing runs while the panel is closed: its helpers start when it opens and stop when it closes.

## Keys

Inside the panel, `w`, `b`, `s`, `d` and `a` open its Wi-Fi, Bluetooth, system, display and sound pages, `n` toggles night light, `m` mutes the output, `,` opens Customize, `Alt + Left` / `Alt + Right` (or a mouse's back and forward buttons) move through the pages you visited, and `Esc` closes. Scripts can open it with `anarchy-shell anarchy.hob open`.

## Origin

Hob is adapted from [Omarchy Control Center](https://github.com/Trikooo/omarchy-control-center) 2.1.0 by Trikooo, itself started from culcat/ControlCenter, under the MIT license kept here as upstream ships it (`LICENSE`); Anarchy's changes are under its own GPL-3.0, at upstream commit `6c2a1bc`. Anarchy's copy leaves out the built-in LocalSend receiver (Anarchy ships the LocalSend app, which uses the same port) and the language setting, takes its strings from the shell catalog, drives night light through the shell's night light service, and starts nothing while closed. Upstream is mirrored at `itzNOELdev/omarchy-control-center-fork`.
