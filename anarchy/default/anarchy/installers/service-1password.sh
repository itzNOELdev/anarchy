#!/bin/bash
set -euo pipefail

app_id="com.onepassword.OnePassword"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/_flatpak-common.sh"

case "${1:-}" in
detect)
  flatpak_installed "$app_id"
  ;;
install)
  echo "Installing 1Password..."
  flatpak_install "$app_id"
  echo "Opening 1Password..."
  setsid uwsm-app -- gtk-launch "$app_id" >/dev/null 2>&1 &
  echo ""
  echo "1Password has been installed."
  ;;
update)
  flatpak_update "$app_id"
  ;;
remove)
  echo "Removing 1Password..."
  flatpak_remove "$app_id"
  rm -rf "$HOME/.config/1Password" "$HOME/.1password" "$HOME/.config/op"
  echo ""
  echo "1Password has been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
