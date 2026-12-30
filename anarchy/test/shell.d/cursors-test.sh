#!/bin/bash

set -euo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" PATH="$tmp/bin:$ROOT/bin:$PATH" ANARCHY_THEME_HEADLESS=1
state="$HOME/.local/state/anarchy/current"
stock="$ROOT/default/cursors/sets"
user="$HOME/.config/anarchy/cursors"
mkdir -p "$state/theme" "$tmp/bin"
cp "$ROOT/themes/tokyo-night/colors.toml" "$state/theme"

anarchy-theme-set-cursors
[[ $(anarchy-cursors current) == "Kite" && ! -e $state/cursors.name && -s $HOME/.local/share/icons/$(<"$state/cursors.theme")/cursors/default ]] || fail "no pick draws Kite"
anarchy-cursors set Kite
first=$(<"$state/cursors.theme")
icons="$HOME/.local/share/icons"
ln "$icons/$first/cursors/default" "$tmp/first"
cp "$ROOT/themes/rose-pine/colors.toml" "$state/theme"
anarchy-theme-set-cursors
second=$(<"$state/cursors.theme")
[[ $first != "$second" && $(anarchy-cursors current --id) == "kite" ]] || fail "recolor changes the app-facing name only"
! cmp -s "$tmp/first" "$icons/$second/cursors/left_ptr" || fail "palette changes the pixels"
cp "$ROOT/themes/tokyo-night/colors.toml" "$state/theme"
anarchy-theme-set-cursors
[[ $tmp/first -ef $icons/$(<"$state/cursors.theme")/cursors/default ]] || fail "returning to a palette reuses its render"
pass "a cursor choice survives recoloring and returning to a cached theme"

# Compare the actual opaque pixels at 1x. A high-contrast palette alone
# misses outlines lost to antialiasing at the smallest size.
PYTHONPATH="$ROOT/default/cursors" /usr/bin/python -B - <<'PY'
from render import ALIASES, ICONS, STOCK, luminance, palette, render
import os, struct
from pathlib import Path

for theme in Path(os.environ["ROOT"]).glob("themes/*/colors.toml"):
  colors = palette(theme.parent)
  light, dark = sorted((luminance(colors["body"]), luminance(colors["edge"])), reverse=True)
  assert (light+.05)/(dark+.05) >= 7, theme
  a, b = sorted((luminance(colors["accent"]), luminance(colors["edge"])))
  assert (b+.05)/(a+.05) >= 4.5, theme
  for folder in STOCK.iterdir():
    cursors = ICONS / render(folder, colors) / "cursors"
    for shape in ALIASES:
      data = (cursors/shape).read_bytes()
      magic, _, _, count = struct.unpack_from("<4sIII", data)
      assert magic == b"Xcur"
      sizes = set()
      for kind, size, offset in struct.iter_unpack("<III", data[16:16+12*count]):
        w, h, x, y, delay = struct.unpack_from("<5I", data, offset+16)
        assert kind == 0xfffd0002 and w == h == size and x < w and y < h
        sizes.add(size)
        if size == 24:
          pixels = data[offset+36:offset+36+4*w*h]
          for role in ("body", "edge"):
            color = bytes.fromhex(colors[role][1:])[::-1] + b"\xff"
            assert color in pixels, (theme, folder, shape, role)
      assert {24,32,48,64,96} <= sizes
      if shape in ("wait", "progress"):
        assert count > len(sizes) and delay > 0
PY
pass "every shipped shape stays outlined at 24 px across shipped palettes and includes HiDPI sizes"

