#!/bin/bash

# Hide redundant app-menu entries while keeping their desktop metadata available
# to MIME handling and Anarchy's browser/terminal launchers.
set -euo pipefail

applications_dir=${1:-/usr/share/applications}

hide_application() {
  local name="$1"
  local file="$applications_dir/$name"
  local tmp

  if [[ ! -f $file ]]; then
    echo "Missing expected desktop entry: $file" >&2
    exit 1
  fi

  tmp=$(mktemp)
  if ! awk '
    /^\[Desktop Entry\][[:space:]]*$/ {
      if (in_entry && !has_no_display) print "NoDisplay=true"
      in_entry = 1
      found_entry = 1
      has_no_display = 0
      print
      next
    }
    /^\[/ {
      if (in_entry && !has_no_display) print "NoDisplay=true"
      in_entry = 0
      print
      next
    }
    in_entry && /^NoDisplay=/ {
      if (!has_no_display) print "NoDisplay=true"
      has_no_display = 1
      next
    }
    { print }
    END {
      if (in_entry && !has_no_display) print "NoDisplay=true"
      if (!found_entry) exit 1
    }
  ' "$file" >"$tmp"; then
    rm -f "$tmp"
    echo "No [Desktop Entry] section in $file" >&2
    exit 1
  fi

  chmod --reference="$file" "$tmp"
  mv -f -- "$tmp" "$file"
}

for desktop in \
  nvtop.desktop \
  helium.desktop \
  voxtype-meetings.desktop \
  voxtype-configure.desktop \
  app.zen_browser.zen.desktop \
  looking-glass-client.desktop \
  foot.desktop footclient.desktop foot-server.desktop \
  com.mitchellh.ghostty.desktop \
  kitty.desktop kitty-open.desktop; do
  hide_application "$desktop"
done
