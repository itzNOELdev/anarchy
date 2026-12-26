#!/bin/bash
set -euo pipefail

app_id="com.valvesoftware.Steam"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/flatpak-common.sh"

case "${1:-}" in
detect)
  flatpak_installed "$app_id"
  ;;
install)
  echo "Installing Steam..."
  flatpak_install "$app_id"
  echo ""
  echo "Steam will start automatically now. This might take a while..."
  setsid uwsm-app -- gtk-launch "$app_id" >/dev/null 2>&1 &
  ;;
update)
  flatpak_update "$app_id"
  ;;
remove)
  echo "Removing Steam..."
  uid=$(id -u)
  steam_procs='steam|steamwebhelper'
  if pgrep -u "$uid" -x "$steam_procs" >/dev/null; then
    pkill -u "$uid" -x "$steam_procs" || true
    for ((i = 0; i < 50; i++)); do
      pgrep -u "$uid" -x "$steam_procs" >/dev/null || break
      sleep 0.2
    done
    if pgrep -u "$uid" -x "$steam_procs" >/dev/null; then
      pkill -KILL -u "$uid" -x "$steam_procs" || true
    fi
  fi
  flatpak_remove "$app_id"
  echo ""
  echo "Steam has been removed."
  ;;
data)
  steam_dirs=(
    "$HOME/.steam" "$HOME/.local/share/Steam" "$HOME/.config/steam"
    "$HOME/.cache/steam" "$HOME/.var/app/$app_id"
  )
  [[ ${XDG_DATA_HOME:-} == /* ]] && steam_dirs+=("$XDG_DATA_HOME/Steam")
  [[ ${XDG_CONFIG_HOME:-} == /* ]] && steam_dirs+=("$XDG_CONFIG_HOME/steam")
  [[ ${XDG_CACHE_HOME:-} == /* ]] && steam_dirs+=("$XDG_CACHE_HOME/steam")
  printf '%s\n' "${steam_dirs[@]}"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove|data>" >&2
  exit 1
  ;;
esac
