#!/bin/bash
set -euo pipefail

require_mise() {
  type -P mise >/dev/null 2>&1 || {
    echo "mise is required to install Helix but is not on PATH. It ships in the Anarchy base image; reinstall the image or install mise from https://mise.jdx.dev first." >&2
    return 3
  }
}

setup_theme() {
  mkdir -p "$HOME/.config/helix/themes"
  ln -sf "$HOME/.local/state/anarchy/current/theme/helix.toml" "$HOME/.config/helix/themes/anarchy.toml"
  if [[ ! -f $HOME/.config/helix/config.toml ]]; then
    printf 'theme = "anarchy"\n' >"$HOME/.config/helix/config.toml"
  fi
  [[ -e $HOME/.local/state/anarchy/current/theme/helix.toml ]] || anarchy-theme-refresh || true
}

case "${1:-}" in
detect)
  type -P hx >/dev/null 2>&1 || type -P helix >/dev/null 2>&1
  ;;
install)
  echo "Installing Helix..."
  require_mise || exit $?
  mise use --global helix@latest
  setup_theme
  ;;
update)
  require_mise || exit $?
  mise upgrade helix
  setup_theme
  ;;
remove)
  if type -P mise >/dev/null 2>&1; then
    mise uninstall helix --all >/dev/null 2>&1 || true
    mise rm -g helix >/dev/null 2>&1 || true
  fi
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
