#!/bin/bash
set -euo pipefail

APP_DIR="$HOME/.local/share/lm-studio"
APPIMAGE="$APP_DIR/LM-Studio.AppImage"
DESKTOP_FILE="$HOME/.local/share/applications/lm-studio.desktop"
DOWNLOAD_URL="https://lmstudio.ai/download/latest/linux/x64"

install_appimage() {
  local work download
  work=$(mktemp -d)
  download="$APP_DIR/.LM-Studio.AppImage.download"
  trap 'rm -rf "$work" "$download"' RETURN

  echo "Downloading LM Studio..."
  mkdir -p "$APP_DIR"
  curl -fL --retry 3 --progress-bar "$DOWNLOAD_URL" -o "$download"
  chmod 755 "$download"

  mv -f "$download" "$APPIMAGE"
  mkdir -p "$(dirname "$DESKTOP_FILE")"
  cat >"$DESKTOP_FILE" <<EOF
[Desktop Entry]
Name=LM Studio
Comment=Discover, download, and run local LLMs
Exec="$APPIMAGE" %U
Icon=lm-studio
TryExec=$APPIMAGE
Terminal=false
Type=Application
Categories=Development;Utility;
EOF
  update-desktop-database "$HOME/.local/share/applications" &>/dev/null || true
}

case "${1:-}" in
detect)
  [[ -f $APPIMAGE ]] || type -P lmstudio >/dev/null 2>&1
  ;;
install)
  install_appimage
  setsid uwsm-app -- "$APPIMAGE" >/dev/null 2>&1 &
  ;;
update)
  install_appimage
  ;;
remove)
  echo "Removing LM Studio..."
  pkill -f "$APPIMAGE" 2>/dev/null || true

  rm -rf "$APP_DIR"
  rm -f "$DESKTOP_FILE"
  update-desktop-database "$HOME/.local/share/applications" &>/dev/null || true
  echo "LM Studio has been removed."
  ;;
data)
  # LM Studio's home, which has the models, can be moved, and the pointer is the
  # only record of where it went.
  if [[ -f $HOME/.lmstudio-home-pointer ]]; then
    lmstudio_home=""
    read -r lmstudio_home <"$HOME/.lmstudio-home-pointer" || true
    printf '%s\n' "$lmstudio_home"
  fi
  printf '%s\n' "$HOME/.lmstudio" "$HOME/.lmstudio-home-pointer" "$HOME/.config/LM Studio" "$HOME/.config/LM-Studio"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove|data>" >&2
  exit 1
  ;;
esac
