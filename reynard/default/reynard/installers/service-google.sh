#!/bin/bash
set -euo pipefail

ICONS="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png"
apps=(
  "Gmail|https://mail.google.com/|gmail.png"
  "Google Calendar|https://calendar.google.com/|google-calendar.png"
  "Google Contacts|https://contacts.google.com/|google-contacts.png"
  "Google Docs|https://docs.google.com/document/|google-docs.png"
  "Google Drive|https://drive.google.com/|google-drive.png"
  "Google Meet|https://meet.google.com/|google-meet.png"
  "Google Messages|https://messages.google.com/web/conversations|google-messages.png"
  "Google Photos|https://photos.google.com/|google-photos.png"
  "Google Sheets|https://docs.google.com/spreadsheets/|google-sheets.png"
  "Google Slides|https://docs.google.com/presentation/|google-slides.png"
)

case "${1:-}" in
detect)
  for entry in "${apps[@]}"; do
    name=${entry%%|*}
    [[ -f "$HOME/.local/share/applications/$name.desktop" ]] || exit 1
  done
  ;;
install)
  for entry in "${apps[@]}"; do
    IFS='|' read -r name url icon <<<"$entry"
    echo "Installing $name..."
    reynard-webapp-install "$name" "$url" "$ICONS/$icon"
  done
  # Searching for Google finds it too.
  echo "Keywords=Google;" >>"$HOME/.local/share/applications/Gmail.desktop"
  reynard-software-note "Gmail and Google Calendar, Contacts, Docs, Drive, Meet, Messages, Photos, Sheets, and Slides are in the app launcher"
  ;;
remove)
  for entry in "${apps[@]}"; do
    name=${entry%%|*}
    if [[ -f "$HOME/.local/share/applications/$name.desktop" ]]; then
      reynard-webapp-remove "$name"
    fi
  done
  echo ""
  echo "Gmail and Google Calendar, Contacts, Docs, Drive, Meet, Messages, Photos, Sheets, and Slides have been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|remove>" >&2
  exit 1
  ;;
esac
