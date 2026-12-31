#!/bin/bash

# An app without an icon in the set is drawn in the theme's colors twice over:
# by a shader in the launcher and the dock, and by collar on its titlebar. The
# two are written in different languages and must give one picture, or an app's
# icon changes between its window and the dock.

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_quickshell "icon matching test"
require_command magick

collar="$ROOT/../collar"
if [[ ! -f $collar/iconMatch.cpp ]] || ! command -v g++ >/dev/null; then
  skip "collar's source and a C++ compiler are needed; skipping icon matching test"
  exit 0
fi

# The shader is compiled by the image build, or by a checkout's own shell.
shader="$ROOT/shell/Ui/shaders/match-icon.frag"
if [[ $shader -nt $shader.qsb ]]; then
  /usr/lib64/qt6/bin/qsb --glsl "300 es,330" -o "$shader.qsb" "$shader" || fail "the icon shader compiles"
fi

qml_fixture_scratch
dir="$QML_FIXTURE_TMP/icons"
current="$QML_FIXTURE_TMP/home/.local/state/reynard/current"
mkdir -p "$dir" "$current"

printf 'color %s\n' "main #7aa2f7" "main_end #8faef6" "mark #bb9af7" "paper #c0caf5" "ink #565f89" "shadow #0e0e14" \
  "orange #eb927b" "red #f7768e" "contrast #0e0e14" "background #1a1b26" >"$current/icons.match"

# A one-color mark, a mark on a tile, pictures with several colors, and one
# with a gradient.
side=48
names=()
for icon in "Battle.net" "Disk Usage" "Docker" "reynard-agent-claude" "reynard-agent-copilot" "reynard-agent-kimi" "reynard-agent-qwen" "reynard-agent-cursor-agent"; do
  name=${icon// /-}
  magick "$ROOT/applications/icons/$icon.png" -resize 128x128 -background none -gravity center -extent 128x128 "PNG32:$dir/$name.png"
  magick "$dir/$name.png" -depth 8 "RGBA:$dir/$name.rgba"
  names+=("$name")
done

g++ -std=c++23 -O2 -I"$collar" -o "$QML_FIXTURE_TMP/match" "$SHELL_TEST_DIR/fixtures/icon-match/match.cpp" "$collar/iconMatch.cpp"
"$QML_FIXTURE_TMP/match" "$current/icons.match" "$side" "$dir" "$dir"/*.rgba || fail "collar matches the test icons"

ICON_MATCH_DIR="$dir" ICON_MATCH_SIDE="$side" ICON_MATCH_NAMES="${names[*]}" \
  run_qml_fixture icon-match "the shell matches the test icons" Commons Ui services

for name in "${names[@]}"; do
  for look in shader collar; do
    source="$dir/shader-$name.png"
    [[ $look == "collar" ]] && source="RGBA:$dir/collar-$name.rgba"
    # Over the theme's background, where they are seen: what a clear pixel
    # holds doesn't matter.
    magick -size "${side}x${side}" -depth 8 "$source" -background "#1a1b26" -flatten "$dir/$look.png"
  done
  apart=$(magick compare -metric MAE "$dir/shader.png" "$dir/collar.png" null: 2>&1 || true)
  apart=${apart#*\(}
  awk -v apart="${apart%\)*}" 'BEGIN { exit !(apart * 255 < 1) }' ||
    fail "the shell and collar match an icon alike ($name)" "They are $(awk -v apart="${apart%\)*}" 'BEGIN { print apart * 255 }') of 255 apart on average."
done
pass "the shell and collar match an icon alike"
