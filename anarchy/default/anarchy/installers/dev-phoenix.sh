#!/bin/bash
set -euo pipefail

case "${1:-}" in
detect)
  compgen -G "$HOME/.mix/archives/phx_new*" >/dev/null 2>&1
  ;;
install)
  echo -e "Installing Phoenix Framework...\n"
  mise use --global erlang@latest
  mise use --global elixir@latest
  mise x elixir -- mix local.hex --force
  mise x elixir -- mix local.rebar --force
  mise x elixir -- mix archive.install hex phx_new --force
  echo -e "\nYou can now run: mix phx.new my_app"
  ;;
update)
  echo "Updating Phoenix Framework..."
  mise upgrade erlang elixir
  mise x elixir -- mix local.hex --force
  mise x elixir -- mix archive.install hex phx_new --force
  ;;
remove)
  echo -e "Removing Elixir/Erlang...\n"
  for tool in elixir erlang; do
    mise uninstall "$tool" --all >/dev/null 2>&1 || true
    mise rm -g "$tool" >/dev/null 2>&1 || true
  done
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
