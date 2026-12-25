#!/bin/bash
set -euo pipefail

# Shared helper sourced by default/anarchy/installers/font-*.sh.
# Callers set: FONT_ID, FONT_FAMILY, FONT_ARCHIVE_URL.

font_root=${XDG_DATA_HOME:-$HOME/.local/share}/fonts/anarchy-$FONT_ID

font_present() {
  [[ -d $font_root ]] && compgen -G "$font_root/*" >/dev/null && return 0
  type -P fc-list >/dev/null 2>&1 && fc-list | grep -Fqi -- "$FONT_FAMILY"
}

# A subshell, so its EXIT trap runs while the paths it removes are still set.
install_archive() (
  local archive tmp_stage
  archive=$(mktemp)
  tmp_stage=$(mktemp -d)
  trap 'rm -rf "$archive" "$tmp_stage"' EXIT

  curl -fsSL --retry 3 -o "$archive" "$FONT_ARCHIVE_URL"
  bsdtar -xf "$archive" -C "$tmp_stage"
  mkdir -p "$font_root"
  find "$tmp_stage" -type f \( -iname '*.ttf' -o -iname '*.otf' \) -exec cp -f -t "$font_root" -- {} +
  if ! compgen -G "$font_root/*" >/dev/null; then
    echo "No font files extracted for $FONT_FAMILY" >&2
    return 1
  fi
  type -P fc-cache >/dev/null 2>&1 && fc-cache -f "$font_root" || true
)

case "${1:-}" in
detect)
  font_present
  ;;
install)
  echo "Installing $FONT_FAMILY..."
  install_archive
  anarchy-font-set "$FONT_FAMILY"
  ;;
update)
  echo "Updating $FONT_FAMILY..."
  install_archive
  ;;
remove)
  echo "Removing $FONT_FAMILY..."
  rm -rf "$font_root"
  type -P fc-cache >/dev/null 2>&1 && fc-cache -f || true
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
