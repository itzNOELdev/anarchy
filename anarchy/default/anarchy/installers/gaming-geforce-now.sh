#!/bin/bash
set -euo pipefail

app_id="com.nvidia.geforcenow"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/flatpak-common.sh"

case "${1:-}" in
detect)
  flatpak_installed "$app_id"
  ;;
install)
  echo "Installing GeForce NOW..."
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  installer="$work/GeForceNOWSetup.bin"
  curl -fsSL --retry 3 https://international.download.nvidia.com/GFNLinux/GeForceNOWSetup.bin -o "$installer"
  chmod +x "$installer"
  "$installer"
  setsid anarchy-launch-browser >/dev/null 2>&1 &
  ;;
update)
  flatpak_update "$app_id"
  ;;
remove)
  echo "Removing GeForce NOW..."
  flatpak_remove "$app_id"
  ;;
data)
  echo "$HOME/.var/app/$app_id"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove|data>" >&2
  exit 1
  ;;
esac
