# burrow

The [Reynard](https://github.com/reynard-linux/reynard) screensaver: a native Wayland overlay on every display that animates the logo, a picture or text, with [dook](../dook) effects. A key press, click, scroll or mouse movement dismisses it.

## In Reynard

Reynard installs it as the `burrow` package, at `/usr/lib/burrow/burrow`, and starts it through `burrow`, both when the session goes idle and from _System > Screensaver_. It:

- draws the logo in `~/.config/reynard/branding/`, `screensaver.png` or the text in `screensaver.txt`, whichever is newer, falling back to the REYNARD lettering in `assets/logo.png`
- stays off while the `screensaver-off` toggle is set (`reynard toggle screensaver`), or while the session is locked
- maps one layer surface per display under the namespace `org.reynard.screensaver`, which is how Reynard's tools find it
- runs one instance at a time, and on Hyprland hides the cursor while it is up and restores it when it exits
- appears and disappears at once, exiting on input, `SIGTERM`, `SIGINT`, `SIGHUP` or `SIGQUIT`

## Options

```bash
burrow [force] [options]
```

- `force`: start even when the toggle is set or the session is locked
- `--input PATH`: draw this text file or `.png` picture instead of the branding
- `--effect NAME`: pin one effect instead of picking at random; the names are dook's effects (`dook --help`)
- `--include-effects LIST`, `--exclude-effects LIST`: narrow the random pick
- `--seed N`: repeat the same effect and animation
- `--headless --frames N --cols N --rows N`: render without a display, for tests

`--help` lists the rest.

## Build and test

Building needs Rust, `pkg-config` and libxkbcommon. Running it needs a compositor with `wlr-layer-shell`, such as Hyprland, and a monospace font: JetBrains Mono Nerd Font, or the closest monospace font `fc-match` finds.

```bash
make                                  # build/rust/release/burrow
make check                            # the test suite; needs no compositor
make benchmark                        # render benchmark, checked byte-for-byte against a full redraw
make install PREFIX="$HOME/.local"    # as $PREFIX/bin/burrow, outside Reynard's package
```

To release, bump the version in `Cargo.toml`, run `cargo update -p burrow` so `Cargo.lock` agrees, commit both, tag `v<version>`, and publish a GitHub release for the tag that is neither a draft nor a prerelease. [reynard-linux/packages](https://github.com/reynard-linux/packages) builds the RPM for Reynard's images. [LEARNINGS.md](LEARNINGS.md) explains how rendering and presentation work.

## Credits

Written by [Tobi Lütke](https://github.com/tobi). Built on [dook](../dook), [Smithay Client Toolkit](https://github.com/Smithay/client-toolkit) and [fontdue](https://github.com/mooman219/fontdue).

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE).
