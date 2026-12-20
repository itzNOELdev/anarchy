#!/bin/bash
set -euo pipefail

case "${1:-}" in
detect)
  # A bare `zed` command is the ZFS event daemon on Fedora images, not the
  # editor. The editor binary is `zeditor`; ~/.local/bin/zed is the shim
  # upstream's installer creates.
  [[ -x $HOME/.local/bin/zed ]] || type -P zeditor >/dev/null 2>&1
  ;;
install | update)
  echo "Installing Zed..."
  installer=$(mktemp)
  trap 'rm -f "$installer"' EXIT
  curl -fsSL --retry 3 https://zed.dev/install.sh -o "$installer"
  sh "$installer"
  if [[ -f $HOME/.local/share/applications/dev.zed.Zed.desktop ]]; then
    setsid uwsm-app -- gtk-launch dev.zed.Zed >/dev/null 2>&1 &
  elif [[ -x $HOME/.local/bin/zed ]]; then
    setsid uwsm-app -- "$HOME/.local/bin/zed" >/dev/null 2>&1 &
  fi
  ;;
remove)
  echo "Removing Zed..."
  rm -rf "$HOME/.local/zed.app"
  rm -f "$HOME/.local/bin/zed" "$HOME/.local/share/applications/dev.zed.Zed.desktop"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
