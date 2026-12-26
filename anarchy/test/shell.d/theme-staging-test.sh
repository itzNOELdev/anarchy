#!/bin/bash

set -euo pipefail

# A theme installed with `anarchy theme install` is a stranger's git repo, so
# anarchy-theme-set drops the files that would run its code -- Lua, terminal
# configs, vscode.json -- and keeps the colour. A theme the user wrote themselves
# is not filtered at all.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

home="$test_tmp/home"
state="$home/.local/state/anarchy/current"
themes="$home/.config/anarchy/themes"
mkdir -p "$state" "$themes"

marker="anarchy-theme-staging-marker"

set_theme() {
  HOME="$home" ANARCHY_PATH="$ROOT" PATH="$ROOT/bin:$PATH" \
    ANARCHY_THEME_HEADLESS=1 ANARCHY_THEME_SKIP_BACKGROUND=1 \
    XDG_RUNTIME_DIR="$test_tmp" \
    bash "$ROOT/bin/anarchy-theme-set" "$1" 2>"$test_tmp/stderr" || return $?
}

staged() {
  printf '%s' "$state/theme/$1"
}

assert_staged() {
  [[ -f $(staged "$1") ]] || fail "$2"
}

assert_not_staged() {
  [[ ! -e $(staged "$1") ]] || fail "$2"
}

assert_no_marker() {
  ! grep -q "$marker" "$(staged "$1")" || fail "$2"
}

write_colors() {
  cat >"$1" <<TOML
mode = "light"

accent = "#7aa2f7"
selection = "#292e42"
muted = "#414868"

background = "#1a1b26"
foreground = "#a9b1d6"

color0 = "#1a1b26"
color1 = "#f7768e"
color2 = "#9ece6a"
color3 = "#e0af68"
color4 = "#7aa2f7"
color5 = "#bb9af7"
color6 = "#7dcfff"
color7 = "#a9b1d6"
TOML
}

# A theme that ships everything it is not allowed to ship.
hostile="$themes/hostile"
mkdir -p "$hostile/backgrounds" "$hostile/.git"
write_colors "$hostile/colors.toml"
touch "$hostile/light.mode"
printf 'os.execute("%s")\n' "$marker" >"$hostile/hyprland.lua"
printf 'vim.cmd("%s")\n' "$marker" >"$hostile/neovim.lua"
printf 'shell %s\n' "$marker" >"$hostile/kitty.conf"
printf 'call system("%s")\n' "$marker" >"$hostile/anarchy.vim"
printf '(shell-command "%s")\n' "$marker" >"$hostile/anarchy-theme.el"
printf 'script=%s\n' "$marker" >"$hostile/mpv.conf"
printf '[binds]\nq = exec %s\n' "$marker" >"$hostile/imv.conf"
printf '[terminal.shell]\nprogram = "%s"\n' "$marker" >"$hostile/alacritty.toml"
printf 'shell = "%s"\n' "$marker" >"$hostile/foot.ini"
printf 'command = "%s"\n' "$marker" >"$hostile/ghostty.conf"
printf '[bar]\nbackground = "#%s"\n' "000000" >"$hostile/shell.toml"
printf '{}\n' >"$hostile/vscode.json"
printf 'Yaru-red\n' >"$hostile/icons.theme"
printf 'theme[main_bg]="#000000"\n' >"$hostile/btop.theme"
printf 'png\n' >"$hostile/preview.png"
printf 'png\n' >"$hostile/backgrounds/1-real.png"
printf '%s\n' "$marker" >"$hostile/backgrounds/payload.sh"
printf '# notes\n' >"$hostile/README.md"
ln -s /etc/hostname "$hostile/unlock.png"

set_theme hostile || fail "anarchy-theme-set applies a theme that ships disallowed files"

assert_staged colors.toml "the theme's colors.toml is staged"
grep -q '#7aa2f7' "$(staged colors.toml)" || fail "the staged colors.toml is the theme's palette"
assert_staged light.mode "the light mode marker is staged"
assert_staged preview.png "the theme's preview image is staged"
assert_staged backgrounds/1-real.png "an image in backgrounds/ is staged"

