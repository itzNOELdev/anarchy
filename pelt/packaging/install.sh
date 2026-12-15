#!/bin/bash
# pelt install script. Builds with meson, installs to ~/.local, wires Anarchy hooks.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PREFIX="${HOME}/.local"

missing=()
for command in meson ninja gcc pkg-config ffmpeg socat python3 cmake; do
  command -v "$command" >/dev/null 2>&1 || missing+=("$command")
done
if ((${#missing[@]})); then
  printf 'missing: %s\n' "${missing[@]}" >&2
  printf '%s\n' \
    'On Fedora, install the prerequisites with:' \
    '  sudo dnf install meson ninja-build gcc pkgconf-pkg-config wayland-devel wayland-protocols-devel libglvnd-devel libepoxy-devel mpv-devel ffmpeg-devel systemd-devel socat python3 cmake qt6-qtdeclarative-devel' >&2
  exit 1
fi

if ! pkg-config --print-errors --exists wayland-client wayland-egl egl glesv2 gl epoxy \
    'mpv >= 0.35' libavformat libavcodec libavutil libswscale libsystemd Qt6Quick Qt6Test; then
  printf '%s\n' \
    'Install the required libraries (wayland, libglvnd, libepoxy, mpv, ffmpeg, systemd, qt6-qtdeclarative).' >&2
  exit 1
fi

echo "==> build"
meson setup --reconfigure -Dbuildtype=release "${ROOT}/build" "${ROOT}" >/dev/null 2>&1 || \
  meson setup -Dbuildtype=release "${ROOT}/build" "${ROOT}"
ninja -C "${ROOT}/build"
meson test -C "${ROOT}/build"
cmake -S "${ROOT}/qml-plugin" -B "${ROOT}/build-qml" \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="${PREFIX}" -DCMAKE_INSTALL_LIBDIR=lib \
  -DBUILD_TESTING=ON
cmake --build "${ROOT}/build-qml"
ctest --test-dir "${ROOT}/build-qml" --output-on-failure
cmake --install "${ROOT}/build-qml"

echo "==> install binaries to ${PREFIX}/bin"
install_binary() {
  local source="$1" name="$2"
  install -Dm755 "$source" "${PREFIX}/bin/${name}.new.$$"
  mv -f "${PREFIX}/bin/${name}.new.$$" "${PREFIX}/bin/${name}"
}
install_binary "${ROOT}/build/src/cli/pelt" pelt
install_binary "${ROOT}/build/src/daemon/peltd" peltd
install_binary "${ROOT}/build/src/render/pelt-render" pelt-render
install -Dm755 "${ROOT}/hooks/pelt-idle" "${PREFIX}/bin/pelt-idle"

echo "==> install config"
if [[ ! -f "${HOME}/.config/pelt/config.toml" ]]; then
  install -Dm644 "${ROOT}/config/config.toml" "${HOME}/.config/pelt/config.toml"
else
  echo "    keep existing ~/.config/pelt/config.toml"
fi

echo "==> install systemd unit"
# The shipped unit runs the packaged daemon; this user unit, which overrides
# it, runs the one just built.
mkdir -p "${HOME}/.config/systemd/user"
sed "s|/usr/bin/peltd|${PREFIX}/bin/peltd|" "${ROOT}/systemd/peltd.service" \
  > "${HOME}/.config/systemd/user/peltd.service"
systemctl --user daemon-reload

echo "==> install theme-set hook"
if command -v anarchy >/dev/null 2>&1; then
  anarchy hook install theme-set "${ROOT}/hooks/theme-set.d/10-pelt-sync" || true
else
  echo "    anarchy CLI not found, skip hook install"
fi

echo "==> shell background plugin is managed by peltd at runtime"

echo "==> enable and (re)start peltd.service"
systemctl --user enable peltd.service
systemctl --user restart peltd.service

echo "QML consumers need ${PREFIX}/lib/qt6/qml in their QML_IMPORT_PATH."
echo "done. run: pelt status"
