#!/bin/bash
set -euo pipefail

app_id="com.heroicgameslauncher.hgl"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/_flatpak-common.sh"

case "${1:-}" in
detect)
  flatpak_installed "$app_id"
  ;;
install)
  echo "Installing Heroic Games Launcher..."
  flatpak_install "$app_id"
  setsid uwsm-app -- gtk-launch "$app_id" >/dev/null 2>&1 &
  ;;
update)
  flatpak_update "$app_id"
  ;;
remove)
  echo "Removing Heroic Games Launcher..."
  flatpak_remove "$app_id"
  rm -rf "$HOME/.config/heroic" "$HOME/.config/legendary"
  echo ""
  echo "Heroic has been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
