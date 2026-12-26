#!/bin/bash
set -euo pipefail

app_id="com.dropbox.Client"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/flatpak-common.sh"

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
  # Stays in the foreground, and opens the sign-in page itself.
  setsid uwsm-app -- flatpak run "$app_id" start >/dev/null 2>&1 &
  anarchy-software-note "Click the Dropbox icon in the bar to set it up"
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
data)
  echo "$HOME/.var/app/$app_id"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove|data>" >&2
  exit 1
  ;;
esac
