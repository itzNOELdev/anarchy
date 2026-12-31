#!/bin/bash
set -euo pipefail

# Ollama through mise, with a user service to serve on :11434. The Homebrew
# formula on Linux is CPU-only, and mise ships in the base image; the
# upstream bundle mise installs carries the CUDA/ROCm backends. Detect is
# mise's own state rather than "ollama on PATH", which the image's RPM
# (where one ships it) would satisfy on its own.

unit_dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
unit="$unit_dir/ollama.service"
shim="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims/ollama"

require_mise() {
  type -P mise >/dev/null 2>&1 || {
    echo "mise is required to install Ollama but is not on PATH. It ships in the Reynard base image; reinstall the image or install mise from https://mise.jdx.dev first." >&2
    return 3
  }
}

mise_installed() {
  [[ -n $(mise ls --installed ollama 2>/dev/null) ]]
}

write_unit() {
  mkdir -p "$unit_dir"
  cat >"$unit" <<EOF
[Unit]
Description=Ollama local model server
After=network-online.target
Wants=network-online.target

[Service]
# As in the service of the dx images: integrated graphics too, and about half
# the memory for what a chat has said so far, at nearly the same quality.
Environment=OLLAMA_IGPU_ENABLE=1
Environment=OLLAMA_FLASH_ATTENTION=1
Environment=OLLAMA_KV_CACHE_TYPE=q8_0
ExecStart=$shim serve
Restart=on-failure

[Install]
WantedBy=default.target
EOF
}

case "${1:-}" in
detect)
  require_mise || exit $?
  mise_installed
  ;;
install)
  echo "Installing Ollama..."
  require_mise || exit $?
  mise use --global ollama@latest
  write_unit
  systemctl --user daemon-reload
  systemctl --user enable --now ollama.service
  echo "Ollama is serving on http://127.0.0.1:11434. Models live in ~/.ollama."
  ;;
update)
  require_mise || exit $?
  mise upgrade ollama
  if [[ -f $unit ]]; then
    systemctl --user restart ollama.service
  fi
  ;;
remove)
  echo "Removing Ollama..."
  systemctl --user disable --now ollama.service 2>/dev/null || true
  rm -f "$unit"
  systemctl --user daemon-reload 2>/dev/null || true
  if type -P mise >/dev/null 2>&1; then
    mise uninstall ollama --all >/dev/null 2>&1 || true
    mise rm -g ollama >/dev/null 2>&1 || true
  fi
  echo "Ollama has been removed."
  ;;
data)
  echo "$HOME/.ollama"
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove|data>" >&2
  exit 1
  ;;
esac
