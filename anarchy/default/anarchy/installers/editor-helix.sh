#!/bin/bash
set -euo pipefail

require_brew() {
  if type -P brew >/dev/null 2>&1; then
    return 0
  fi
  if [[ -t 0 ]] && type -P brew-install >/dev/null 2>&1; then
    brew-install || return 1
    type -P brew >/dev/null 2>&1 && return 0
  fi
  echo "Homebrew is unavailable (run 'brew-install' first)" >&2
  return 3
}

case "${1:-}" in
detect)
  type -P hx >/dev/null 2>&1 || type -P helix >/dev/null 2>&1
  ;;
install)
  echo "Installing Helix..."
  require_brew || exit $?
  brew install helix
  mkdir -p "$HOME/.config/helix/themes"
  ln -sf "$HOME/.local/state/anarchy/current/theme/helix.toml" "$HOME/.config/helix/themes/anarchy.toml"
  if [[ ! -f $HOME/.config/helix/config.toml ]]; then
    printf 'theme = "anarchy"\n' >"$HOME/.config/helix/config.toml"
  fi
  [[ -e $HOME/.local/state/anarchy/current/theme/helix.toml ]] || anarchy-theme-refresh || true
  ;;
update)
  require_brew || exit $?
  brew upgrade helix
  ;;
remove)
  type -P brew >/dev/null 2>&1 && brew uninstall helix || true
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