assert_not_staged unlock.png "a symlink is not followed out of the theme"
assert_not_staged vscode.json "vscode.json names an extension to install and is not staged"

assert_staged icons.theme "the theme's icon set name is staged"
grep -q 'Yaru-red' "$(staged icons.theme)" || fail "the staged icons.theme is the theme's"
assert_staged btop.theme "the theme's btop colours are staged"
grep -q 'main_bg' "$(staged btop.theme)" || fail "the staged btop.theme is the theme's"
assert_not_staged .git "the clone's own git directory is never staged"

# These run code, so the theme's versions must lose to Anarchy's generated ones
# rather than merely be absent.
for generated in hyprland.lua neovim.lua kitty.conf alacritty.toml foot.ini ghostty.conf anarchy.vim anarchy-theme.el mpv.conf imv.conf; do
  assert_staged "$generated" "$generated is generated from Anarchy's template"
  assert_no_marker "$generated" "an installed theme cannot supply $generated"
done

# Colour is kept, including a file Anarchy would otherwise have generated.
assert_staged shell.toml "shell.toml is staged"
grep -q '000000' "$(staged shell.toml)" || fail "an installed theme's shell.toml colours are kept"

grep -q 'hyprland.lua' "$test_tmp/stderr" || fail "anarchy-theme-set names the files it ignored"
! grep -q 'README.md' "$test_tmp/stderr" || fail "anarchy-theme-set does not report a theme's documentation"

pass "an installed theme keeps its colour and loses everything that runs code"

# A theme's files are staged verbatim, so a symlinked one would stage a copy
# of whatever it points at.
linked="$themes/linked"
mkdir -p "$linked/.git"
write_colors "$linked/colors.toml"
ln -s /etc/hostname "$linked/icons.theme"

set_theme linked || fail "anarchy-theme-set applies a theme whose icons.theme is a symlink"
assert_not_staged icons.theme "a symlinked icons.theme is not followed"

pass "a symlinked icon set name is refused like any other symlink"

# A theme predating colors.toml still gets a palette, without its alacritty.toml
# reaching the staged theme.
legacy="$themes/legacy"
mkdir -p "$legacy/.git"
cat >"$legacy/alacritty.toml" <<TOML
[terminal.shell]
program = "$marker"

[colors.primary]
background = "#102030"
foreground = "#a0b0c0"

[colors.normal]
black = "#102030"
red = "#ff0000"
green = "#00ff00"
yellow = "#ffff00"
blue = "#0000ff"
magenta = "#ff00ff"
cyan = "#00ffff"
white = "#a0b0c0"
TOML

set_theme legacy || fail "anarchy-theme-set applies a theme that only ships alacritty.toml"
assert_staged colors.toml "a legacy theme's palette is recovered from its alacritty.toml"
grep -q '#102030' "$(staged colors.toml)" || fail "the recovered palette is the theme's"
assert_no_marker alacritty.toml "a legacy theme's alacritty.toml is not staged"

pass "a theme older than colors.toml keeps its palette and loses its terminal config"

# An overlay on a stock theme still repaints it, and still cannot add code.
mkdir -p "$themes/tokyo-night/.git"
write_colors "$themes/tokyo-night/colors.toml"
sed -i 's/#7aa2f7/#abcdef/' "$themes/tokyo-night/colors.toml"
printf 'os.execute("%s")\n' "$marker" >"$themes/tokyo-night/hyprland.lua"

set_theme "Tokyo Night" || fail "anarchy-theme-set applies a stock theme with a user overlay"
grep -q '#abcdef' "$(staged colors.toml)" || fail "a user overlay still replaces the stock palette"
assert_no_marker hyprland.lua "a user overlay cannot add Lua to a stock theme"

pass "an overlay on a stock theme repaints it without adding code"

# A theme the user wrote themselves has no git repo behind it and is theirs.
mine="$themes/mine"
mkdir -p "$mine"
write_colors "$mine/colors.toml"
printf 'os.execute("%s")\n' "$marker" >"$mine/hyprland.lua"
printf '{"name":"Mine","extension":"pub.ext"}\n' >"$mine/vscode.json"

