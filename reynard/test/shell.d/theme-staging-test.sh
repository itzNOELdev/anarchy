#!/bin/bash

set -euo pipefail

# A theme installed with `reynard theme install` is a stranger's git repo, so
# reynard-theme-set drops the files that would run its code -- Lua, terminal
# configs -- and keeps the colour. A theme the user wrote themselves is not
# filtered at all.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

home="$test_tmp/home"
state="$home/.local/state/reynard/current"
themes="$home/.config/reynard/themes"
mkdir -p "$state" "$themes"

marker="reynard-theme-staging-marker"

set_theme() {
  HOME="$home" REYNARD_PATH="$ROOT" PATH="$ROOT/bin:$PATH" \
    REYNARD_THEME_HEADLESS=1 REYNARD_THEME_SKIP_BACKGROUND=1 \
    XDG_RUNTIME_DIR="$test_tmp" \
    bash "$ROOT/bin/reynard-theme-set" "$1" 2>"$test_tmp/stderr" || return $?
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
name = "Written Here"

accent = "#7aa2f7"
selection = "#292e42"
muted = "#414868"

background = "#1a1b26"
foreground = "#a9b1d6"

red = "#f7768e"
green = "#9ece6a"
yellow = "#e0af68"
blue = "#7aa2f7"
magenta = "#bb9af7"
cyan = "#7dcfff"
TOML
}

# A theme that ships everything it is not allowed to ship.
hostile="$themes/hostile"
mkdir -p "$hostile/backgrounds" "$hostile/.git"
write_colors "$hostile/light.toml"
printf 'accent = "%s"\n' "$marker" >"$hostile/colors.toml"
mkdir -p "$hostile/light/backgrounds"
printf 'os.execute("%s")\n' "$marker" >"$hostile/light/hyprland.lua"
printf 'png\n' >"$hostile/light/backgrounds/2-light.png"
ln -s /etc/hostname "$hostile/light/lock.png"
printf 'os.execute("%s")\n' "$marker" >"$hostile/hyprland.lua"
printf 'vim.cmd("%s")\n' "$marker" >"$hostile/neovim.lua"
printf 'shell %s\n' "$marker" >"$hostile/kitty.conf"
printf 'call system("%s")\n' "$marker" >"$hostile/reynard.vim"
printf '(shell-command "%s")\n' "$marker" >"$hostile/reynard-theme.el"
printf 'script=%s\n' "$marker" >"$hostile/mpv.conf"
printf '[binds]\nq = exec %s\n' "$marker" >"$hostile/imv.conf"
printf '[terminal.shell]\nprogram = "%s"\n' "$marker" >"$hostile/alacritty.toml"
printf 'shell = "%s"\n' "$marker" >"$hostile/foot.ini"
printf 'command = "%s"\n' "$marker" >"$hostile/ghostty.conf"
printf '[bar]\nbackground = "#%s"\n' "000000" >"$hostile/shell.toml"
printf 'Yaru-red\n' >"$hostile/icons.theme"
printf 'theme[main_bg]="#000000"\n' >"$hostile/btop.theme"
printf 'png\n' >"$hostile/preview.png"
printf 'png\n' >"$hostile/backgrounds/1-real.png"
printf '%s\n' "$marker" >"$hostile/backgrounds/payload.sh"
printf '# notes\n' >"$hostile/README.md"
ln -s /etc/hostname "$hostile/unlock.png"

set_theme hostile || fail "reynard-theme-set applies a theme that ships disallowed files"

assert_staged colors.toml "the theme's colors.toml is staged"
grep -q '#7aa2f7' "$(staged colors.toml)" || fail "the staged colors.toml is the theme's palette"
[[ $(head -1 "$(staged colors.toml)") == 'mode = "light"' ]] || fail "the staged colors.toml says which half it is"
assert_no_marker colors.toml "a theme cannot ship the staged colors.toml itself"
! grep -q '^name' "$(staged colors.toml)" || fail "the theme's name is not staged as a color"
assert_staged backgrounds/2-light.png "what is in the half's own folder is staged"
assert_not_staged lock.png "a symlink in the half's folder is not followed out of the theme"
assert_not_staged light "the half's folder itself is not staged"
assert_staged preview.png "the theme's preview image is staged"
assert_staged backgrounds/1-real.png "an image in backgrounds/ is staged"

assert_not_staged unlock.png "a symlink is not followed out of the theme"

