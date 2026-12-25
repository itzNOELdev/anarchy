#!/bin/bash
set -euo pipefail

app_name="Muse"
desktop_file="$HOME/.local/share/applications/$app_name.desktop"

case "${1:-}" in
detect)
  [[ -f $desktop_file ]]
  ;;
install)
  echo "Installing Muse..."
  anarchy-webapp-install "$app_name" "https://muse.ai" ""
  setsid uwsm-app -- gtk-launch "$app_name" >/dev/null 2>&1 &
  ;;
remove)
  echo "Removing Muse..."
  if [[ -f $desktop_file ]]; then
    anarchy-webapp-remove "$app_name"
  fi
  ;;
*)
  echo "Usage: $0 <detect|install|remove>" >&2
  exit 1
  ;;
esac