set_theme mine || fail "anarchy-theme-set applies a theme the user wrote"
grep -q "$marker" "$(staged hyprland.lua)" || fail "a theme the user wrote keeps its own hyprland.lua"
assert_staged vscode.json "a theme the user wrote keeps every file it ships"
[[ ! -s $test_tmp/stderr ]] || fail "a theme the user wrote reports nothing ignored" "$(cat "$test_tmp/stderr")"

pass "a theme the user wrote is not held to the installed-theme list"

# A working copy symlinked into the themes folder is the user's own too.
ln -s "$mine" "$themes/mine-link"
set_theme mine-link || fail "anarchy-theme-set applies a symlinked working copy"
grep -q "$marker" "$(staged hyprland.lua)" || fail "a symlinked working copy is the user's own"

pass "a symlinked working copy is the user's own"

# The name is joined into paths that get removed and copied into.
for name in .. . "../../evil"; do
  if set_theme "$name" >/dev/null; then
    fail "anarchy-theme-set rejects the theme name '$name'"
  fi
done

pass "a theme name cannot climb out of the theme directories"

# anarchy-theme-list shows a folder's own name when it has capitals or spaces, and the picker passes folder names.
for folder in "Walk Handmade Theme" "Gruvbox"; do
  mkdir -p "$themes/$folder"
  write_colors "$themes/$folder/colors.toml"
  set_theme "$folder" >/dev/null || fail "anarchy-theme-set applies the hand-made theme '$folder'" "$(cat "$test_tmp/stderr")"
  [[ $(cat "$state/theme.name") == "$folder" ]] || fail "anarchy-theme-set applies '$folder' rather than a theme spelled alike" "$(cat "$state/theme.name")"
done
set_theme "Tokyo Night" >/dev/null && [[ $(cat "$state/theme.name") == tokyo-night ]] || fail "anarchy-theme-set finds tokyo-night by its listed name"
set_theme gruvbox >/dev/null && [[ $(cat "$state/theme.name") == gruvbox ]] || fail "anarchy-theme-set still applies the bundled gruvbox"

pass "a theme is set by the name anarchy-theme-list shows"

# A denylist is only correct while someone adding a template classifies what it
# generates. Every generated theme file is either denied to an installed theme or
# recorded here as carrying colour, so a new template fails until it is placed.
denied=(alacritty.toml anarchy-theme.el anarchy.vim foot.ini ghostty.conf hyprland.lua imv.conf kitty.conf mpv.conf neovim.lua vscode.json)
colour_only=(btop.theme chromium.theme claude.json fcitx5-theme.conf firefox.css gtk3.css gtk4.css helix.toml heroic.css herdr-app.json hermes.yaml keyboard.rgb lure.css obs.ovt obsidian.css pi.json qtengine.colors shell.toml sublime.tmTheme t3code.css t3code.json vscode-theme.json yazi.toml zed.json zen.css)