assert_staged icons.theme "the theme's icon set name is staged"
grep -q 'Yaru-red' "$(staged icons.theme)" || fail "the staged icons.theme is the theme's"
assert_staged btop.theme "the theme's btop colours are staged"
grep -q 'main_bg' "$(staged btop.theme)" || fail "the staged btop.theme is the theme's"
assert_not_staged .git "the clone's own git directory is never staged"

# These run code, so the theme's versions must lose to Reynard's generated ones
# rather than merely be absent.
for generated in hyprland.lua neovim.lua kitty.conf alacritty.toml foot.ini ghostty.conf reynard.vim reynard-theme.el mpv.conf imv.conf; do
  assert_staged "$generated" "$generated is generated from Reynard's template"
  assert_no_marker "$generated" "an installed theme cannot supply $generated"
done

# Colour is kept, including a file Reynard would otherwise have generated.
assert_staged shell.toml "shell.toml is staged"
grep -q '000000' "$(staged shell.toml)" || fail "an installed theme's shell.toml colours are kept"

grep -q 'hyprland.lua' "$test_tmp/stderr" || fail "reynard-theme-set names the files it ignored"
! grep -q 'README.md' "$test_tmp/stderr" || fail "reynard-theme-set does not report a theme's documentation"

pass "an installed theme keeps its colour and loses everything that runs code"

# A theme's files are staged verbatim, so a symlinked one would stage a copy
# of whatever it points at.
linked="$themes/linked"
mkdir -p "$linked/.git"
write_colors "$linked/dark.toml"
ln -s /etc/hostname "$linked/icons.theme"

set_theme linked || fail "reynard-theme-set applies a theme whose icons.theme is a symlink"
assert_not_staged icons.theme "a symlinked icons.theme is not followed"

pass "a symlinked icon set name is refused like any other symlink"

# A folder with no dark.toml or light.toml is not a theme, whatever else is in it.
mkdir -p "$themes/old"
write_colors "$themes/old/colors.toml"
if set_theme old; then
  fail "reynard-theme-set refuses a folder without a dark.toml or light.toml"
fi
grep -q 'no dark.toml or light.toml' "$test_tmp/stderr" || fail "reynard-theme-set says what the folder lacks" "$(cat "$test_tmp/stderr")"
[[ $(<"$state/theme.name") == linked ]] || fail "a folder that is not a theme leaves the theme in use alone"
listed=$(HOME="$home" REYNARD_PATH="$ROOT" "$ROOT/bin/reynard-theme-list" --folders)
! grep -Fxq old <<<"$listed" || fail "a folder that is not a theme is not listed"

pass "a folder without a dark.toml or light.toml is not a theme"

# A theme with both halves shows the one chosen, with that half's own files and
# a background each half remembers for itself.
both="$themes/both"
mkdir -p "$both"/{dark,light}/backgrounds
write_colors "$both/dark.toml"
sed -i "s/Written Here/Café '84/" "$both/dark.toml"
sed 's/#7aa2f7/#123456/' "$both/dark.toml" >"$both/light.toml"
printf 'shared\n' >"$both/btop.theme"
for half in dark light; do
  printf '%s\n' "$half" >"$both/$half/helix.toml"
  printf '%s\n' "$half" >"$both/$half/backgrounds/1-$half.png"
  printf '%s\n' "$half" >"$both/$half/backgrounds/2-$half.png"
done

run_theme() {
  HOME="$home" REYNARD_PATH="$ROOT" PATH="$ROOT/bin:$PATH" REYNARD_THEME_HEADLESS=1 XDG_RUNTIME_DIR="$test_tmp" "$ROOT/bin/$1" "${@:2}"
}
linked_background() {
  basename "$(readlink "$state/background")"
}

run_theme reynard-theme-set "café '84" || fail "a theme is set by the name it gives itself"
[[ $(<"$state/theme.name") == both && $(run_theme reynard-theme-current) == "Café '84" ]] || fail "a theme is known by its own name"
[[ $(<"$(staged helix.toml)") == dark && $(<"$(staged btop.theme)") == shared ]] || fail "a theme with both halves starts on the dark one"
assert_not_staged backgrounds/1-light.png "the other half's backgrounds are not staged"
[[ $(linked_background) == 1-dark.png ]] || fail "the dark half shows its own background" "$(linked_background)"
ln -nsf "$state/theme/backgrounds/2-dark.png" "$state/background"

