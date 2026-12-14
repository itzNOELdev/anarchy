#!/bin/bash
set -euo pipefail

app_id="com.dropbox.Client"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/_flatpak-common.sh"

case "${1:-}" in
detect)
  flatpak_installed "$app_id"
  ;;
install)
  echo "Installing Dropbox..."
  flatpak_install "$app_id"
  echo "Adding Dropbox to the bar..."
  anarchy-plugin-enable anarchy.dropbox
  echo "Starting Dropbox..."
  setsid uwsm-app -- gtk-launch "$app_id" >/dev/null 2>&1 &
  echo "See Dropbox icon behind  hover tray in top right and right-click for setup."
  ;;
update)
  flatpak_update "$app_id"
  ;;
remove)
  echo "Removing Dropbox..."
  anarchy-plugin-disable anarchy.dropbox || true
  flatpak_remove "$app_id"
  echo ""
  echo "Dropbox has been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
