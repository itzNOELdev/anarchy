#!/bin/bash
set -euo pipefail

# Yazi through mise, set up the Reynard way: shipped config, the current
# theme symlinked as its theme, and a per-user launcher entry so folders
# can open in Yazi from mimeapps. Stash stays the shipped default; this
# is the alternative the file-manager default switches to.

desktop_file="${XDG_DATA_HOME:-$HOME/.local/share}/applications/reynard-yazi.desktop"
config_dir="$HOME/.config/yazi"

require_mise() {
  type -P mise >/dev/null 2>&1 || {
    echo "mise is required to install Yazi but is not on PATH. It ships in the Reynard base image; reinstall the image or install mise from https://mise.jdx.dev first." >&2
    return 3
  }
}

mise_installed() {
  [[ -n $(mise ls --installed yazi 2>/dev/null) ]]
}

setup_config() {
  reynard-refresh-config yazi/yazi.toml
  mkdir -p "$config_dir"
  if [[ -e $HOME/.local/state/reynard/current/theme/yazi.toml ]]; then
    ln -sf "$HOME/.local/state/reynard/current/theme/yazi.toml" "$config_dir/theme.toml"
  fi
}

write_desktop() {
  mkdir -p "$(dirname "$desktop_file")"
  cat >"$desktop_file" <<'EOF'
[Desktop Entry]
Name=Yazi
Comment=Browse files in Yazi
Exec=reynard-launch-tui --app-id=org.reynard.yazi yazi %f
Icon=yazi
Terminal=false
Type=Application
Categories=Utility;
MimeType=inode/directory;
EOF
  if type -P update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$(dirname "$desktop_file")" >/dev/null 2>&1 || true
  fi
}

case "${1:-}" in
detect)
  require_mise || exit $?
  mise_installed
  ;;
install)
  echo "Installing Yazi..."
  require_mise || exit $?
  mise use --global yazi@latest
  setup_config
  write_desktop
  echo "Yazi is installed. Make it the default file manager with 'reynard default file-manager yazi'."
  ;;
update)
  require_mise || exit $?
  mise upgrade yazi
  setup_config
  write_desktop
  ;;
remove)
  echo "Removing Yazi..."
  # The shipped default takes over before Yazi goes, so folders keep opening.
  if [[ $(reynard-default-file-manager 2>/dev/null) == "yazi" ]]; then
    reynard-default-file-manager stash || true
  fi
  rm -f "$desktop_file"
  if type -P update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$(dirname "$desktop_file")" >/dev/null 2>&1 || true
  fi
  if type -P mise >/dev/null 2>&1; then
    mise uninstall yazi --all >/dev/null 2>&1 || true
    mise rm -g yazi >/dev/null 2>&1 || true
  fi
  echo ""
  echo "Yazi has been removed. Your config in ~/.config/yazi is kept."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
