#!/bin/bash
set -euo pipefail

app_id="org.libretro.RetroArch"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/_flatpak-common.sh"

set_cfg() {
  local cfg=$1 key=$2 value=$3
  if grep -q "^$key = " "$cfg"; then
    sed --follow-symlinks -i "s|^$key = .*|$key = \"$value\"|" "$cfg"
  else
    echo "$key = \"$value\"" >>"$cfg"
  fi
}

case "${1:-}" in
detect)
  flatpak_installed "$app_id"
  ;;
install)
  echo "Installing RetroArch..."
  flatpak_install "$app_id"
  mkdir -p "$HOME/Games/bios" "$HOME/Games/roms"
  flatpak override --user --filesystem=xdg-config/retroarch:ro "$app_id" >/dev/null 2>&1 || true

  for cfg in \
    "$HOME/.config/retroarch/retroarch.cfg" \
    "$HOME/.var/app/$app_id/config/retroarch/retroarch.cfg"; do
    mkdir -p "$(dirname "$cfg")"
    touch "$cfg"
    set_cfg "$cfg" rgui_browser_directory "$HOME/Games/roms"
    set_cfg "$cfg" system_directory "$HOME/Games/bios"
    set_cfg "$cfg" video_driver "vulkan"
    set_cfg "$cfg" menu_driver "rgui"
    set_cfg "$cfg" rgui_menu_color_theme "0"
    set_cfg "$cfg" rgui_menu_theme_preset "$HOME/.config/retroarch/anarchy/rgui-theme.cfg"
    set_cfg "$cfg" rgui_particle_effect "5"
    set_cfg "$cfg" menu_rgui_shadows "true"
    set_cfg "$cfg" rgui_inline_thumbnails "true"
    set_cfg "$cfg" rgui_thumbnail_downscaler "2"
    set_cfg "$cfg" network_on_demand_thumbnails "true"
    set_cfg "$cfg" content_show_images "false"
    set_cfg "$cfg" content_show_video "false"
  done

  anarchy-theme-set-retroarch || true
  echo ""
  echo "Put your roms and bios files in ~/Games. Then start RetroArch from the app launcher (Super + Space)."
  setsid stash "$HOME/Games" >/dev/null 2>&1 &
  ;;
update)
  flatpak_update "$app_id"
  ;;
remove)
  echo "Removing RetroArch..."
  flatpak_remove "$app_id"
  rm -rf \
    "$HOME/.config/retroarch" \
    "$HOME/.local/share/retroarch" \
    "$HOME/.cache/retroarch" \
    "$HOME/.var/app/$app_id"
  echo ""
  echo "RetroArch has been removed."
  echo "ROMs and BIOS files at ~/Games/roms and ~/Games/bios were left in place."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
