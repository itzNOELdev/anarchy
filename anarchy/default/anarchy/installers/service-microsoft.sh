#!/bin/bash
set -euo pipefail

ICONS="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png"
apps=(
  "Microsoft Outlook|https://outlook.office.com/mail/|microsoft-outlook.png"
  "Microsoft Word|https://word.cloud.microsoft/|microsoft-word.png"
  "Microsoft Excel|https://excel.cloud.microsoft/|microsoft-excel.png"
  "Microsoft PowerPoint|https://powerpoint.cloud.microsoft/|microsoft-powerpoint.png"
  "Microsoft Teams|https://teams.cloud.microsoft/|microsoft-teams.png"
  "Microsoft OneDrive|https://www.office.com/launch/onedrive|microsoft-onedrive.png"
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
    anarchy-webapp-install "$name" "$url" "$ICONS/$icon"
  done
  echo ""
  echo "You can now find Microsoft Outlook, Word, Excel, PowerPoint, Teams, and OneDrive using the app launcher (SUPER + SPACE)"
  ;;
remove)
  for entry in "${apps[@]}"; do
    name=${entry%%|*}
    if [[ -f "$HOME/.local/share/applications/$name.desktop" ]]; then
      anarchy-webapp-remove "$name"
    fi
  done
  echo ""
  echo "Microsoft Outlook, Word, Excel, PowerPoint, Teams, and OneDrive have been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|remove>" >&2
  exit 1
  ;;
esac
