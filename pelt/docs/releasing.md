# Releasing

Pelt RPMs for Reynard are built by [reynard-linux/packages](https://github.com/reynard-linux/packages) from the `pelt/` folder of `reynard-linux/reynard`.

## Build steps

1. Update the version in `meson.build` and `qml-plugin/CMakeLists.txt`.
2. Commit and push verified changes to `main`.
3. Update `REYNARD_COMMIT` in `pelt/build.sh` in `reynard-linux/packages` and rebuild the RPM.

## Dependencies

The RPM's build installs `meson`, `ninja-build`, `gcc`, `pkgconf-pkg-config`, `wayland-devel`, `wayland-protocols-devel`, `libepoxy-devel`, `systemd-devel`, Mesa's EGL, GL and GLES headers, and `mpv-devel` and `ffmpeg-devel` from negativo17's multimedia repository. At run time the libraries the binaries link are required automatically, and the package adds `socat` for the hooks. Hardware decode needs the GPU's VA-API driver, which the image provides.

To audit the direct set again, read the `DT_NEEDED` entries and map them:

```bash
for b in pelt peltd pelt-render; do readelf -d "$b" | awk '/NEEDED/ {print $NF}'; done | sort -u
```

## Rollback

To correct a bad release, commit a fix and move `REYNARD_COMMIT` in `pelt/build.sh` to it, or bump its `RELEASE` to rebuild the same source.
