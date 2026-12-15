# Releasing

Pelt RPMs for Anarchy are built by [ferret-linux/packages](https://github.com/ferret-linux/packages) from the `pelt/` folder of `itzNOELdev/anarchy`.

## Build steps

1. Update the version in `meson.build` and `qml-plugin/CMakeLists.txt`.
2. Commit and push verified changes to `main`.
3. Update `ANARCHY_COMMIT` in `pelt/build.sh` in `ferret-linux/packages` and rebuild the RPM.

To run the flow without a tag, dispatch it with the version:

```bash
gh workflow run release.yml -f version=X.Y.Z
```

The workflow creates the tag at the current `main` commit. Both paths require that the version matches `meson.build`.

## Dependencies

OPR's PKGBUILD declares three dependency groups:

- `depends` contains `mpv`, `ffmpeg`, `wayland`, `libglvnd`, `libepoxy`, `systemd-libs`, `socat`, and `qt6-declarative`. `mpv` supplies Mesa and the VAAPI libraries as dependencies.
- `makedepends` contains `meson`, `ninja`, `gcc`, `pkgconf`, `wayland-protocols`, and `cmake`.
- `checkdepends` is `python`, used by the daemon test.
- `optdepends` names the VAAPI drivers for hardware decode: `intel-media-driver` on Intel and `libva-mesa-driver` on AMD.

To audit the direct set again, read the `DT_NEEDED` entries and map them:

```bash
for b in pelt peltd pelt-render; do readelf -d "$b" | awk '/NEEDED/ {print $NF}'; done | sort -u
```

## Rollback

To correct a bad release, publish a new version or update OPR's package with a new `pkgrel`.
