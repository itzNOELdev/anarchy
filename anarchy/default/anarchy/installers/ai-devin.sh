#!/bin/bash
set -euo pipefail

# Devin only comes from its own installer: its npm package is an empty
# placeholder. anarchy-software detects it, as it does every agent.

case "${1:-}" in
install | update)
  installer=$(mktemp)
  trap 'rm -f "$installer"' EXIT
  curl -fsSL --retry 3 https://cli.devin.ai/install.sh -o "$installer"
  bash "$installer"
  ;;
remove)
  rm -f "$HOME/.local/bin/devin"
  ;;
*)
  echo "Usage: $0 <install|update|remove>" >&2
  exit 1
  ;;
esac