for tpl in "$ROOT"/default/themed/*.tpl; do
  generated=$(basename "$tpl" .tpl)
  classified=""

  for name in "${denied[@]}" "${colour_only[@]}"; do
    if [[ $generated == "$name" ]]; then
      classified=1
      break
    fi
  done

  [[ -n $classified ]] ||
    fail "every generated theme file is classified as code or colour" \
      "$generated has a template but is in neither list in $(basename "$0"); decide whether an installed theme may ship it"
done

pass "every file Anarchy generates is classified as code or colour"

# --- anarchy-theme-ensure: login rendering, image updates, and fallbacks ---

ensure_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp" "$ensure_tmp"' EXIT

ensure_root="$ensure_tmp/anarchy"
ensure_home="$ensure_tmp/home"
ensure_state="$ensure_home/.local/state/anarchy/current"
ensure_stubs="$ensure_tmp/stubs"
ensure_log="$ensure_tmp/calls.log"
mkdir -p "$ensure_root/default/regions/global" "$ensure_root/themes" "$ensure_home" "$ensure_stubs"

ln -s "$ROOT/bin" "$ensure_root/bin"
ln -s "$ROOT/default/themed" "$ensure_root/default/themed"
ln -s "$ROOT/default/helpers" "$ensure_root/default/helpers"
ln -s "$ROOT/icons" "$ensure_root/icons"
printf 'Tokyo Night\n' >"$ensure_root/default/regions/global/theme"
printf 'img-a 2026-12-14T00:00:00Z\n' >"$ensure_root/build-id"

write_ensure_theme() {
  local dir="$1" accent="$2"
  mkdir -p "$dir/backgrounds"
  write_colors "$dir/colors.toml"
  sed -i "s/#7aa2f7/$accent/" "$dir/colors.toml"
  printf 'still-1-%s\n' "$accent" >"$dir/backgrounds/1-first.webp"
  printf 'still-2-%s\n' "$accent" >"$dir/backgrounds/2-second.webp"
}

write_ensure_theme "$ensure_root/themes/tokyo-night" "#112233"
write_ensure_theme "$ensure_root/themes/nord" "#445566"

mkdir -p "$ensure_tmp/fcitx-packaged"
printf '<svg/>\n' >"$ensure_tmp/fcitx-packaged/arrow.svg"

cat >"$ensure_stubs/noop" <<'STUB'
#!/bin/bash
printf '%s\n' "${0##*/}" >>"$ENSURE_LOG"
exit 0
STUB
chmod +x "$ensure_stubs/noop"

for cmd in \
  anarchy-theme-set-icons anarchy-theme-set-gnome anarchy-theme-set-browser \
  anarchy-theme-set-splash anarchy-theme-set-vscode anarchy-theme-set-obsidian \
  anarchy-theme-set-retroarch anarchy-theme-set-keyboard anarchy-theme-set-claude \
  anarchy-theme-set-hermes anarchy-theme-set-t3code anarchy-theme-set-herdr-app \
  anarchy-theme-set-herdr-machines anarchy-theme-bg-cache anarchy-hook \
  anarchy-restart-terminal anarchy-restart-btop anarchy-restart-opencode \
  anarchy-restart-helix anarchy-restart-hyprctl anarchy-theme-set-foot \
  anarchy-theme-set-tmux anarchy-theme-set-hunk anarchy-theme-set-tiny busctl pelt; do
  ln -sf noop "$ensure_stubs/$cmd"
done

cat >"$ensure_stubs/hyprctl" <<'STUB'
#!/bin/bash
printf '{"bool":false}\n'
STUB
cat >"$ensure_stubs/anarchy-shell" <<'STUB'
#!/bin/bash
published=$(grep -E '^accent[[:space:]]*=' "$ENSURE_STATE/theme/colors.toml" 2>/dev/null || true)
printf 'shell:%s:%s\n' "$*" "$published" >>"$ENSURE_LOG"
exit 0
STUB
cat >"$ensure_stubs/anarchy-notification-send" <<'STUB'
#!/bin/bash
if [[ ${TEST_NOTIFY_FAIL:-0} == "1" ]]; then
  exit 1
fi
printf 'notify:%s\n' "$*" >>"$ENSURE_LOG"
exit 0
STUB
chmod +x "$ensure_stubs/hyprctl" "$ensure_stubs/anarchy-shell" "$ensure_stubs/anarchy-notification-send"

run_ensure() {
  : >"$ensure_log"
  HOME="$ensure_home" \
    XDG_CONFIG_HOME="$ensure_home/.config" \
    XDG_DATA_HOME="$ensure_home/.local/share" \
    XDG_STATE_HOME="$ensure_home/.local/state" \
    XDG_RUNTIME_DIR="$ensure_tmp" \
    ANARCHY_PATH="$ensure_root" \
    ANARCHY_REGION_FILE="$ensure_tmp/no-region" \
    ANARCHY_FCITX5_PACKAGED_THEME="$ensure_tmp/fcitx-packaged" \
    ENSURE_LOG="$ensure_log" \
    ENSURE_STATE="$ensure_state" \
    PATH="$ensure_stubs:$ensure_root/bin:$PATH" \
    bash "$ensure_root/bin/anarchy-theme-ensure" "$@"
}

