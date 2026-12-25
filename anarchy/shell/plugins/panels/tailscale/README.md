# Tailscale Anarchy Widget

Native Anarchy bar widget for Tailscale.

## Features

- Shows Tailscale connection state in the bar
- Left click opens a keyboard-friendly panel
- Right click toggles Tailscale on/off
- Add, rename, and switch between Tailscale connections
- Browse machines from `tailscale status --json`
- Copy a machine's Tailscale IP, host name, or DNS name
- Send files to a machine with Taildrop, when the tailnet allows file sharing
- Open a terminal connected over SSH to any machine

## Keyboard shortcuts

Inside the panel:

- `j` / `k` or arrows: move cursor
- `enter` / `space`: activate current row
- `c`: copy selected peer IP
- `n`: copy selected peer name
- `d`: copy selected peer DNS name
- `s`: send files to selected peer
- `o`: open SSH terminal to selected peer
- `a`: add a Tailscale account
- `t`: toggle Tailscale
- `r`: refresh status
- `esc`: close

## Requirements

- `tailscale` CLI on `PATH`
- `wl-copy` for clipboard copy actions
- Taildrop enabled for the tailnet, to send files

## Receiving files

Incoming Taildrop files are saved to `~/Downloads` by the `anarchy-tailscale-receive` service, which announces each one with a notification: an image preview when the file is an image, the send glyph otherwise. Click the notification to open the file. The Tailscale service install enables it; `anarchy tailscale receive` runs the same loop by hand.

## Icon

Renders the Tailscale mark natively as a theme-colored 3×3 dot grid, matching the official SVG silhouette while avoiding tiny-SVG rendering quirks in the bar.

## Add to the bar

This widget ships as first-party plugin `anarchy.tailscale`. Add it with `anarchy plugin enable anarchy.tailscale`, then place it with `anarchy bar move anarchy.tailscale` if desired.