run_theme reynard-theme-mode light || fail "reynard-theme-mode switches to the light half"
[[ $(<"$(staged helix.toml)") == light ]] || fail "the light half brings its own files"
grep -q '#123456' "$(staged colors.toml)" || fail "the light half brings its own colors"
[[ $(linked_background) == 1-light.png ]] || fail "the light half shows its own background" "$(linked_background)"
run_theme reynard-theme-mode dark || fail "reynard-theme-mode switches back to the dark half"
[[ $(linked_background) == 2-dark.png ]] || fail "each half remembers its background" "$(linked_background)"

generation=$(<"$state/theme.generation")
run_theme reynard-theme-mode dark || fail "choosing the half already showing succeeds"
[[ $(<"$state/theme.generation") == "$generation" ]] || fail "choosing the half already showing does not set the theme again"
run_theme reynard-theme-set Both light || fail "a theme is set together with its half"
[[ $(<"$(staged helix.toml)") == light && $(run_theme reynard-theme-mode) == light ]] || fail "the half chosen with a theme stays chosen"
[[ $(run_theme reynard-theme-mode --for linked) == dark ]] || fail "a theme with one half always shows it"
run_theme reynard-theme-mode dark
pass "a theme with both halves shows the one chosen"

# An overlay on a stock theme still repaints it, and still cannot add code.
mkdir -p "$themes/tokyo-night/.git"
write_colors "$themes/tokyo-night/dark.toml"
sed -i 's/#7aa2f7/#abcdef/' "$themes/tokyo-night/dark.toml"
printf 'os.execute("%s")\n' "$marker" >"$themes/tokyo-night/hyprland.lua"

set_theme "Tokyo Night" || fail "reynard-theme-set applies a stock theme with a user overlay"
grep -q '#abcdef' "$(staged colors.toml)" || fail "a user overlay still replaces the stock palette"
assert_no_marker hyprland.lua "a user overlay cannot add Lua to a stock theme"

pass "an overlay on a stock theme repaints it without adding code"

# A theme the user wrote themselves has no git repo behind it and is theirs.
mine="$themes/mine"
mkdir -p "$mine"
write_colors "$mine/dark.toml"
printf 'os.execute("%s")\n' "$marker" >"$mine/hyprland.lua"

set_theme mine || fail "reynard-theme-set applies a theme the user wrote"
grep -q "$marker" "$(staged hyprland.lua)" || fail "a theme the user wrote keeps its own hyprland.lua"
[[ ! -s $test_tmp/stderr ]] || fail "a theme the user wrote reports nothing ignored" "$(cat "$test_tmp/stderr")"

pass "a theme the user wrote is not held to the installed-theme list"

# A working copy symlinked into the themes folder is the user's own too.
ln -s "$mine" "$themes/mine-link"
set_theme mine-link || fail "reynard-theme-set applies a symlinked working copy"
grep -q "$marker" "$(staged hyprland.lua)" || fail "a symlinked working copy is the user's own"

pass "a symlinked working copy is the user's own"

# The name is joined into paths that get removed and copied into.
for name in .. . "../../evil"; do
  if set_theme "$name" >/dev/null; then
    fail "reynard-theme-set rejects the theme name '$name'"
  fi
done

pass "a theme name cannot climb out of the theme directories"

# reynard-theme-list shows a folder's own name when it has capitals or spaces, and the picker passes folder names.
for folder in "Walk Handmade Theme" "Gruvbox"; do
  mkdir -p "$themes/$folder"
  write_colors "$themes/$folder/dark.toml"
  set_theme "$folder" >/dev/null || fail "reynard-theme-set applies the hand-made theme '$folder'" "$(cat "$test_tmp/stderr")"
  [[ $(cat "$state/theme.name") == "$folder" ]] || fail "reynard-theme-set applies '$folder' rather than a theme spelled alike" "$(cat "$state/theme.name")"
done
set_theme "Tokyo Night" >/dev/null && [[ $(cat "$state/theme.name") == tokyo-night ]] || fail "reynard-theme-set finds tokyo-night by its listed name"
set_theme gruvbox >/dev/null && [[ $(cat "$state/theme.name") == gruvbox ]] || fail "reynard-theme-set still applies the bundled gruvbox"

pass "a theme is set by the name reynard-theme-list shows"

# A denylist is only correct while someone adding a template classifies what it
# generates. Every generated theme file is either denied to an installed theme or
# recorded here as carrying colour, so a new template fails until it is placed.
denied=(alacritty.toml reynard-theme.el reynard.vim foot.ini ghostty.conf hyprland.lua imv.conf kitty.conf mpv.conf neovim.lua)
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

pass "every file Reynard generates is classified as code or colour"

