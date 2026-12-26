#!/bin/bash
set -euo pipefail

app_id="net.lutris.Lutris"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/flatpak-common.sh"

case "${1:-}" in
detect)
  [[ -d $HOME/Games/battlenet ]] || flatpak_installed "$app_id"
  ;;
install)
  echo "Installing Battle.net via Lutris..."
  flatpak_install "$app_id"
  anarchy-software-note "Install Battle.net from the Battle.net runner inside Lutris."
  setsid uwsm-app -- gtk-launch "$app_id" >/dev/null 2>&1 &
  ;;
update)
  flatpak_update "$app_id"
  ;;
remove)
  echo "Removing Battle.net and Lutris..."
  prefix="$HOME/Games/battlenet"
  pkill -f "$prefix" 2>/dev/null || true
  rm -rf "$prefix" "$HOME/.cache/anarchy/Battle.net-Setup.exe"
  rm -f "$HOME/.local/share/applications/battlenet.desktop"
  update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
  flatpak_remove "$app_id" || true
  ;;
data)
  echo "$HOME/.var/app/$app_id"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove|data>" >&2
  exit 1
  ;;
esac
