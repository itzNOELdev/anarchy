#!/bin/bash
set -euo pipefail

# The coding agents mise has no package for, from their vendors' own
# installers. anarchy-software detects them and does the setup every agent
# shares, whichever way it was installed.

op=${1:-}
agent=${2:-}

case "$agent" in
devin) url="https://cli.devin.ai/install.sh" ;;
grok) url="https://x.ai/cli/install.sh" ;;
kilo) url="https://kilo.ai/cli/install" ;;
kimi) url="https://code.kimi.com/kimi-code/install.sh" ;;
mcode) url="https://filecdn.minimax.chat/public/install.sh" ;;
ori) url="https://openrouter.ai/labs/ori/install.sh" ;;
*)
  echo "Unknown AI CLI agent: $agent" >&2
  exit 1
  ;;
esac

case "$op" in
install | update)
  installer=$(mktemp)
  trap 'rm -f "$installer"' EXIT
  curl -fsSL --retry 3 "$url" -o "$installer"
  sh "$installer"
  ;;
remove)
  location=$(type -aP "$agent" | grep -vFm1 /anarchy/agent-accounts/bin/ || true)
  if [[ $location == "$HOME/.local/bin/"* ]]; then
    rm -f "$location"
  fi
  ;;
*)
  echo "Usage: $0 <install|update|remove> <agent>" >&2
  exit 1
  ;;
esac
