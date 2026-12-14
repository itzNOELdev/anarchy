#!/bin/bash
set -euo pipefail

app_bin="$HOME/.local/share/herdr-app/herdr-app"

case "${1:-}" in
detect)
  [[ -f $app_bin ]] || type -P herdr-app >/dev/null 2>&1
  ;;
install)
  if (( EUID == 0 )); then
    echo "Run this command as your desktop user, without sudo." >&2
    exit 1
  fi
  installer=$(mktemp)
  trap 'rm -f "$installer"' EXIT
  curl -fsSL --retry 3 https://releases.herdr.dev/app/install.sh -o "$installer"
  sh "$installer"
  anarchy-theme-set-icons || true
  if [[ ! -f $HOME/.local/state/anarchy/current/theme/herdr-app.json ]]; then
    anarchy-theme-refresh
  fi
  anarchy-refresh-herdr-app
  echo "Opening Herdr..."
  setsid uwsm-app -- "$HOME/.local/bin/herdr-app" >/dev/null 2>&1 &
  echo "Matching Herdr to the current theme..."
  themed=0
  for (( attempt = 0; attempt < 60; attempt++ )); do
    if anarchy-theme-set-herdr-app --activate 2>/dev/null; then
      themed=1
      break
    fi
    sleep 0.5
  done
  if (( themed == 0 )); then
    echo "Herdr didn't answer in time. Pick Anarchy in its theme picker to match your theme."
  fi
  echo ""
  echo "Herdr has been installed. It updates itself."
  ;;
update)
  installer=$(mktemp)
  trap 'rm -f "$installer"' EXIT
  curl -fsSL --retry 3 https://releases.herdr.dev/app/install.sh -o "$installer"
  sh "$installer"
  ;;
remove)
  echo "Removing Herdr..."
  pkill -x herdr-app || true
  rm -rf "$HOME/.local/share/herdr-app"
  rm -f "$HOME/.local/bin/herdr-app" \
    "$HOME/.local/share/applications/herdr-app.desktop" \
    "$HOME/.local/share/icons/hicolor/scalable/apps/herdr-app.svg"
  update-desktop-database "$HOME/.local/share/applications" &>/dev/null || true
  echo ""
  echo "Herdr has been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