# Snapshot a real local fixture, including a shape absent from the source.
repo="$tmp/anarchy-test-cursors"
git init -q "$repo"
cp "$stock/kite/default.svg.tpl" "$repo/"
echo 'default = [3, 2]' >"$repo/cursors.toml"
fixture() {
  git -C "$repo" add .
  git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.org commit -qm fixture
}
fixture
anarchy-cursors install "$repo"
[[ $(anarchy-cursors current) == "Test" && -s $icons/$(<"$state/cursors.theme")/cursors/xterm ]] || fail "incomplete set has visible legacy aliases"
! anarchy-cursors install "$repo" || fail "install preserves existing sets"
! anarchy-cursors remove "../cursors" || fail "remove refuses paths"
! anarchy-cursors set "../test" || fail "set refuses paths"
echo '<svg' >"$user/test/default.svg.tpl"
! anarchy-theme-set-cursors || fail "malformed selected SVG is rejected"
[[ $(<"$state/cursors.theme") == "Adwaita" ]] || fail "invalid data restores Adwaita"
printf '#!/bin/bash\n[[ $2 == "Test" ]] && echo "$2"\n' >"$tmp/bin/anarchy-menu-select"
chmod +x "$tmp/bin/anarchy-menu-select"
[[ $(anarchy-cursors previews | cut -f1,3) == *$'Kite\t\nTest\tuser'* ]] || fail "previews name each set and mark your own"
anarchy-cursors remove
[[ $(anarchy-cursors current) == "Kite" && ! -e $user/test ]] || fail "remove goes back to the default set"
mkdir "$user/pixel" "$user/pixel-"
printf '#!/bin/bash\necho "Pixel "\n' >"$tmp/bin/anarchy-menu-select"
anarchy-cursors remove
[[ -d $user/pixel && ! -e $user/pixel- ]] || fail "remove deletes the set that was picked"
rmdir "$user/pixel"
! anarchy-cursors remove || fail "remove has nothing to offer without extra sets"
ln -s /etc/passwd "$repo/link"
fixture
! anarchy-cursors install "$repo" || fail "reject repository symlinks"
[[ ! -e $user/test ]] || fail "failed install leaves no set"
pass "git installation, fallback and removal never follow untrusted paths"

mkdir "$user/bad"
cp "$repo/cursors.toml" "$user/bad"
for payload in '<script/>' '<image href="file:///tmp/test"/>' '<path fill="url(http://example.org)" d="M1 1H20V20Z"/>' '<path fill="none" d="M0 0"/>'; do
  printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">%s</svg>\n' "$payload" >"$user/bad/default.svg.tpl"
  ! anarchy-cursors set bad || fail "unsafe or invisible cursor accepted"
done
sed 's/0 0 24 24/0 0 99999 99999/' "$repo/default.svg.tpl" >"$user/bad/default.svg.tpl"
! anarchy-cursors set bad || fail "oversized canvas"
cp "$repo/default.svg.tpl" "$user/bad/"
echo 'default = [24, 1]' >"$user/bad/cursors.toml"
! anarchy-cursors set bad || fail "hotspot outside the canvas"
pass "unsafe SVG, empty frames and bad hotspots are refused"

# Installed themes are offered as they are, and only under plain names.
for name in Plain-Theme "Odd'Name" Broken; do
  mkdir -p "$icons/$name/cursors"
  cp /usr/share/icons/Adwaita/cursors/default "$icons/$name/cursors/"
done
echo Xcur >"$icons/Broken/cursors/default"
printf '#!/bin/bash\n' >"$tmp/bin/anarchy-menu-images"
chmod +x "$tmp/bin/anarchy-menu-images"
listed=$(anarchy-cursors list)
[[ $listed == *"Plain Theme"* && $listed != *Odd* ]] || fail "only plain installed theme names are listed"
! anarchy-cursors set "Odd'Name" || fail "unsafe installed theme name refused"
anarchy-cursors set "Plain Theme"
cp "$ROOT/themes/rose-pine/colors.toml" "$state/theme"
anarchy-theme-set-cursors
[[ $(<"$state/cursors.theme") == "Plain-Theme" && $(anarchy-cursors current) == "Plain Theme" ]] || fail "installed theme is used by name across theme switches"
anarchy-cursors switcher 2>"$tmp/switcher.err"
[[ -s $HOME/.cache/anarchy/cursors-selector/Plain-Theme.png && ! -e $HOME/.cache/anarchy/cursors-selector/Broken.png ]] || fail "installed themes get previews and a corrupt one is skipped"
rm -r "$icons/Plain-Theme" "$icons/Broken"
! anarchy-theme-set-cursors || fail "an uninstalled theme is reported"
[[ $(<"$state/cursors.theme") == "Adwaita" ]] || fail "an uninstalled theme falls back to Adwaita"
pass "installed cursor themes are listed, previewed, kept and dropped safely"

# Every client of a running session is told.
for cmd in hyprctl gsettings dbus-update-activation-environment flatpak xrdb; do
  printf '#!/bin/bash\necho "${0##*/} $* $XCURSOR_THEME" >>"$HOME/calls"\nif [[ $0 == */xrdb ]]; then cat >>"$HOME/calls"; fi\n' >"$tmp/bin/$cmd"
