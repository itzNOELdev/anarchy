#!/bin/bash
set -euo pipefail

rustup_bin="$HOME/.cargo/bin/rustup"

case "${1:-}" in
detect)
  [[ -d $HOME/.rustup ]]
  ;;
install)
  echo -e "Installing Rust...\n"
  installer=$(mktemp)
  trap 'rm -f "$installer"' EXIT
  curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs -o "$installer"
  sh "$installer" -y --component rust-analyzer
  ;;
update)
  echo "Updating Rust..."
  "$rustup_bin" update
  ;;
remove)
  echo -e "Removing Rust...\n"
  "$rustup_bin" self uninstall -y
  rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/mise/installs/rust"
  type -P mise >/dev/null 2>&1 && mise reshim || true
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
