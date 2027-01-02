#!/bin/bash

source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

home="$tmpdir/home"
reynard_path="$tmpdir/reynard"

mkdir -p "$home/.config/hypr" "$reynard_path/config/hypr"

cat >"$reynard_path/config/hypr/bindings.lua" <<'EOF'
-- refreshed from REYNARD_PATH
EOF

mkdir -p "$reynard_path/default/reynard"
ln -s "$ROOT/default/reynard/backups.sh" "$reynard_path/default/reynard/backups.sh"

cat >"$home/.config/hypr/bindings.lua" <<'EOF'
-- existing user config
EOF

HOME="$home" REYNARD_PATH="$reynard_path" "$ROOT/bin/reynard-refresh-config" hypr/bindings.lua >/dev/null

cmp -s "$reynard_path/config/hypr/bindings.lua" "$home/.config/hypr/bindings.lua" ||
  fail "refresh-config copies from REYNARD_PATH/config"

backup=$(find "$home/.config/hypr" -name 'bindings.lua.bak.*' -print -quit)
[[ -n $backup ]] || fail "refresh-config backs up replaced user config"
grep -Fq -- '-- existing user config' "$backup" ||
  fail "refresh-config backup contains previous user config"

pass "refresh-config copies from REYNARD_PATH/config and backs up existing files"

if HOME="$home" REYNARD_PATH="$reynard_path" "$ROOT/bin/reynard-refresh-config" hypr/missing.lua >"$tmpdir/out" 2>"$tmpdir/err"; then
  fail "refresh-config rejects configs missing from REYNARD_PATH/config"
fi

grep -Fq 'Not a shipped user config: hypr/missing.lua' "$tmpdir/err" ||
  fail "refresh-config reports missing shipped config"

pass "refresh-config validates against REYNARD_PATH/config"

# Both sides of a traversal have to exist for the escape to be live: without a
# mirrored source the pre-existing "Not a shipped user config" check rejects it
# anyway, and the test passes with the guard deleted.
escape="$home/escape"
echo "do not touch" >"$escape"
echo "-- traversal source" >"$reynard_path/escape"

refuses() {
  local config_file="$1"

  if HOME="$home" REYNARD_PATH="$reynard_path" "$ROOT/bin/reynard-refresh-config" "$config_file" >"$tmpdir/out" 2>"$tmpdir/err"; then
    fail "refresh-config rejects $config_file"
  fi

  grep -Fq "Invalid config path: $config_file" "$tmpdir/err" ||
    fail "refresh-config reports $config_file as an invalid config path" "$(cat "$tmpdir/err")"

  [[ $(cat "$escape") == "do not touch" ]] ||
    fail "refresh-config leaves files outside .config untouched: $config_file"
}

refuses ../escape
refuses hypr/../../escape
refuses ..
refuses hypr/..
refuses /etc/passwd

pass "refresh-config rejects paths escaping .config"

editor_bin="$tmpdir/bin"
user_config="$tmpdir/xdg config"
mkdir -p "$editor_bin"
cat >"$editor_bin/reynard-launch-editor" <<'SH'
#!/bin/bash
printf '%s\n' "$@"
SH
chmod +x "$editor_bin/reynard-launch-editor"

run_config() {
  HOME="$home" XDG_CONFIG_HOME="$user_config" REYNARD_PATH="$ROOT" PATH="$editor_bin:$PATH" \
    "$ROOT/bin/reynard-config-$1" "${@:2}"
}

config="$user_config/hypr/looknfeel.lua"
[[ $(run_config edit hypr/looknfeel) == "$config" ]] || fail "edit opens the XDG override"
cmp -s "$ROOT/config/hypr/looknfeel.lua" "$config" || fail "edit creates an override from the example"
[[ ! -e $home/.config/hypr/looknfeel.lua ]] || fail "edit leaves the default XDG location alone"

printf '%s\n' 'personal settings' >"$config"
run_config edit hypr/looknfeel >/dev/null || fail "edit opens an existing override"
[[ $(cat "$config") == "personal settings" ]] || fail "edit preserves an existing override"
run_config reset hypr/looknfeel >/dev/null || fail "reset saves a backup"
backup=$(find "$user_config/hypr" -name 'looknfeel.lua.bak.*' -print -quit)
[[ ! -e $config && $(cat "$backup") == "personal settings" ]] || fail "reset moves the override to its backup"
pass "edit and reset preserve personal settings under XDG_CONFIG_HOME"

dangling="$tmpdir/dotfiles/looknfeel.lua"
ln -s "$dangling" "$config"
run_config edit hypr/looknfeel >/dev/null || fail "edit opens a dangling config symlink"
[[ -L $config && ! -e $dangling ]] || fail "edit does not fill or replace a dangling symlink"
run_config reset hypr/looknfeel >/dev/null || fail "reset saves the symlink itself"
link_backup=$(find "$user_config/hypr" -type l -name 'looknfeel.lua.bak.*' -print -quit)
[[ ! -L $config && $(readlink "$link_backup") == "$dangling" ]] || fail "reset backs up a dangling symlink intact"
pass "edit and reset preserve dotfiles symlinks"

for operation in edit reset; do
  if run_config "$operation" ../escape >"$tmpdir/out" 2>"$tmpdir/err"; then
    fail "$operation rejects config paths escaping XDG_CONFIG_HOME"
  fi
done

cat >"$editor_bin/systemctl" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$REYNARD_TEST_COMPOSE_CALLS"
SH
printf '#!/bin/bash\nexit 0\n' >"$editor_bin/pkill"
printf '#!/bin/bash\nexit 1\n' >"$editor_bin/pgrep"
chmod +x "$editor_bin/systemctl" "$editor_bin/pkill" "$editor_bin/pgrep"

compose_calls="$tmpdir/compose-calls"
restart_compose() {
  HOME="$home" XDG_CONFIG_HOME="$user_config" REYNARD_PATH="$ROOT" XCOMPOSEFILE="$1" PATH="$editor_bin:$PATH" \
    REYNARD_TEST_COMPOSE_CALLS="$compose_calls" "$ROOT/bin/reynard-restart-xcompose"
}

run_config edit xcompose >/dev/null || fail "edit creates a personal Compose file"
restart_compose "$ROOT/default/xcompose" || fail "Compose reload starts the input service"
grep -Fxq -- "--user set-environment XCOMPOSEFILE=$user_config/XCompose" "$compose_calls" ||
  fail "Compose reload switches from the image to the newly created personal file"
run_config reset xcompose >/dev/null || fail "reset backs up a personal Compose file"
: >"$compose_calls"
restart_compose "$user_config/XCompose" || fail "Compose reset starts the input service"
grep -Fxq -- "--user set-environment XCOMPOSEFILE=$ROOT/default/xcompose" "$compose_calls" ||
  fail "Compose reload returns to the image after a reset"
pass "Compose reload follows edits and resets in the running session"
