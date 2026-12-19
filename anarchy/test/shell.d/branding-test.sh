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
  fail "fastfetch shows Anarchy's logo without touching the home directory" "$(printf '%s' "$shown" | head -3)"
pass "fastfetch reads the default Anarchy logo from the image"

# A user who edits the About art still wins, with no file created on their
# behalf until they ask for one.
mkdir -p "$HOME/.config/anarchy/branding"
printf 'my own logo\n' >"$HOME/.config/anarchy/branding/about.txt"
[[ $(show_logo) == *"my own logo"* ]] ||
  fail "fastfetch uses an About logo the user chose" "$(show_logo | head -3)"
pass "a user-chosen About logo overrides the image default"
