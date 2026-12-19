#!/bin/bash
set -euo pipefail

# Shared helper sourced by installers/cli-*.sh.
# Callers set: CLI_NAME, CLI_BIN, CLI_URL, CLI_SKIP_ENV.

bin_path="$HOME/.local/bin/$CLI_BIN"

run_installer() {
  local installer
  installer=$(mktemp)
  trap 'rm -f "$installer"' RETURN
  curl -fsSL --retry 3 "$CLI_URL" -o "$installer"
  env "$CLI_SKIP_ENV=1" bash "$installer"
}

case "${1:-}" in
detect)
  [[ -x $bin_path ]] || type -P "$CLI_BIN" >/dev/null 2>&1
  ;;
install)
  echo "Installing $CLI_NAME..."
  run_installer
  if [[ -t 0 ]] && [[ -x $bin_path ]]; then
    "$bin_path" setup
  fi
  ;;
update)
  echo "Updating $CLI_NAME..."
  run_installer
  ;;
remove)
  echo "Removing $CLI_NAME..."
  rm -f "$bin_path"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
