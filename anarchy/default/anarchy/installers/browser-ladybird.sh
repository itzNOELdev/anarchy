#!/bin/bash
set -euo pipefail

app_id="org.ladybird.Ladybird"
ref_url="https://flatpak.ladybird.org/ladybird.flatpakref"

flatpak_installed() {
  type -P flatpak >/dev/null 2>&1 || return 1
  flatpak info --user "$app_id" >/dev/null 2>&1 || flatpak info --system "$app_id" >/dev/null 2>&1
}

case "${1:-}" in
detect)
  flatpak_installed
  ;;
install)
  echo "Installing Ladybird..."
  type -P flatpak >/dev/null 2>&1 || { echo "flatpak is unavailable" >&2; exit 3; }
  flatpak install --user -y "$ref_url"
  ;;
update)
  type -P flatpak >/dev/null 2>&1 || exit 3
  flatpak update --user -y "$app_id"
  ;;
remove)
  echo "Removing Ladybird..."
  type -P flatpak >/dev/null 2>&1 || exit 3
  flatpak uninstall --user -y "$app_id"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
