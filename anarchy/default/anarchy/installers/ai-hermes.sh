#!/bin/bash
set -euo pipefail

case "${1:-}" in
detect)
  type -P hermes >/dev/null 2>&1 || [[ -x $HOME/.hermes/hermes-agent/.hermes/bin/hermes ]]
  ;;
install)
  echo "Installing Hermes..."
  installer=$(mktemp)
  trap 'rm -f "$installer"' EXIT
  curl -fsSL --retry 3 https://hermes-agent.nousresearch.com/install.sh -o "$installer"
  bash "$installer"
  ;;
update)
  hermes update
  ;;
remove)
  echo "Removing Hermes..."
  # Only commands that run this Hermes: a link into it, or a script naming it.
  for command in hermes hermes-agent hermes-acp; do
    path="$HOME/.local/bin/$command"
    if [[ -L $path && $(readlink -- "$path") == "$HOME/.hermes/"* ]] ||
      { [[ -f $path && ! -L $path ]] && grep -qF "$HOME/.hermes/" "$path"; }; then
      rm -f "$path"
    fi
  done
  # The checkout, its Python environments, its own uv and node, and what they
  # downloaded. The user's settings and sessions stay.
  rm -rf "$HOME/.hermes/hermes-agent" "$HOME/.hermes/installs" "$HOME/.hermes/tools" \
    "$HOME/.hermes/cache/uv" "$HOME/.hermes/cache/pnpm" "$HOME/.hermes/bootstrap-cache" \
    "$HOME/.hermes/bin" "$HOME/.hermes/node"
  echo ""
  echo "Hermes has been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
