# Backstage

The helper behind Backstage, the part of the Anarchy desktop that decides what every app may use. Apps nobody looks at are slowed down or paused, and are back the moment they are looked at. Any app can have cores and limits of its own.

How it is meant to work is in [its spec](../docs/superpowers/specs/2026-12-30-backstage-design.md). The pausing follows [`itscallssh/omarchy-nap`](https://github.com/itscallssh/omarchy-nap) (MIT), whose ideas on what must stay awake, and on never leaving an app frozen, it takes over.

## Building

```bash
cargo build --release
cargo test
```

`BACKSTAGE_SEEDS=20 cargo test` tries twenty times as many random sessions and random files. On real windows, in a hidden desktop, `anarchy/test/shell.d/backstage-live-test.sh` opens, hides, limits and closes apps at random and kills the helper at any moment, after which nothing may still be held: `BACKSTAGE_HELPER=$PWD/target/release/backstage BACKSTAGE_ROUNDS=200 BACKSTAGE_SEED=7` runs a long one of a build of your own.

It needs no libraries to build. Running, it loads `libsystemd`, and asks Hyprland, `pactl`, `pw-dump` and `ss` what is going on.

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE).
