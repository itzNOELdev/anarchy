#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mkdir -p "$tmp_dir/data/applications" "$tmp_dir/system/applications" "$tmp_dir/bin"

write_fake_command() {
  local name="$1"
  local prefix="$2"

  cat >"$tmp_dir/bin/$name" <<SCRIPT
#!/bin/bash
printf '%s:%s:%s\\n' '$prefix' "\${REYNARD_REMOVE_NOTIFY:-}" "\$*" >>"\$TEST_LOG"
SCRIPT
  chmod +x "$tmp_dir/bin/$name"
}

write_fake_command reynard-webapp-remove web
write_fake_command reynard-tui-remove tui
write_fake_command reynard-software-progress software

cat >"$tmp_dir/bin/reynard-notification-send" <<'SCRIPT'
#!/bin/bash
printf 'notify::%s\n' "$*" >>"$TEST_LOG"
SCRIPT
chmod +x "$tmp_dir/bin/reynard-notification-send"

cat >"$tmp_dir/bin/update-desktop-database" <<'SCRIPT'
#!/bin/bash
:
SCRIPT
chmod +x "$tmp_dir/bin/update-desktop-database"

cat >"$tmp_dir/bin/rpm" <<'SCRIPT'
#!/bin/bash
if [[ $1 == "-qf" ]]; then
  shift
  while (($#)); do
    case "$1" in
      --qf) shift 2 ;;
      --) shift; break ;;
      *) shift ;;
    esac
  done
  if [[ ${1:-} == */native.desktop ]]; then
    printf 'native-pkg\n'
  fi
fi
SCRIPT
chmod +x "$tmp_dir/bin/rpm"

cat >"$tmp_dir/bin/flatpak" <<'SCRIPT'
#!/bin/bash
if [[ ${1:-} == "info" ]]; then
  [[ ${3:-} == "com.example.App" ]]
  exit $?
fi
exit 1
SCRIPT
chmod +x "$tmp_dir/bin/flatpak"

cat >"$tmp_dir/data/applications/Discord.desktop" <<'DESKTOP'
[Desktop Entry]
Name=Discord
Exec=reynard-launch-webapp https://example.com
DESKTOP

cat >"$tmp_dir/data/applications/Docker.desktop" <<'DESKTOP'
[Desktop Entry]
Name=Docker
Exec=xdg-terminal-exec --app-id=TUI.tile -e lazydocker
DESKTOP

cat >"$tmp_dir/system/applications/native.desktop" <<'DESKTOP'
[Desktop Entry]
Name=Native
Exec=native
DESKTOP

cat >"$tmp_dir/system/applications/com.example.App.desktop" <<'DESKTOP'
[Desktop Entry]
Name=Example App
Exec=flatpak run com.example.App
DESKTOP

cat >"$tmp_dir/data/applications/aliens.desktop" <<'DESKTOP'
[Desktop Entry]
Name=Aliens
Exec=retroarch -L /usr/lib/libretro/fbneo_libretro.so /home/example/Games/roms/fbneo/aliens.zip
DESKTOP

export TEST_LOG="$tmp_dir/log"
export PATH="$tmp_dir/bin:$PATH"
export XDG_DATA_HOME="$tmp_dir/data"
export XDG_DATA_DIRS="$tmp_dir/system"

"$ROOT/bin/reynard-remove-launcher-entry" Discord.desktop Discord
"$ROOT/bin/reynard-remove-launcher-entry" Docker.desktop Docker
if "$ROOT/bin/reynard-remove-launcher-entry" native.desktop Native >/dev/null 2>&1; then
  fail "launcher remove refuses image-owned RPM packages"
fi
pass "launcher remove refuses image-owned RPM packages"
"$ROOT/bin/reynard-remove-launcher-entry" com.example.App.desktop "Example App"
"$ROOT/bin/reynard-remove-launcher-entry" aliens.desktop Aliens

mapfile -t lines <"$TEST_LOG"

[[ ${lines[0]} == "web:false:Discord" ]] || fail "launcher remove routes web apps by desktop name" "${lines[0]}"
pass "launcher remove routes web apps by desktop name"

[[ ${lines[1]} == "tui:false:Docker" ]] || fail "launcher remove routes TUIs by desktop name" "${lines[1]}"
pass "launcher remove routes TUIs by desktop name"

[[ ${lines[2]} == "software::remove com.example.App Example App" ]] || fail "launcher remove takes a Flatpak off in the background" "${lines[2]}"
pass "launcher remove takes a Flatpak off in the background"

[[ ! -e $tmp_dir/data/applications/aliens.desktop ]] || fail "launcher remove deletes user-owned desktop files"
pass "launcher remove deletes user-owned desktop files"

(( ${#lines[@]} == 3 )) || fail "launcher remove does not notify for user-owned desktop files" "$(printf '%s\n' "${lines[@]}")"
pass "launcher remove does not notify for user-owned desktop files"

# An XDG path can contain literal glob characters.
mkdir -p "$tmp_dir/data[1]/applications" "$tmp_dir/data1/applications"
cp "$tmp_dir/system/applications/native.desktop" "$tmp_dir/data1/applications/"
export XDG_DATA_HOME="$tmp_dir/data[1]" XDG_DATA_DIRS="$tmp_dir/data1"
if "$ROOT/bin/reynard-remove-launcher-entry" native.desktop Native >/dev/null 2>&1; then
  fail "a glob in the user path must not match a system directory"
fi
[[ -f $XDG_DATA_DIRS/applications/native.desktop ]] || fail "system entry was deleted"
touch "$XDG_DATA_HOME/applications/local.desktop"
"$ROOT/bin/reynard-remove-launcher-entry" local.desktop Local
[[ ! -e $XDG_DATA_HOME/applications/local.desktop ]] || fail "literal user path was not recognized"
pass "launcher remove compares application directories literally"
export XDG_DATA_HOME="$tmp_dir/data" XDG_DATA_DIRS="$tmp_dir/system"

# Traversal or option-shaped desktop IDs must be rejected before resolving paths.
cat >"$tmp_dir/data/escaped.desktop" <<'DESKTOP'
[Desktop Entry]
Name=Escaped
Exec=reynard-launch-webapp https://example.com
DESKTOP

for bad_id in "../escaped.desktop" "/etc/passwd" "-rf.desktop" ".."; do
  if "$ROOT/bin/reynard-remove-launcher-entry" "$bad_id" Bad >/dev/null 2>&1; then
    fail "launcher remove rejects unsafe desktop id: $bad_id"
  fi
done
[[ -f $tmp_dir/data/escaped.desktop ]] || fail "launcher remove leaves files outside applications/ untouched"
(( ${#lines[@]} == $(wc -l <"$TEST_LOG") )) || fail "rejected desktop IDs do not dispatch removal commands"
pass "launcher remove rejects traversal and option-shaped desktop IDs"
