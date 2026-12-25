#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

status=0

verify_defaults() {
  [[ $(anarchy-default-browser) == "helium" ]] || fail "Helium is the default browser"
  pass "Helium is the default browser"

  [[ $(anarchy-default-terminal) == "ghostty" ]] || fail "Ghostty is the default terminal"
  pass "Ghostty is the default terminal"

  [[ $(anarchy-default-editor) == "nvim" ]] || fail "Neovim is the default editor"
  pass "Neovim is the default editor"

  [[ $(anarchy-theme-current) != "Unknown" ]] || fail "a current theme is configured"
  pass "a current theme is configured"

  [[ $(anarchy-theme-bg-current) != "Unknown" ]] || fail "a current background is configured"
  pass "a current background is configured"

  [[ -n $(anarchy-font-current) ]] || fail "a monospace font is configured"
  pass "a monospace font is configured"

  [[ $(xdg-mime query default x-scheme-handler/http) == "helium.desktop" ]] || fail "HTTP MIME handling uses Helium"
  [[ $(xdg-mime query default inode/directory) == "anarchy-files.desktop" ]] || fail "directory MIME handling uses Files"
  pass "desktop MIME handlers are configured"
}

verify_services() {
  local unit

  for unit in \
    avahi-daemon.service \
    NetworkManager.service power-profiles-daemon.service greetd.service \
    systemd-resolved.service firewalld.service; do
    systemctl is-enabled --quiet "$unit" || fail "core system services are enabled" "$unit is not enabled"
  done
  pass "core system services are enabled"

  for unit in NetworkManager.service systemd-resolved.service firewalld.service; do
    systemctl is-active --quiet "$unit" || fail "critical system services are running" "$unit is not active"
  done
  pass "critical system services are running"

  systemctl --user is-active --quiet pipewire.service pipewire-pulse.service wireplumber.service ||
    fail "user audio services are running"
  pass "user audio services are running"
}

verify_runtime_tools() {
  # Docker access is intentionally NOT granted to the desktop user: the docker
  # group is root-equivalent, so a rogue process running as the user could
  # otherwise `docker run -v /:/host` its way to passwordless root. The daemon is
  # still enabled (docker.socket) and reached through
  # a polkit/sudo prompt; opting into sudoless Docker is a separate, warned step.
  # Only the development flavours carry the Docker daemon.
  if ! systemctl cat docker.socket >/dev/null 2>&1; then
    pass "this flavour has no Docker daemon to guard"
  else
    ! id -nG | grep -qw docker || fail "desktop user must not be in the docker group"
    # The group name being absent is not sufficient — a world-writable socket or an
    # ACL would still hand the user the root daemon. Prove it is actually
    # unreachable without elevation.
    if timeout 10 docker info >/dev/null 2>&1; then
      fail "desktop user must not reach the Docker daemon without elevation"
    fi
    pass "Docker is installed but unreachable by the desktop user without elevation"
  fi

  nvim --headless '+qa' >/dev/null 2>&1 || fail "Neovim starts headlessly"
  pass "Neovim starts headlessly"

  timeout 10 fastfetch --pipe false >/dev/null 2>&1 || fail "Fastfetch can read system information"
  pass "Fastfetch can read system information"

  git --version >/dev/null || fail "Git is installed and runnable"
  tmux -V >/dev/null || fail "Tmux is installed and runnable"
  mise --version >/dev/null || fail "Mise is installed and runnable"
  pass "core terminal tools are runnable"
}

verify_user_setup() {
  local directory

  for directory in DESKTOP DOCUMENTS DOWNLOAD PICTURES; do
    [[ -d $(xdg-user-dir "$directory") ]] || fail "XDG user directories exist" "$directory is missing"
  done
  pass "XDG user directories exist"

  [[ -e $HOME/.local/state/anarchy/current/theme ]] || fail "current theme state exists"
  [[ -e $HOME/.local/state/anarchy/current/background ]] || fail "current background state exists"
  pass "Anarchy user state exists"
}

for check in verify_defaults verify_services verify_runtime_tools verify_user_setup; do
  if ! ("$check"); then
    status=1
  fi
done

exit $status
