#!/bin/bash
set -euo pipefail

case "${1:-}" in
detect)
  type -P hermes >/dev/null 2>&1 || [[ -x $HOME/.hermes/bin/hermes ]]
  ;;
install)
  echo "Installing Hermes..."
  installer=$(mktemp)
  trap 'rm -f "$installer"' RETURN
  curl -fsSL --retry 3 https://hermes-agent.nousresearch.com/install.sh -o "$installer"
  sh "$installer"
  ;;
update)
  hermes update
  ;;
remove)
  echo "Removing Hermes..."
  if [[ -L $HOME/.local/bin/hermes && $(readlink -- "$HOME/.local/bin/hermes") == "$HOME/.hermes/"* ]]; then
    rm -f "$HOME/.local/bin/hermes"
  fi
  rm -rf "$HOME/.hermes/hermes-agent" "$HOME/.hermes/bin"
  echo ""
  echo "Hermes has been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
