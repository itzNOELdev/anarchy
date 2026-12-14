#!/bin/bash
set -euo pipefail

app_id="dev.lizardbyte.app.Sunshine"
TCP_PORTS=(47984 47989 48010)
UDP_PORTS=(5353 47998 47999 48000 48002 48010)
PRIVATE_CIDRS=(10.0.0.0/8 172.16.0.0/12 192.168.0.0/16)
UFW_COMMENT="anarchy-sunshine"
SUNSHINE_ADMIN_APP="Sunshine Admin"
SUNSHINE_ADMIN_URL="https://localhost:47990"
SUNSHINE_ADMIN_ICON="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/sunshine.png"
SUNSHINE_ADMIN_EXEC="anarchy-launch-webapp $SUNSHINE_ADMIN_URL --ignore-certificate-errors"
HYPR_AUTOSTART_FILE="$HOME/.config/hypr/autostart.lua"
HYPR_AUTOSTART_ENTRY='o.launch_on_start("gtk-launch dev.lizardbyte.app.Sunshine")'

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/_flatpak-common.sh"

manage_ufw_proto() {
  local action=$1 proto=$2 port cidr
  shift 2
  for port in "$@"; do
    for cidr in "${PRIVATE_CIDRS[@]}"; do
      if [[ $action == "open" ]]; then
        sudo ufw allow in proto "$proto" from "$cidr" to any port "$port" comment "$UFW_COMMENT" >/dev/null
      else
        sudo ufw --force delete allow in proto "$proto" from "$cidr" to any port "$port" >/dev/null 2>&1 || true
      fi
    done
    if [[ $action == "open" ]] && ip link show tailscale0 >/dev/null 2>&1; then
      sudo ufw allow in on tailscale0 to any port "$port" proto "$proto" comment "$UFW_COMMENT" >/dev/null
    elif [[ $action == "close" ]]; then
      sudo ufw --force delete allow in on tailscale0 to any port "$port" proto "$proto" >/dev/null 2>&1 || true
    fi
  done
}

manage_ufw_ports() {
  local action=$1
  type -P ufw >/dev/null 2>&1 || return 0
  manage_ufw_proto "$action" tcp "${TCP_PORTS[@]}"
  manage_ufw_proto "$action" udp "${UDP_PORTS[@]}"
  sudo ufw reload
}

case "${1:-}" in
detect)
  flatpak_installed "$app_id"
  ;;
install)
  echo "Installing Sunshine..."
  flatpak_install "$app_id"
  echo "Opening Sunshine firewall ports..."
  manage_ufw_ports open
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
  pkill -x sunshine 2>/dev/null || true
  flatpak_remove "$app_id"
  anarchy-webapp-remove "$SUNSHINE_ADMIN_APP" 2>/dev/null || true
  if [[ -f $HYPR_AUTOSTART_FILE ]]; then
    sed --follow-symlinks -i "\|^$HYPR_AUTOSTART_ENTRY$|d" "$HYPR_AUTOSTART_FILE"
    sed --follow-symlinks -i '\|^o\.launch_on_start("sunshine")$|d' "$HYPR_AUTOSTART_FILE"
  fi
  manage_ufw_ports close
  echo ""
  echo "Sunshine has been removed and its Anarchy-managed Moonlight streaming ports have been closed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
