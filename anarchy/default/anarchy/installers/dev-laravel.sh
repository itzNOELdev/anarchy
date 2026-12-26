#!/bin/bash
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# Where Homebrew puts composer, which may not be on PATH yet.
PATH="$PATH:${ANARCHY_BREW_PREFIX:-/home/linuxbrew/.linuxbrew}/bin"

case "${1:-}" in
detect)
  [[ -x $HOME/.local/bin/laravel || -x $HOME/.config/composer/vendor/bin/laravel ]]
  ;;
install)
  echo -e "Installing PHP and Laravel...\n"
  "$here/dev-php.sh" install
  mise use --global node
  composer global require laravel/installer
  anarchy-software-note "You can now run: laravel new myproject"
  ;;
update)
  "$here/dev-php.sh" update
  composer global update laravel/installer
  ;;
remove)
  echo -e "Removing Laravel...\n"
  type -P composer >/dev/null 2>&1 && composer global remove laravel/installer >/dev/null 2>&1 || true
  rm -f "$HOME/.local/bin/laravel" "$HOME/.config/composer/vendor/bin/laravel"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
