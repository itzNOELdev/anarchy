# Backstage

The helper behind Backstage, the part of the Anarchy desktop that decides what every app may use. Apps nobody looks at are slowed down or paused, and are back the moment they are looked at. Any app can have cores and limits of its own.

How it is meant to work is in [its spec](../docs/superpowers/specs/2026-12-30-backstage-design.md). The pausing follows [`itscallssh/omarchy-nap`](https://github.com/itscallssh/omarchy-nap) (MIT), whose ideas on what must stay awake, and on never leaving an app frozen, it takes over.

## Building

```bash
cargo build --release
cargo test
```

It needs no libraries to build. Running, it loads `libsystemd`, and asks Hyprland, `pactl`, `pw-dump` and `ss` what is going on.
