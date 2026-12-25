#!/bin/bash
set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/brew-common.sh"

# Where Homebrew puts them, which may not be on PATH yet.
PATH="$PATH:${ANARCHY_BREW_PREFIX:-/home/linuxbrew/.linuxbrew}/bin"

case "${1:-}" in
detect)
  type -P php >/dev/null 2>&1 && type -P composer >/dev/null 2>&1
  ;;
install)
  echo -e "Installing PHP...\n"
  require_brew --offer PHP || exit $?
  brew install php composer
  composer global config bin-dir "$HOME/.local/bin"
  ;;
update)
  require_brew PHP || exit $?
  brew upgrade php composer
  ;;
remove)
  echo -e "Removing PHP...\n"
  require_brew PHP 2>/dev/null && brew uninstall composer php >/dev/null 2>&1 || true
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
