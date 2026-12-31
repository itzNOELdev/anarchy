#!/bin/bash
set -euo pipefail

case "${1:-}" in
detect)
  type -P php >/dev/null 2>&1 && type -P composer >/dev/null 2>&1
  ;;
install)
  echo -e "Installing PHP...\n"
  brew install php composer
  composer global config bin-dir "$HOME/.local/bin"
  ;;
update)
  brew upgrade php composer
  ;;
remove)
  echo -e "Removing PHP...\n"
  brew uninstall composer php >/dev/null 2>&1 || true
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
