#!/bin/bash
set -euo pipefail

# Shared helper sourced by multi-tool mise installers (`dev-zig.sh`, `dev-scala.sh`, `dev-elixir.sh`).
# Callers set: DEV_NAME, DEV_DETECT_TOOL, DEV_TOOLS (space-separated Mise refs to install),
# DEV_REMOVE_TOOLS (space-separated tool keys to uninstall), and optional post_install().

mise_data_dir=${XDG_DATA_HOME:-$HOME/.local/share}/mise/installs

case "${1:-}" in
detect)
  [[ -d $mise_data_dir/$DEV_DETECT_TOOL ]]
  ;;
install)
  echo "Installing $DEV_NAME..."
  for ref in $DEV_TOOLS; do
    mise use --global "$ref"
  done
  if declare -F post_install >/dev/null 2>&1; then
    post_install
  fi
  ;;
update)
  echo "Updating $DEV_NAME..."
  for tool in ${DEV_REMOVE_TOOLS:-$DEV_DETECT_TOOL}; do
    mise upgrade "$tool"
  done
  ;;
remove)
  echo "Removing $DEV_NAME..."
  for tool in ${DEV_REMOVE_TOOLS:-$DEV_DETECT_TOOL}; do
    mise uninstall "$tool" --all >/dev/null 2>&1 || true
    mise rm -g "$tool" >/dev/null 2>&1 || true
  done
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
