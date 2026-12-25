#!/bin/bash
set -euo pipefail

install_dir="$HOME/.local/share/cursor"
appimage="$install_dir/cursor.AppImage"
bin_link="$HOME/.local/bin/cursor"
desktop_file="$HOME/.local/share/applications/cursor.desktop"
download_url="https://api2.cursor.sh/updates/download/golden/linux-x64/cursor/latest"

# A subshell, so its EXIT trap runs while the path it removes is still set.
download_cursor() (
  local tmp
  mkdir -p "$install_dir" "$HOME/.local/bin" "$HOME/.local/share/applications"
  tmp=$(mktemp "$install_dir/.cursor.XXXXXX")
  trap 'rm -f "$tmp"' EXIT
  curl -fsSL --retry 3 -o "$tmp" "$download_url"
  chmod +x "$tmp"
  mv -f "$tmp" "$appimage"
  ln -sf "$appimage" "$bin_link"
  cat >"$desktop_file" <<EOF
[Desktop Entry]
Name=Cursor
Exec=$bin_link --no-sandbox %F
Type=Application
Categories=Development;IDE;
StartupNotify=true
MimeType=text/plain;
EOF
)

case "${1:-}" in
detect)
  [[ -x $appimage ]] || type -P cursor >/dev/null 2>&1
  ;;
install)
  echo "Installing Cursor..."
  download_cursor
  setsid uwsm-app -- "$bin_link" >/dev/null 2>&1 &
  ;;
update)
  echo "Updating Cursor..."
  download_cursor
  ;;
remove)
  echo "Removing Cursor..."
  rm -rf "$install_dir"
  [[ -L $bin_link ]] && rm -f "$bin_link"
  rm -f "$desktop_file"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
