# Tether

Tether is Reynard's single-binary Rust (`edition = "2024"`, `#![forbid(unsafe_code)]`) CLI for Wi-Fi, wired Ethernet, captive-portal DNS fallback, and Bluetooth — talking directly to `NetworkManager`, `BlueZ`, `systemd-resolved`, and `systemd` over typed D-Bus (`zbus`) plus kernel `rfkill`, with zero `nmcli`/`bluetoothctl` stdout scraping.

## Subcommands

- `tether wifi ...` — radio power, scanning, listing, connecting (open, OWE, PSK, SAE, WPA-Enterprise PEAP/MSCHAPv2, hidden, `--password-stdin`), disconnecting, forgetting, password lookup, and frequency band pinning.
- `tether ethernet ...` — interface status, carrier/speed/duplex, profiles, connect/disconnect, DHCP, static IPv4, and forget.
- `tether captive-dns <interface> <action>` — NetworkManager dispatcher hook that transiently falls back to DHCP DNS via `org.freedesktop.resolve1` when pinned DNS is blocked behind a captive portal, then restores pinned DNS with backoff.
- `tether bluetooth ...` — adapter power (blocking only `hci*` rfkill switches), service start/stop (never D-Bus-activating `bluetoothd` when stopped), list/scan/info, pair+trust+connect, disconnect, forget, trust/untrust.

## Modules

- `error.rs` — error kinds and exact exit codes (`1` runtime, `2` usage, `143` cancelled).
- `rfkill.rs` — `/sys/class/rfkill` discovery (`hci*`-only Bluetooth filtering) and `/dev/rfkill` event writes.
- `nm.rs` — typed `zbus::blocking` client for `org.freedesktop.NetworkManager`.
- `wifi.rs` — Wi-Fi management, secret validation, AP security detection, rollback on cancel.
- `ethernet.rs` — Ethernet management, sysfs carrier/speed/duplex, strict IPv4/CIDR validation.
- `captive_dns.rs` — UDP DNS probe, `org.freedesktop.resolve1` D-Bus fallback/revert, `flock` recovery loop.
- `bluetooth.rs` — `org.freedesktop.systemd1` service guard + `org.bluez` object manager & device control.
- `main.rs` — CLI router matching all `reynard-network-*` and `reynard-bluetooth` flags and JSON schemas.