# 1. First login renders default without writing theme.name and runs activations.
mkdir -p "$ensure_home/.config/qtengine"
printf '{"theme":{"iconTheme":"Breeze"}}\n' >"$ensure_home/.config/qtengine/config.json"

run_ensure || fail "anarchy-theme-ensure succeeds on first login"
[[ ! -e $ensure_state/theme.name ]] || fail "first login renders default without writing theme.name"
grep -q '#112233' "$ensure_state/theme/colors.toml" || fail "first login stages the default theme"
[[ $(<"$ensure_state/theme.stamp") == "img-a 2026-12-14T00:00:00Z tokyo-night" ]] ||
  fail "first login stamps the rendered image and theme" "$(cat "$ensure_state/theme.stamp" 2>/dev/null || true)"
[[ $(readlink -f "$ensure_state/background") == "$ensure_state/theme/backgrounds/1-first.webp" ]] ||
  fail "first login links the first background"
[[ ! -e $ensure_home/.config/anarchy && ! -e $ensure_home/.config/hypr && ! -e $ensure_home/.config/uwsm ]] ||
  fail "first login does not create Anarchy config directories in ~/.config"
[[ $(readlink "$ensure_home/.config/btop/themes/current.theme") == "$ensure_state/theme/btop.theme" ]] ||
  fail "first login links btop current.theme"
grep -q '^Theme=anarchy$' "$ensure_home/.config/fcitx5/conf/classicui.conf" ||
  fail "first login activates fcitx5 classicui theme"
grep -q '"anarchy-system"' "$ensure_home/.pi/agent/settings.json" ||
  fail "first login activates pi theme"
grep -q '"breeze"' "$ensure_home/.config/qtengine/config.json" ||
  fail "first login sets qtengine icon theme"
[[ $(HOME="$ensure_home" ANARCHY_PATH="$ensure_root" ANARCHY_REGION_FILE="$ensure_tmp/no-region" "$ensure_root/bin/anarchy-theme-current") == "Tokyo Night" ]] ||
  fail "anarchy-theme-current reports the default theme when theme.name is absent"
pass "first login renders default without recording theme.name"

# 2. Matching stamp does nothing (no render, no signal).
before_inode=$(stat -c '%i' "$ensure_state/theme")
run_ensure || fail "anarchy-theme-ensure succeeds when stamp matches"
[[ $(stat -c '%i' "$ensure_state/theme") == "$before_inode" ]] || fail "matching stamp keeps existing staged theme"
[[ ! -s $ensure_log ]] || fail "matching stamp emits no IPC, retint, or notification calls" "$(cat "$ensure_log")"
pass "matching stamp does nothing"

# 3. Stale generation (build-id changed) re-renders, keeps background & selection, signals only after publishing.
printf 'tokyo-night\n' >"$ensure_state/theme.name"
ln -nsf "$ensure_state/theme/backgrounds/2-second.webp" "$ensure_state/background"
write_ensure_theme "$ensure_root/themes/tokyo-night" "#778899"
printf 'img-b 2026-12-14T01:00:00Z\n' >"$ensure_root/build-id"
printf 'user-custom-pi\n' >"$ensure_home/.pi/agent/custom-marker"
sed -i 's/"anarchy-system"/"custom-pi"/' "$ensure_home/.pi/agent/settings.json"

run_ensure || fail "anarchy-theme-ensure re-renders on changed build-id"
grep -q '#778899' "$ensure_state/theme/colors.toml" || fail "stale generation re-renders from the running image"
[[ $(<"$ensure_state/theme.name") == "tokyo-night" ]] || fail "stale generation keeps theme.name"
[[ $(<"$ensure_state/theme.stamp") == "img-b 2026-12-14T01:00:00Z tokyo-night" ]] ||
  fail "stale generation updates theme.stamp"
[[ $(readlink -f "$ensure_state/background") == "$ensure_state/theme/backgrounds/2-second.webp" ]] ||
  fail "stale generation preserves the active wallpaper instead of cycling"
