#!/bin/bash

source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

home="$tmpdir/home"
anarchy_path="$tmpdir/anarchy"

mkdir -p "$home/.config/hypr" "$anarchy_path/config/hypr"

cat >"$anarchy_path/config/hypr/bindings.lua" <<'EOF'
-- refreshed from ANARCHY_PATH
EOF

cat >"$home/.config/hypr/bindings.lua" <<'EOF'
-- existing user config
EOF

HOME="$home" ANARCHY_PATH="$anarchy_path" "$ROOT/bin/anarchy-refresh-config" hypr/bindings.lua >/dev/null

cmp -s "$anarchy_path/config/hypr/bindings.lua" "$home/.config/hypr/bindings.lua" ||
  fail "refresh-config copies from ANARCHY_PATH/config"

backup=$(find "$home/.config/hypr" -name 'bindings.lua.bak.*' -print -quit)
[[ -n $backup ]] || fail "refresh-config backs up replaced user config"
grep -Fq -- '-- existing user config' "$backup" ||
  fail "refresh-config backup contains previous user config"

pass "refresh-config copies from ANARCHY_PATH/config and backs up existing files"

if HOME="$home" ANARCHY_PATH="$anarchy_path" "$ROOT/bin/anarchy-refresh-config" hypr/missing.lua >"$tmpdir/out" 2>"$tmpdir/err"; then
  fail "refresh-config rejects configs missing from ANARCHY_PATH/config"
fi

grep -Fq 'Not a shipped user config: hypr/missing.lua' "$tmpdir/err" ||
  fail "refresh-config reports missing shipped config"

pass "refresh-config validates against ANARCHY_PATH/config"

# Both sides of a traversal have to exist for the escape to be live: without a
# mirrored source the pre-existing "Not a shipped user config" check rejects it
# anyway, and the test passes with the guard deleted.
escape="$home/escape"
echo "do not touch" >"$escape"
echo "-- traversal source" >"$anarchy_path/escape"

refuses() {
  local config_file="$1"

  if HOME="$home" ANARCHY_PATH="$anarchy_path" "$ROOT/bin/anarchy-refresh-config" "$config_file" >"$tmpdir/out" 2>"$tmpdir/err"; then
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
cat >"$editor_bin/anarchy-launch-editor" <<'SH'
#!/bin/bash
printf '%s\n' "$@"
SH
chmod +x "$editor_bin/anarchy-launch-editor"

run_config() {
  HOME="$home" XDG_CONFIG_HOME="$user_config" ANARCHY_PATH="$ROOT" PATH="$editor_bin:$PATH" \
    "$ROOT/bin/anarchy-config-$1" "${@:2}"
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
