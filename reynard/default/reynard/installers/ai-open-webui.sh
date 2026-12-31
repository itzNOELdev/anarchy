#!/bin/bash
set -euo pipefail

# Open WebUI as its documentation runs it on Fedora: a rootless container that
# systemd starts (a Podman quadlet). It shares this computer's network to reach
# Ollama, which only answers there, and answers only there itself.
quadlet="${XDG_CONFIG_HOME:-$HOME/.config}/containers/systemd/open-webui.container"
launcher="$HOME/.local/share/applications/Open WebUI.desktop"
image="ghcr.io/open-webui/open-webui:main"
port=11435
url="http://127.0.0.1:$port"

case "${1:-}" in
detect)
  [[ -f $quadlet ]]
  ;;
install)
  echo "Installing Open WebUI..."
  podman pull "$image"
  mkdir -p "${quadlet%/*}"
  cat >"$quadlet" <<EOF
[Unit]
Description=Open WebUI

[Container]
ContainerName=open-webui
Image=$image
AutoUpdate=registry
Network=host
Environment=HOST=127.0.0.1
Environment=PORT=$port
Environment=OLLAMA_BASE_URL=http://127.0.0.1:11434
Volume=open-webui:/app/backend/data

# Without this it waits for the internet at every login, which it doesn't need.
[Quadlet]
DefaultDependencies=false

[Service]
Restart=on-failure
TimeoutStartSec=300

[Install]
WantedBy=default.target
EOF
  systemctl --user daemon-reload
  systemctl --user restart open-webui.service
  reynard-webapp-install "Open WebUI" "$url" "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/open-webui.png"
  # It sets its database up before it answers.
  for ((i = 0; i < 300; i++)); do
    if curl -fsS -o /dev/null --max-time 2 "$url/health" 2>/dev/null; then
      reynard-software-note "Open WebUI is in the app launcher. The account you make there stays on this computer."
      exit 0
    fi
    sleep 1
  done
  echo "error: Open WebUI did not start. See: journalctl --user -u open-webui" >&2
  exit 1
  ;;
update)
  reynard-update-containers
  ;;
remove)
  echo "Removing Open WebUI..."
  systemctl --user stop open-webui.service 2>/dev/null || true
  rm -f "$quadlet"
  systemctl --user daemon-reload
  if [[ -f $launcher ]]; then
    reynard-webapp-remove "Open WebUI"
  fi
  podman image rm "$image" >/dev/null 2>&1 || true
  ;;
data)
  podman volume inspect open-webui --format '{{.Mountpoint}}' 2>/dev/null || true
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove|data>" >&2
  exit 1
  ;;
esac
