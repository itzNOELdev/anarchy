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

  # LM Studio's home is relocatable and the pointer is the only record of where
  # the models went, so it has to be read before it is deleted with everything else.
  lmstudio_home=""
  if [[ -f $HOME/.lmstudio-home-pointer ]]; then
    read -r lmstudio_home <"$HOME/.lmstudio-home-pointer" || true
  fi

  rm -rf \
    "$APP_DIR" \
    "$HOME/.config/LM Studio" \
    "$HOME/.config/LM-Studio" \
    "$HOME/.lmstudio" \
    "$HOME/.lmstudio-home-pointer"
  rm -f "$DESKTOP_FILE"
  update-desktop-database "$HOME/.local/share/applications" &>/dev/null || true

  if [[ -n $lmstudio_home && $lmstudio_home == /* && -d $lmstudio_home ]] &&
    [[ $lmstudio_home != "/" && $lmstudio_home != "$HOME" ]]; then
    rm -rf "$lmstudio_home"
  fi

  echo ""
  echo "LM Studio and its models have been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
