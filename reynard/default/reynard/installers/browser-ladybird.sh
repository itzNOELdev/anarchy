#!/bin/bash
set -euo pipefail

app_id="org.ladybird.Ladybird"
ref_url="https://flatpak.ladybird.org/ladybird.flatpakref"

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/flatpak-common.sh"

case "${1:-}" in
detect)
  flatpak_installed "$app_id"
  ;;
install)
  echo "Installing Ladybird..."
  type -P flatpak >/dev/null 2>&1 || { echo "flatpak is unavailable" >&2; exit 3; }
  flatpak install "--$(flatpak_new_scope)" -y "$ref_url"
  ;;
update)
  flatpak_update "$app_id"
  ;;
remove)
  echo "Removing Ladybird..."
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
