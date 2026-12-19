#!/bin/bash

flatpak_installed() {
  local app_id=${1:?}
  type -P flatpak >/dev/null 2>&1 || return 1
  flatpak info --user "$app_id" >/dev/null 2>&1 || flatpak info --system "$app_id" >/dev/null 2>&1
}

flatpak_install() {
  local app_id=${1:?}
  type -P flatpak >/dev/null 2>&1 || {
    echo "flatpak is unavailable" >&2
    return 3
  }
  if [[ $(type -P flatpak) == "/usr/bin/flatpak" ]]; then
    flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1 || true
  fi
  flatpak install --user -y flathub "$app_id"
}

flatpak_update() {
  local app_id=${1:?}
  type -P flatpak >/dev/null 2>&1 || return 3
  flatpak update --user -y "$app_id"
}

flatpak_remove() {
  local app_id=${1:?}
  type -P flatpak >/dev/null 2>&1 || return 3
  flatpak uninstall --user -y "$app_id"
}
