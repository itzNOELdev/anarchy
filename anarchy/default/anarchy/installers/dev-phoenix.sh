#!/bin/bash
set -euo pipefail

# Where Homebrew puts the mix that comes with the elixir entry.
PATH="$PATH:${ANARCHY_BREW_PREFIX:-/home/linuxbrew/.linuxbrew}/bin"

case "${1:-}" in
detect)
  compgen -G "$HOME/.mix/archives/phx_new*" >/dev/null 2>&1
  ;;
install)
  echo -e "Installing Phoenix Framework...\n"
  anarchy-software install elixir
  mix archive.install hex phx_new --force
  anarchy-software-note "You can now run: mix phx.new my_app"
  ;;
update)
  echo "Updating Phoenix Framework..."
  mix archive.install hex phx_new --force
  ;;
remove)
  # Elixir and Erlang are their own entry, and stay.
  echo "Removing Phoenix Framework..."
  rm -rf "$HOME"/.mix/archives/phx_new*
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
