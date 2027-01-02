#!/bin/bash

set -euo pipefail

source "$(dirname "$0")/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

test_home="$test_tmp/home"
runtime_dir="$test_tmp/runtime"
current_state="$test_home/.local/state/reynard/current"
background_state="$test_home/.local/state/reynard/theme-backgrounds"
mkdir -p "$test_home" "$runtime_dir"

# Each built-in theme ships one still, so the user's overlay of each adds two
# more, sharing one filename between the themes.
for still in tokyo-night/1-liftoff tokyo-night/2-shared catppuccin/1-totoro catppuccin/2-shared; do
  mkdir -p "$test_home/.config/reynard/themes/${still%/*}/backgrounds"
  printf '%s' "$still" >"$test_home/.config/reynard/themes/${still%/*}/backgrounds/${still#*/}.webp"
done

set_theme() {
  HOME="$test_home" XDG_RUNTIME_DIR="$runtime_dir" REYNARD_PATH="$ROOT" PATH="$ROOT/bin:$PATH" \
    REYNARD_THEME_HEADLESS=1 "$ROOT/bin/reynard-theme-set" "$1" >/dev/null
}

current_background_name() {
  basename "$(readlink "$current_state/background")"
}

theme_a="tokyo-night"
theme_b="catppuccin"

set_theme "$theme_a"
mapfile -t theme_a_backgrounds < <(find "$current_state/theme/backgrounds" -maxdepth 1 -type f -print | sort)
(( ${#theme_a_backgrounds[@]} > 1 )) || fail "test theme has multiple backgrounds"
theme_a_first=${theme_a_backgrounds[0]##*/}
theme_a_selected_path=${theme_a_backgrounds[1]}
theme_a_selected=${theme_a_selected_path##*/}
ln -nsf "$theme_a_selected_path" "$current_state/background"

set_theme "$theme_b"
mapfile -t theme_b_backgrounds < <(find "$current_state/theme/backgrounds" -maxdepth 1 -type f -print | sort)
(( ${#theme_b_backgrounds[@]} > 1 )) || fail "second test theme has multiple backgrounds"
theme_b_first=${theme_b_backgrounds[0]##*/}

common_background=$(comm -12 \
  <(find "$test_home/.config/reynard/themes/$theme_a/backgrounds" -maxdepth 1 -type f -printf '%f\n' | sort) \
  <(find "$current_state/theme/backgrounds" -maxdepth 1 -type f -printf '%f\n' | sort) | head -n 1)
[[ -n $common_background ]] || fail "test themes share a background filename"
theme_b_common_path=$(find "$current_state/theme/backgrounds" -maxdepth 1 -type f -name "$common_background" -print -quit)
ln -nsf "$theme_b_common_path" "$current_state/background"

[[ $(<"$background_state/$theme_a.dark") == "$theme_a_selected_path" ]] || fail "theme switch remembers the outgoing background path"
pass "theme switch remembers the outgoing background path"

set_theme "$theme_a"
[[ $(current_background_name) == "$theme_a_selected" ]] || fail "shared filenames do not override the remembered background"
pass "shared filenames do not override the remembered background"

set_theme "$theme_b"
[[ $(current_background_name) == "$common_background" ]] || fail "themes remember backgrounds independently"
pass "themes remember backgrounds independently"

external_background="$test_tmp/external-background.webp"
cp "$(readlink -f "$current_state/background")" "$external_background"
ln -nsf "$external_background" "$current_state/background"
set_theme "$theme_a"
set_theme "$theme_b"
[[ $(readlink -f "$current_state/background") == "$external_background" ]] || fail "theme switch restores an external background path"
pass "theme switch restores an external background path"

set_theme "$theme_b"
[[ $(current_background_name) == "$theme_b_first" ]] || fail "reapplying a theme with an external background falls back to the first image"
pass "reapplying a theme with an external background falls back to the first image"

set_theme "$theme_a"
user_background_dir="$test_home/.config/reynard/backgrounds/$theme_a"
user_background="$user_background_dir/$theme_a_first"
mkdir -p "$user_background_dir"
cp "${theme_a_backgrounds[0]}" "$user_background"
ln -nsf "$user_background" "$current_state/background"
set_theme "$theme_b"
set_theme "$theme_a"
[[ $(readlink -f "$current_state/background") == "$user_background" ]] || fail "theme switch distinguishes duplicate background filenames"
pass "theme switch distinguishes duplicate background filenames"

set_theme "$theme_b"
rm -f "$user_background"
printf '%s\n' "$test_tmp/missing-background.webp" >"$background_state/$theme_a.dark"
set_theme "$theme_a"
[[ $(current_background_name) == "$theme_a_first" ]] || fail "missing remembered background falls back to the first image"
pass "missing remembered background falls back to the first image"

set_theme "$theme_a"
[[ $(current_background_name) == "$theme_a_selected" ]] || fail "reapplying the active theme still cycles backgrounds"
pass "reapplying the active theme still cycles backgrounds"

printf '%s\n' "../escaped" >"$current_state/theme.name"
set_theme "$theme_b"
[[ ! -e $test_home/.local/state/reynard/escaped ]] || fail "invalid theme names cannot escape the background state directory"
pass "invalid theme names cannot escape the background state directory"

# A custom theme that uses the same neutral for its accent and background
# still gets distinct bands and a visible wordmark when set for the first time.
if reynard-cmd-present magick; then
  probe="$test_home/.config/reynard/themes/wallpaper-probe"
  mkdir -p "$probe"
  printf 'accent = "#767676"\nbackground = "#767676"\nforeground = "#ffffff"\n' >"$probe/dark.toml"
  set_theme wallpaper-probe
  # A dark palette of its own, since that neutral counts as a light one.
  printf 'accent = "#202020"\nbackground = "#202020"\nforeground = "#ffffff"\n' >"$test_tmp/dark.toml"
  reynard-theme-bg-generate "$test_tmp/dark.toml" "$test_tmp/dark-backgrounds"
  for stripes in "mirrored $current_state/theme/backgrounds/2-reynard.webp" "falling $test_tmp/dark-backgrounds/2-reynard.webp"; do
  python3 - "${stripes#* }" "${stripes%% *}" <<'PY'
from collections import Counter
from itertools import groupby
from subprocess import check_output
from sys import argv

def gray_pixels(crop):
  return check_output(["magick", argv[1], "-crop", crop, "-depth", "8", "gray:-"])

def band_heights(pixels):
  return [sum(1 for _ in band) for _, band in groupby(pixels)]

edge = gray_pixels("1x2160+0+0")
heights = band_heights(edge)
assert len(heights) == 11 and max(heights) - min(heights) <= 1, f"canvas stripes have equal heights: {heights}"
stripes = [shade for shade, _ in groupby(edge)]
falling = sorted(stripes, reverse=True)
assert stripes == (stripes[::-1] if argv[2] == "mirrored" else falling), f"canvas stripes are mirrored, or light to dark: {stripes}"
mark = gray_pixels("1840x326+1000+917")
# The letters' edges blend into the stripe, so each row counts by its main shade.
behind = edge[917:917 + 326]
rows = [Counter(p for p in mark[row * 1840:(row + 1) * 1840] if p != stripe) for row, stripe in enumerate(behind)]
shades = [row.most_common(1)[0][0] for row in rows]
heights = band_heights(shades)
assert len(heights) == 5 and max(heights) - min(heights) <= 1, f"wordmark bands have equal heights: {heights}"

# The stripes and wordmark in this fixture are neutral sRGB colors.
def luminance(gray):
  channel = gray / 255
  return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4

for shade, stripe in set(zip(shades, behind)):
  low, high = sorted((luminance(shade), luminance(stripe)))
  assert (high + 0.05) / (low + 0.05) >= 3, "each wordmark band contrasts with the stripe behind it"
PY
  done
  pass "generated backgrounds have equal bands and a contrasting wordmark"
fi

# Interactive switches choose before swapping the staged theme into place.
source <(awk '
  /^(theme_background_state_file|choose_theme_background|choose_staged_theme_background)\(\) \{/ { copying=1 }
  copying { print }
  copying && /^}$/ { copying=0 }
' "$ROOT/bin/reynard-theme-set")

HOME="$test_home"
CURRENT_THEME_PATH="$current_state/theme"
NEXT_THEME_PATH="$current_state/next-theme"
CURRENT_BACKGROUND_LINK="$current_state/background"
THEME_BACKGROUND_STATE_PATH="$background_state"
THEME_NAME="staged-test"
THEME="$THEME_NAME.dark"
PREVIOUS_THEME="$theme_b.dark"
mkdir -p "$NEXT_THEME_PATH/backgrounds"
printf 'first\n' >"$NEXT_THEME_PATH/backgrounds/first.png"
printf 'selected\n' >"$NEXT_THEME_PATH/backgrounds/selected.mp4"
printf '%s\n' "$CURRENT_THEME_PATH/backgrounds/selected.mp4" >"$background_state/$THEME"
choose_staged_theme_background
[[ $CHOSEN_THEME_BACKGROUND == "$CURRENT_THEME_PATH/backgrounds/selected.mp4" ]] || fail "staged selection restores a remembered file absent from the outgoing theme"
pass "staged selection restores a remembered file absent from the outgoing theme"

printf 'outgoing only\n' >"$CURRENT_THEME_PATH/backgrounds/outgoing-only.png"
printf '%s\n' "$CURRENT_THEME_PATH/backgrounds/outgoing-only.png" >"$background_state/$THEME"
choose_staged_theme_background
[[ $CHOSEN_THEME_BACKGROUND == "$CURRENT_THEME_PATH/backgrounds/first.png" ]] || fail "staged selection rejects remembered files absent from the incoming theme"
pass "staged selection rejects remembered files absent from the incoming theme"

PREVIOUS_THEME="$THEME"
ln -nsf "$CURRENT_THEME_PATH/backgrounds/first.png" "$CURRENT_BACKGROUND_LINK"
choose_staged_theme_background
[[ $CHOSEN_THEME_BACKGROUND == "$CURRENT_THEME_PATH/backgrounds/selected.mp4" ]] || fail "staged same-theme selection still cycles backgrounds"
pass "staged same-theme selection still cycles backgrounds"

# The background picker knows a thumbnail by its picture's date, so a switch
# must not give the pictures a new one.
source_still="$test_home/.config/reynard/themes/$theme_a/backgrounds/1-liftoff.webp"
touch -d '2026-01-01' "$source_still"
set_theme "$theme_b"
set_theme "$theme_a"
[[ $(stat -c %Y "$current_state/theme/backgrounds/1-liftoff.webp") == "$(stat -c %Y "$source_still")" ]] ||
  fail "a theme switch keeps its pictures' dates"
pass "a theme switch keeps its pictures' dates"
