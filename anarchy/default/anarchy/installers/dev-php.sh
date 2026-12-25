#!/bin/bash
set -euo pipefail

# Homebrew's directory may not be on PATH yet, right after brew-install most of all.
PATH="$PATH:${ANARCHY_BREW_PREFIX:-/home/linuxbrew/.linuxbrew}/bin"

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
  type -P php >/dev/null 2>&1 && type -P composer >/dev/null 2>&1
  ;;
install)
  echo -e "Installing PHP...\n"
  require_brew || exit $?
  brew install php composer
  composer global config bin-dir "$HOME/.local/bin"
  ;;
update)
  require_brew || exit $?
  brew upgrade php composer
  ;;
remove)
  echo -e "Removing PHP...\n"
  type -P brew >/dev/null 2>&1 && brew uninstall composer php >/dev/null 2>&1 || true
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