done
chmod +x "$tmp/bin/"*
ANARCHY_THEME_HEADLESS=0 HYPRLAND_INSTANCE_SIGNATURE=stub DBUS_SESSION_BUS_ADDRESS=stub DISPLAY=:stub XCURSOR_SIZE=32 anarchy-cursors set Kite
theme=$(<"$state/cursors.theme")
for route in "hyprctl setcursor $theme 32" "gsettings set org.gnome.desktop.interface cursor-theme $theme" "Xcursor.theme: $theme" "flatpak override --user --env=XCURSOR_THEME=$theme" "dbus-update-activation-environment --systemd"; do
  grep -Fq "$route" "$HOME/calls" || fail "$route"
done
grep -q "hyprctl eval .*fluid = true" "$HOME/calls" || fail "Kite melts"
anarchy-cursors melt off >/dev/null 2>&1
[[ $(anarchy-cursors melt) == "off" ]] || fail "melting can be turned off"
: >"$HOME/calls"
ANARCHY_THEME_HEADLESS=0 HYPRLAND_INSTANCE_SIGNATURE=stub anarchy-cursors set Kite
grep -q "hyprctl eval .*fluid = false" "$HOME/calls" || fail "picking Kite again leaves melting off"
printf '#!/bin/bash\nexit 1\n' >"$tmp/bin/hyprctl"
: >"$HOME/calls"
! ANARCHY_THEME_HEADLESS=0 HYPRLAND_INSTANCE_SIGNATURE=stub DBUS_SESSION_BUS_ADDRESS=stub anarchy-cursors set Kite || fail "a failed live update is reported"
grep -q "cursor-theme $(<"$state/cursors.theme")" "$HOME/calls" || fail "one failing client doesn't stop the rest"
pass "live settings get the rendered cursor"

# A choice about shaking wins over the theme's, which wins over Anarchy's own.
printf '%s\n' '[cursor]' 'size = 3' 'effort = "light"' >"$state/theme/shell.toml"
anarchy-cursors shake size 5.5 >/dev/null 2>&1
[[ $(anarchy-cursors shake) == $'shake: on\nsize: 5.5\neffort: light' ]] || fail "shaking follows the user, then the theme, then Anarchy" "$(anarchy-cursors shake)"
for wrong in "shake size 9" "shake effort huge" "effect spin"; do
  # shellcheck disable=SC2086 # the words are the arguments
  ! anarchy-cursors $wrong >/dev/null 2>&1 || fail "anarchy cursors refuses $wrong"
done
pass "what the cursor does when shaken is the user's, then the theme's, then Anarchy's"

if [[ -f $ROOT/../perk/motion.cpp ]] && command -v g++ >/dev/null; then
  cat >"$tmp/shake.cpp" <<'CPP'
#include "motion.hpp"
#include <cmath>
#include <functional>
#include <iostream>

using namespace Perk;

// Whether a second of a path, a point every 8 ms, is ever taken for a shake.
static bool shaken(std::function<Point(double)> path, double needed = 3.5) {
  Shake shake;
  bool found = false;
  for (int ms = 0; ms < 1000; ms += 8)
    found |= shake.add(Clock::time_point{} + std::chrono::milliseconds(ms), path(ms / 1000.0), needed);
  return found;
}

int main() {
  const auto wave = [](double width, double times) {
    return [=](double t) { return Point{500 + width * std::sin(t * times * 2 * M_PI), 500}; };
  };
  int wrong = 0;
  const auto check = [&](bool ok, const char *what) { if (!ok) std::cout << what << "\n", ++wrong; };
  check(shaken(wave(150, 5)), "a brisk shake is one");
  check(!shaken(wave(150, 1)), "sweeping there and back is not");
  check(!shaken(wave(8, 12)), "a trembling hand is not");
  check(!shaken([](double t) { return Point{t * 1500, 300}; }), "a straight move is not");
  check(!shaken([](double t) { return Point{std::fmod(t * 10, 2) < 1 ? 0.0 : 1500.0, 300}; }), "a pointer put elsewhere is not");
  check(shaken(wave(150, 3), 2.5) && !shaken(wave(150, 3), 5), "a gentle shake counts only when little is needed");
  return wrong;
}
CPP
  g++ -std=c++23 -I"$ROOT/../perk" -o "$tmp/shake" "$tmp/shake.cpp" "$ROOT/../perk/motion.cpp"
  output=$("$tmp/shake") || fail "a shake is told from other movement" "$output"
  pass "a shake is told from other movement"
fi
