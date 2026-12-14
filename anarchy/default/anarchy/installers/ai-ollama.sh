#!/bin/bash
set -euo pipefail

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
  type -P ollama >/dev/null 2>&1
  ;;
install)
  echo "Installing Ollama..."
  require_brew || exit $?
  brew install ollama
  ;;
update)
  require_brew || exit $?
  brew upgrade ollama
  ;;
remove)
  echo "Removing Ollama..."
  if type -P brew >/dev/null 2>&1; then
    brew uninstall ollama || true
  fi
  rm -rf "$HOME/.ollama"
  echo ""
  echo "Ollama and its models have been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
