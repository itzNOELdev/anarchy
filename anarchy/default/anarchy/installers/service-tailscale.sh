#!/bin/bash
set -euo pipefail

case "${1:-}" in
detect)
  type -P tailscale >/dev/null 2>&1 && systemctl is-enabled --quiet tailscaled.service 2>/dev/null
  ;;
install)
  echo -e "\nStarting Tailscale..."
  sudo systemctl enable --now tailscaled.service
  sudo tailscale up --accept-routes

  echo -e "\nAllowing $USER to manage Tailscale..."
  sudo tailscale set --operator="$USER"

  echo -e "\nReceiving Taildrop files in $HOME/Downloads..."
  systemctl --user enable --now anarchy-tailscale-receive.service

  echo -e "\nAdding Tailscale to the bar..."
  anarchy-plugin-enable anarchy.tailscale

  anarchy-webapp-install "Tailscale" "https://login.tailscale.com/admin/machines" https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/tailscale-light.png
  ;;
remove)
  echo "Removing Tailscale..."
  tailscale down 2>/dev/null || true
  systemctl --user disable --now anarchy-tailscale-receive.service 2>/dev/null || true
  sudo systemctl disable --now tailscaled.service 2>/dev/null || true
  anarchy-plugin-disable anarchy.tailscale || true
  anarchy-webapp-remove "Tailscale" 2>/dev/null || true
  echo ""
  echo "Tailscale has been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|remove>" >&2
  exit 1
  ;;
esac