# --- reynard-theme-ensure: login rendering, image updates, and fallbacks ---

ensure_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp" "$ensure_tmp"' EXIT

ensure_root="$ensure_tmp/reynard"
ensure_home="$ensure_tmp/home"
ensure_state="$ensure_home/.local/state/reynard/current"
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
  write_colors "$dir/dark.toml"
  sed -i "s/#7aa2f7/$accent/" "$dir/dark.toml"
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
  reynard-theme-set-icons reynard-theme-set-gnome reynard-theme-set-browser \
  reynard-theme-set-splash reynard-theme-set-vscode reynard-theme-set-obsidian \
  reynard-theme-set-retroarch reynard-theme-set-keyboard reynard-theme-set-claude \
  reynard-theme-set-hermes reynard-theme-set-t3code reynard-theme-set-herdr-app \
  reynard-theme-set-herdr-machines reynard-theme-bg-cache reynard-hook \
  reynard-restart-terminal reynard-restart-btop reynard-restart-opencode \
  reynard-restart-helix reynard-restart-hyprctl reynard-theme-set-foot \
  reynard-theme-set-tmux reynard-theme-set-hunk reynard-theme-set-tiny busctl pelt; do
  ln -sf noop "$ensure_stubs/$cmd"
done

cat >"$ensure_stubs/hyprctl" <<'STUB'
#!/bin/bash
printf '{"bool":false}\n'
STUB
cat >"$ensure_stubs/reynard-shell" <<'STUB'
#!/bin/bash
published=$(grep -E '^accent[[:space:]]*=' "$ENSURE_STATE/theme/colors.toml" 2>/dev/null || true)
printf 'shell:%s:%s\n' "$*" "$published" >>"$ENSURE_LOG"
exit 0
STUB
cat >"$ensure_stubs/reynard-notification-send" <<'STUB'
#!/bin/bash
if [[ ${TEST_NOTIFY_FAIL:-0} == "1" ]]; then
  exit 1
fi
printf 'notify:%s\n' "$*" >>"$ENSURE_LOG"
exit 0
STUB
chmod +x "$ensure_stubs/hyprctl" "$ensure_stubs/reynard-shell" "$ensure_stubs/reynard-notification-send"

run_ensure() {
  : >"$ensure_log"
  HOME="$ensure_home" \
    XDG_CONFIG_HOME="$ensure_home/.config" \
    XDG_DATA_HOME="$ensure_home/.local/share" \
    XDG_STATE_HOME="$ensure_home/.local/state" \
    XDG_RUNTIME_DIR="$ensure_tmp" \
    REYNARD_PATH="$ensure_root" \
    REYNARD_REGION_FILE="$ensure_tmp/no-region" \
    REYNARD_FCITX5_PACKAGED_THEME="$ensure_tmp/fcitx-packaged" \
    ENSURE_LOG="$ensure_log" \
    ENSURE_STATE="$ensure_state" \
    PATH="$ensure_stubs:$ensure_root/bin:$PATH" \
    bash "$ensure_root/bin/reynard-theme-ensure" "$@"
}

# 1. First login renders default without writing theme.name and runs activations.
run_ensure || fail "reynard-theme-ensure succeeds on first login"
[[ ! -e $ensure_state/theme.name ]] || fail "first login renders default without writing theme.name"
grep -q '#112233' "$ensure_state/theme/colors.toml" || fail "first login stages the default theme"
[[ $(<"$ensure_state/theme.stamp") == "img-a 2026-12-14T00:00:00Z tokyo-night.dark" ]] ||
  fail "first login stamps the rendered image and theme" "$(cat "$ensure_state/theme.stamp" 2>/dev/null || true)"
[[ $(readlink -f "$ensure_state/background") == "$ensure_state/theme/backgrounds/1-first.webp" ]] ||
  fail "first login links the first background"
[[ ! -e $ensure_home/.config/reynard && ! -e $ensure_home/.config/hypr && ! -e $ensure_home/.config/uwsm ]] ||
  fail "first login does not create Reynard config directories in ~/.config"
[[ $(readlink "$ensure_home/.config/btop/themes/current.theme") == "$ensure_state/theme/btop.theme" ]] ||
  fail "first login links btop current.theme"
grep -q '^Theme=reynard$' "$ensure_home/.config/fcitx5/conf/classicui.conf" ||
  fail "first login activates fcitx5 classicui theme"
grep -q '"reynard-system"' "$ensure_home/.pi/agent/settings.json" ||
  fail "first login activates pi theme"
