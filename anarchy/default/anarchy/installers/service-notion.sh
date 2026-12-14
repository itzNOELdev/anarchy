#!/bin/bash
set -euo pipefail

app_name="Notion"
desktop_file="$HOME/.local/share/applications/$app_name.desktop"

case "${1:-}" in
detect)
  [[ -f $desktop_file ]]
  ;;
install)
  echo "Installing Notion..."
  anarchy-webapp-install "$app_name" "https://www.notion.so" "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/notion.png"
  setsid uwsm-app -- gtk-launch "$app_name" >/dev/null 2>&1 &
  ;;
remove)
  echo "Removing Notion..."
  if [[ -f $desktop_file ]]; then
    anarchy-webapp-remove "$app_name"
  fi
  ;;
*)
  echo "Usage: $0 <detect|install|remove>" >&2
  exit 1
  ;;
esac
