#!/bin/bash
set -euo pipefail

app_name="Xbox Cloud Gaming"
desktop_file="$HOME/.local/share/applications/$app_name.desktop"

case "${1:-}" in
detect)
  [[ -f $desktop_file ]]
  ;;
install)
  echo "Installing Xbox Cloud Gaming..."
  anarchy-webapp-install "$app_name" "https://www.xbox.com/en-US/play" "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/xbox.png"
  setsid anarchy-launch-webapp "https://www.xbox.com/en-US/play" >/dev/null 2>&1 &
  ;;
remove)
  echo "Removing Xbox Cloud Gaming..."
  if [[ -f $desktop_file ]]; then
    anarchy-webapp-remove "$app_name"
  fi
  ;;
*)
  echo "Usage: $0 <detect|install|remove>" >&2
  exit 1
  ;;
esac
