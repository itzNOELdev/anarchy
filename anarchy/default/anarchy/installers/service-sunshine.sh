#!/bin/bash
set -euo pipefail

app_id="dev.lizardbyte.app.Sunshine"
SUNSHINE_ADMIN_APP="Sunshine Admin"
SUNSHINE_ADMIN_URL="https://localhost:47990"
SUNSHINE_ADMIN_ICON="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/sunshine.png"
SUNSHINE_ADMIN_EXEC="anarchy-launch-webapp $SUNSHINE_ADMIN_URL --ignore-certificate-errors"
HYPR_AUTOSTART_FILE="$HOME/.config/hypr/autostart.lua"
HYPR_AUTOSTART_ENTRY='o.launch_on_start("gtk-launch dev.lizardbyte.app.Sunshine")'

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/flatpak-common.sh"

case "${1:-}" in
detect)
  flatpak_installed "$app_id"
  ;;
install)
  echo "Installing Sunshine..."
  flatpak_install "$app_id"
  echo "Opening Sunshine firewall ports..."
  anarchy-software-root open-sunshine-ports
  echo "Installing Sunshine admin web app..."
  anarchy-webapp-install "$SUNSHINE_ADMIN_APP" "$SUNSHINE_ADMIN_URL" "$SUNSHINE_ADMIN_ICON" "$SUNSHINE_ADMIN_EXEC"
  mkdir -p "$(dirname "$HYPR_AUTOSTART_FILE")"
  touch "$HYPR_AUTOSTART_FILE"
  if ! grep -Fxq "$HYPR_AUTOSTART_ENTRY" "$HYPR_AUTOSTART_FILE"; then
    printf '\n%s\n' "$HYPR_AUTOSTART_ENTRY" >>"$HYPR_AUTOSTART_FILE"
  fi
  setsid uwsm-app -- gtk-launch "$app_id" >/dev/null 2>&1 &
  setsid $SUNSHINE_ADMIN_EXEC >/dev/null 2>&1 &
  echo ""
  echo "Sunshine has been installed and its Moonlight streaming ports are open for private LANs and Tailscale."
  ;;
update)
  flatpak_update "$app_id"
  ;;
remove)
  echo "Removing Sunshine..."
  # First, so closing the password prompt leaves Sunshine as it was.
  anarchy-software-root close-sunshine-ports
  pkill -x sunshine 2>/dev/null || true
  flatpak_remove "$app_id"
  anarchy-webapp-remove "$SUNSHINE_ADMIN_APP" 2>/dev/null || true
  if [[ -f $HYPR_AUTOSTART_FILE ]]; then
    sed --follow-symlinks -i "\|^$HYPR_AUTOSTART_ENTRY$|d" "$HYPR_AUTOSTART_FILE"
    sed --follow-symlinks -i '\|^o\.launch_on_start("sunshine")$|d' "$HYPR_AUTOSTART_FILE"
  fi
  echo ""
  echo "Sunshine has been removed and its Anarchy-managed Moonlight streaming ports have been closed."
  ;;
data)
  echo "$HOME/.var/app/$app_id"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove|data>" >&2
  exit 1
  ;;
esac
