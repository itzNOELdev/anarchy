#!/bin/bash
set -euo pipefail

# Tailscale from mise, with the daemon run by a system unit at the usual
# socket and state paths, so the shell panel and captive-portal handling
# read it exactly as they read an image-installed Tailscale. Nothing ships
# tailscaled any more; this installer owns the unit.

unit=/etc/systemd/system/tailscaled.service
cli_bin=""
daemon_bin=""

require_mise() {
  type -P mise >/dev/null 2>&1 || {
    echo "mise is required to install Tailscale but is not on PATH. It ships in the Anarchy base image; reinstall the image or install mise from https://mise.jdx.dev first." >&2
    return 3
  }
}

mise_installed() {
  [[ -n $(mise ls --installed tailscale 2>/dev/null) ]]
}

# The newest Tailscale can be a release with no Linux tarball (an
# Android-only patch), which mise refuses here; walk down until one installs.
install_tool() {
  if mise use --global tailscale@latest 2>/dev/null; then
    return 0
  fi
  local version
  for version in $(mise ls-remote tailscale | sort -Vr | head -n 5); do
    if mise use --global "tailscale@$version" 2>/dev/null; then
      echo "Installed Tailscale $version (the newest release has no Linux build)."
      return 0
    fi
  done
  return 1
}

# The mise install dir keeps upstream's layout: both binaries under a
# tailscale_<version>_<arch> folder. Resolve them rather than guessing.
resolve_bins() {
  local base
  base=$(mise where tailscale 2>/dev/null) || return 1
  cli_bin=$(find "$base" -maxdepth 2 -type f -name tailscale | head -n 1)
  daemon_bin=$(find "$base" -maxdepth 2 -type f -name tailscaled | head -n 1)
  [[ -n $cli_bin && -n $daemon_bin ]]
}

write_unit() {
  sudo tee "$unit" >/dev/null <<EOF
[Unit]
Description=Tailscale node agent
Documentation=https://tailscale.com/docs/
Wants=network-pre.target
After=network-pre.target NetworkManager.service systemd-resolved.service

[Service]
ExecStart=$daemon_bin --state=/var/lib/tailscale/tailscaled.state --socket=/run/tailscale/tailscaled.sock --port=41641
ExecStopPost=$daemon_bin --cleanup
Restart=on-failure
RuntimeDirectory=tailscale
RuntimeDirectoryMode=0755
StateDirectory=tailscale
StateDirectoryMode=0700
CacheDirectory=tailscale
CacheDirectoryMode=0750
Type=notify

[Install]
WantedBy=multi-user.target
EOF
  sudo systemctl daemon-reload
}

case "${1:-}" in
detect)
  require_mise || exit $?
  mise_installed && systemctl is-enabled --quiet tailscaled.service
  ;;
install)
  require_mise || exit $?
  echo -e "\nInstalling Tailscale..."
  install_tool || {
    echo "Could not install Tailscale through mise." >&2
    exit 1
  }
  resolve_bins || {
    echo "Could not find the Tailscale binaries mise installed." >&2
    exit 1
  }
  write_unit
  sudo systemctl enable --now tailscaled.service
  sudo "$cli_bin" up --accept-routes

  echo -e "\nAllowing $USER to manage Tailscale..."
  sudo "$cli_bin" set --operator="$USER"

  echo -e "\nReceiving Taildrop files in $HOME/Downloads..."
  systemctl --user enable --now anarchy-tailscale-receive.service

  echo -e "\nAdding Tailscale to the bar..."
  anarchy-plugin-enable anarchy.tailscale

  anarchy-webapp-install "Tailscale" "https://login.tailscale.com/admin/machines" https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/tailscale-light.png
  ;;
update)
  require_mise || exit $?
  mise upgrade tailscale 2>/dev/null || true
  resolve_bins || {
    echo "Could not find the Tailscale binaries mise installed." >&2
    exit 1
  }
  write_unit
  sudo systemctl restart tailscaled.service
  ;;
remove)
  echo "Removing Tailscale..."
  tailscale down 2>/dev/null || true
  systemctl --user disable --now anarchy-tailscale-receive.service 2>/dev/null || true
  sudo systemctl disable --now tailscaled.service 2>/dev/null || true
  sudo rm -f "$unit"
  sudo systemctl daemon-reload 2>/dev/null || true
  anarchy-plugin-disable anarchy.tailscale || true
  anarchy-webapp-remove "Tailscale" 2>/dev/null || true
  if type -P mise >/dev/null 2>&1; then
    mise uninstall tailscale --all >/dev/null 2>&1 || true
    mise rm -g tailscale >/dev/null 2>&1 || true
  fi
  echo ""
  echo "Tailscale has been removed. Its state in /var/lib/tailscale is kept."
  ;;
*)
  echo "Usage: $0 <detect|install|remove>" >&2
  exit 1
  ;;
esac