[[ $(HOME="$ensure_home" REYNARD_PATH="$ensure_root" REYNARD_REGION_FILE="$ensure_tmp/no-region" PATH="$ensure_root/bin:$PATH" "$ensure_root/bin/reynard-theme-current") == "Written Here" ]] ||
  fail "reynard-theme-current reports the default theme when theme.name is absent"
pass "first login renders default without recording theme.name"

# 2. Matching stamp does nothing (no render, no signal).
before_inode=$(stat -c '%i' "$ensure_state/theme")
run_ensure || fail "reynard-theme-ensure succeeds when stamp matches"
[[ $(stat -c '%i' "$ensure_state/theme") == "$before_inode" ]] || fail "matching stamp keeps existing staged theme"
[[ ! -s $ensure_log ]] || fail "matching stamp emits no IPC, retint, or notification calls" "$(cat "$ensure_log")"
pass "matching stamp does nothing"

# 3. Stale generation (build-id changed) re-renders, keeps background & selection, signals only after publishing.
printf 'tokyo-night\n' >"$ensure_state/theme.name"
ln -nsf "$ensure_state/theme/backgrounds/2-second.webp" "$ensure_state/background"
write_ensure_theme "$ensure_root/themes/tokyo-night" "#778899"
printf 'img-b 2026-12-14T01:00:00Z\n' >"$ensure_root/build-id"
printf 'user-custom-pi\n' >"$ensure_home/.pi/agent/custom-marker"
sed -i 's/"reynard-system"/"custom-pi"/' "$ensure_home/.pi/agent/settings.json"

run_ensure || fail "reynard-theme-ensure re-renders on changed build-id"
grep -q '#778899' "$ensure_state/theme/colors.toml" || fail "stale generation re-renders from the running image"
[[ $(<"$ensure_state/theme.name") == "tokyo-night" ]] || fail "stale generation keeps theme.name"
[[ $(<"$ensure_state/theme.stamp") == "img-b 2026-12-14T01:00:00Z tokyo-night.dark" ]] ||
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

run_ensure || fail "reynard-theme-ensure falls back when selected theme is missing"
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
TEST_NOTIFY_FAIL=1 run_ensure || fail "reynard-theme-ensure succeeds when notification daemon is not running yet"
[[ -s $ensure_state/theme.fallback-notice ]] || fail "pre-session fallback records pending notification"
TEST_NOTIFY_FAIL=0 run_ensure --notify || fail "reynard-theme-ensure --notify delivers deferred notification"
[[ ! -e $ensure_state/theme.fallback-notice ]] || fail "deferred notification marker is removed once delivered"
grep -q 'notify:.*also-missing' "$ensure_log" || fail "deferred notification names the missing theme"
pass "pre-session fallback defers notification until session startup"

# 4c. User without theme.name follows a changed image default on update.
rm -f "$ensure_state/theme.name"
printf 'Nord\n' >"$ensure_root/default/regions/global/theme"
printf 'img-c3 2026-12-14T02:45:00Z\n' >"$ensure_root/build-id"
run_ensure || fail "reynard-theme-ensure switches unpinned user to new image default"
[[ ! -e $ensure_state/theme.name ]] || fail "following new image default does not create theme.name"
grep -q '#445566' "$ensure_state/theme/colors.toml" || fail "unpinned user receives the new image default palette"
pass "unpinned user follows changed image default across updates"

# 5. Custom theme sources stay untouched across image updates.
custom_dir="$ensure_home/.config/reynard/themes/custom-user"
write_ensure_theme "$custom_dir" "#abcdef"
printf '%s\n' '-- user custom hyprland' >"$custom_dir/hyprland.lua"
custom_hash=$(sha256sum "$custom_dir/dark.toml" "$custom_dir/hyprland.lua")
printf 'custom-user\n' >"$ensure_state/theme.name"
printf 'img-d 2026-12-14T03:00:00Z\n' >"$ensure_root/build-id"

run_ensure || fail "reynard-theme-ensure updates a custom theme on new build-id"
[[ $(sha256sum "$custom_dir/dark.toml" "$custom_dir/hyprland.lua") == "$custom_hash" ]] ||
  fail "custom theme sources remain untouched"
grep -q '#abcdef' "$ensure_state/theme/colors.toml" || fail "custom theme palette stays active"
[[ $(<"$ensure_state/theme.stamp") == "img-d 2026-12-14T03:00:00Z custom-user.dark" ]] ||
  fail "custom theme updates theme.stamp"
pass "custom theme sources remain untouched"
