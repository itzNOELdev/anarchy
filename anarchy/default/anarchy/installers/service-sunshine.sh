#!/bin/bash
set -euo pipefail

app_id="dev.lizardbyte.app.Sunshine"
TCP_PORTS=(47984 47989 48010)
UDP_PORTS=(5353 47998 47999 48000 48002 48010)
LAN_SOURCES=("ipv4 10.0.0.0/8" "ipv4 172.16.0.0/12" "ipv4 192.168.0.0/16")
# The addresses Tailscale gives its devices. Some internet providers use the
# first range too, so it opens only where Tailscale runs, which drops theirs.
TAILSCALE_SOURCES=("ipv4 100.64.0.0/10" "ipv6 fd7a:115c:a1e0::/48")
SUNSHINE_ADMIN_APP="Sunshine Admin"
SUNSHINE_ADMIN_URL="https://localhost:47990"
SUNSHINE_ADMIN_ICON="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/sunshine.png"
SUNSHINE_ADMIN_EXEC="anarchy-launch-webapp $SUNSHINE_ADMIN_URL --ignore-certificate-errors"
HYPR_AUTOSTART_FILE="$HOME/.config/hypr/autostart.lua"
HYPR_AUTOSTART_ENTRY='o.launch_on_start("gtk-launch dev.lizardbyte.app.Sunshine")'

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/flatpak-common.sh"

manage_firewall_proto() {
  local action=$1 proto=$2 port source rule
  shift 2
  for port in "$@"; do
    for source in "${SOURCES[@]}"; do
      rule="rule family=\"${source% *}\" source address=\"${source#* }\" port protocol=\"$proto\" port=\"$port\" accept"
      if [[ $action == "open" ]]; then
        sudo firewall-cmd --permanent --query-rich-rule="$rule" >/dev/null 2>&1 ||
          sudo firewall-cmd --permanent --add-rich-rule="$rule" >/dev/null
      else
        sudo firewall-cmd --permanent --remove-rich-rule="$rule" >/dev/null 2>&1 || true
      fi
    done
  done
}

manage_firewall_ports() {
  local action=$1
  SOURCES=("${LAN_SOURCES[@]}")
  if [[ $action == "close" ]] || ip link show tailscale0 >/dev/null 2>&1; then
    SOURCES+=("${TAILSCALE_SOURCES[@]}")
  fi
  type -P firewall-cmd >/dev/null 2>&1 || return 0
  manage_firewall_proto "$action" tcp "${TCP_PORTS[@]}"
  manage_firewall_proto "$action" udp "${UDP_PORTS[@]}"
  sudo firewall-cmd --reload >/dev/null
}

case "${1:-}" in
detect)
  flatpak_installed "$app_id"
  ;;
install)
  echo "Installing Sunshine..."
  flatpak_install "$app_id"
  echo "Opening Sunshine firewall ports..."
  manage_firewall_ports open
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
  manage_firewall_ports close
  echo ""
  echo "Sunshine has been removed and its Anarchy-managed Moonlight streaming ports have been closed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