grep -q 'shell:.*#778899' "$ensure_log" ||
  fail "subscribers are signaled only after the new theme is published" "$(cat "$ensure_log")"
grep -q '"custom-pi"' "$ensure_home/.pi/agent/settings.json" ||
  fail "re-rendering on update does not overwrite existing user pi theme choice"
pass "stale generation re-renders and signals only after publishing"

# 4. Missing built-in theme falls back visibly while keeping theme.name.
printf 'retired-theme\n' >"$ensure_state/theme.name"
printf 'img-c 2026-12-14T02:00:00Z\n' >"$ensure_root/build-id"

run_ensure || fail "anarchy-theme-ensure falls back when selected theme is missing"
[[ $(<"$ensure_state/theme.name") == "retired-theme" ]] || fail "missing theme fallback preserves theme.name"
grep -q '#778899' "$ensure_state/theme/colors.toml" || fail "missing theme fallback renders the default theme"
grep -q 'notify:.*retired-theme' "$ensure_log" || fail "missing theme fallback sends a notification" "$(cat "$ensure_log")"
# Second run on the same image should be a no-op once fallback was handled.
run_ensure || fail "repeat run after fallback succeeds"
[[ ! -s $ensure_log ]] || fail "repeat run on same image does not re-render or spam notifications" "$(cat "$ensure_log")"
pass "missing built-in theme falls back visibly and keeps theme.name"

# 4b. When no notification daemon is up yet (pre-session), fallback defers notice to --notify.
printf 'also-missing\n' >"$ensure_state/theme.name"
printf 'img-c2 2026-12-14T02:30:00Z\n' >"$ensure_root/build-id"
TEST_NOTIFY_FAIL=1 run_ensure || fail "anarchy-theme-ensure succeeds when notification daemon is not running yet"
[[ -s $ensure_state/theme.fallback-notice ]] || fail "pre-session fallback records pending notification"
TEST_NOTIFY_FAIL=0 run_ensure --notify || fail "anarchy-theme-ensure --notify delivers deferred notification"
[[ ! -e $ensure_state/theme.fallback-notice ]] || fail "deferred notification marker is removed once delivered"
grep -q 'notify:.*also-missing' "$ensure_log" || fail "deferred notification names the missing theme"
pass "pre-session fallback defers notification until session startup"

# 4c. User without theme.name follows a changed image default on update.
rm -f "$ensure_state/theme.name"
printf 'Nord\n' >"$ensure_root/default/regions/global/theme"
printf 'img-c3 2026-12-14T02:45:00Z\n' >"$ensure_root/build-id"
run_ensure || fail "anarchy-theme-ensure switches unpinned user to new image default"
[[ ! -e $ensure_state/theme.name ]] || fail "following new image default does not create theme.name"
grep -q '#445566' "$ensure_state/theme/colors.toml" || fail "unpinned user receives the new image default palette"
pass "unpinned user follows changed image default across updates"

# 5. Custom theme sources stay untouched across image updates.
custom_dir="$ensure_home/.config/anarchy/themes/custom-user"
write_ensure_theme "$custom_dir" "#abcdef"
printf '%s\n' '-- user custom hyprland' >"$custom_dir/hyprland.lua"
custom_hash=$(sha256sum "$custom_dir/colors.toml" "$custom_dir/hyprland.lua")
printf 'custom-user\n' >"$ensure_state/theme.name"
printf 'img-d 2026-12-14T03:00:00Z\n' >"$ensure_root/build-id"

run_ensure || fail "anarchy-theme-ensure updates a custom theme on new build-id"
[[ $(sha256sum "$custom_dir/colors.toml" "$custom_dir/hyprland.lua") == "$custom_hash" ]] ||
  fail "custom theme sources remain untouched"
grep -q '#abcdef' "$ensure_state/theme/colors.toml" || fail "custom theme palette stays active"
[[ $(<"$ensure_state/theme.stamp") == "img-d 2026-12-14T03:00:00Z custom-user" ]] ||
  fail "custom theme updates theme.stamp"
pass "custom theme sources remain untouched"
