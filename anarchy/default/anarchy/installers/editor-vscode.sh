#!/bin/bash
set -euo pipefail

app_id="com.visualstudio.code"

flatpak_installed() {
  type -P flatpak >/dev/null 2>&1 || return 1
  flatpak info --user "$app_id" >/dev/null 2>&1 || flatpak info --system "$app_id" >/dev/null 2>&1
}

case "${1:-}" in
detect)
  flatpak_installed
  ;;
install)
  echo "Installing VSCode..."
  type -P flatpak >/dev/null 2>&1 || { echo "flatpak is unavailable" >&2; exit 3; }
  flatpak install --user -y flathub "$app_id"
  mkdir -p "$HOME/.vscode" "$HOME/.config/Code/User"
  cat >"$HOME/.vscode/argv.json" <<'EOF'
{
  "password-store": "gnome-libsecret"
}
EOF
  anarchy-theme-set-vscode || true
  setsid uwsm-app -- gtk-launch "$app_id" >/dev/null 2>&1 &
  ;;
update)
  type -P flatpak >/dev/null 2>&1 || exit 3
  flatpak update --user -y "$app_id"
  ;;
remove)
  type -P flatpak >/dev/null 2>&1 || exit 3
  flatpak uninstall --user -y "$app_id"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
