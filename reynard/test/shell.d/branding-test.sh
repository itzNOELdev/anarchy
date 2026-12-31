#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT
export HOME="$test_tmp/home"
mkdir -p "$HOME"

# Keep only the logo block: the rest of the config would make this test depend
# on whatever hardware it runs on.
jq '.modules = []' "$ROOT/etc/fastfetch/config.jsonc" >"$test_tmp/config.jsonc"
show_logo() {
  fastfetch --config "$test_tmp/config.jsonc" --pipe 2>/dev/null || true
}

shown=$(show_logo)
[[ $shown == *"⣿"* ]] ||
  fail "fastfetch shows Reynard's logo without touching the home directory" "$(printf '%s' "$shown" | head -3)"
pass "fastfetch reads the default Reynard logo from the image"

# A user who edits the About art still wins, with no file created on their
# behalf until they ask for one.
mkdir -p "$HOME/.config/reynard/branding"
printf 'my own logo\n' >"$HOME/.config/reynard/branding/about.txt"
[[ $(show_logo) == *"my own logo"* ]] ||
  fail "fastfetch uses an About logo the user chose" "$(show_logo | head -3)"
pass "a user-chosen About logo overrides the image default"

# The picture drawn over that logo: the image a user picked, until they write
# text of their own.
source "$ROOT/bin/reynard-branding-about-animation"
rm -f "$HOME/.config/reynard/branding/about.txt"
about_picture
[[ $PICTURE_SOURCE == "$REYNARD_PATH/reynard-logo.svg" ]] || fail "About draws Reynard's mark by default" "$PICTURE_SOURCE"

magick -size 300x200 xc:white -fill black -draw 'rectangle 100,50 200,150' "$test_tmp/logo.png"
reynard-branding-art about "$test_tmp/logo.png"
about_picture
[[ $PICTURE_SOURCE == "$HOME/.config/reynard/branding/about.png" ]] || fail "About draws the user's image" "$PICTURE_SOURCE"
# The dark square alone, without the white around it.
read -r width height alpha < <(magick "$PICTURE_SOURCE" -format '%w %h %[fx:mean.a]\n' info:)
(( width == height )) && [[ $alpha == 1 ]] || fail "the user's image is cut to its shape" "$width x $height, alpha $alpha"

touch -d '+1 minute' "$HOME/.config/reynard/branding/about.txt"
about_picture
[[ -z $PICTURE_SOURCE ]] || fail "text edited since goes ahead of the image" "$PICTURE_SOURCE"
pass "About draws the user's image, until they edit its text"
