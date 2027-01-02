#!/bin/bash

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

# Reynard's Neovim setup replaces a user's copy after an update, so what it must
# never replace is an edited one.
setup="$ROOT/../nvim/bin/reynard-nvim-setup"
if [[ ! -f $setup ]]; then
  skip "the Neovim setup is not in this checkout"
  exit 0
fi

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT
export HOME="$test_tmp/home" REYNARD_NVIM_SHARE="$test_tmp/share"
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
config="$HOME/.config/nvim" data="$HOME/.local/share/nvim"

ship() {
  rm -rf "$REYNARD_NVIM_SHARE"
  mkdir -p "$REYNARD_NVIM_SHARE"/{config/lua/plugins,data/lazy/plugin,data/mason/packages/tool}
  echo "$1" | tee "$REYNARD_NVIM_SHARE"/{version,config/init.lua,data/lazy/plugin/file,data/mason/packages/tool/file} >/dev/null
}

ship 1
bash "$setup" >/dev/null
[[ $(<"$config/init.lua") == 1 && $(<"$data/lazy/plugin/file") == 1 && -L $config/lua/plugins/theme.lua ]] ||
  fail "the setup installs the config, the plugins and the theme's link"

mkdir -p "$data/mason/packages/own"
ship 2
bash "$setup" --update >/dev/null
[[ $(<"$config/init.lua") == 2 && $(<"$data/lazy/plugin/file") == 2 && $(<"$data/mason/packages/tool/file") == 2 ]] ||
  fail "an unedited copy follows a new version"
[[ -d $data/mason/packages/own ]] || fail "an update keeps the tools the user added"
pass "an unedited Neovim setup follows a new version"

echo mine >"$config/lua/plugins/mine.lua"
ship 3
bash "$setup" --update >/dev/null
[[ $(<"$config/init.lua") == 2 && $(<"$data/lazy/plugin/file") == 2 && -f $config/lua/plugins/mine.lua ]] ||
  fail "an edited copy stays as it is"
rm "$config/lua/plugins/mine.lua"
echo mine >"$test_tmp/theme.lua"
ln -sfn "$test_tmp/theme.lua" "$config/lua/plugins/theme.lua"
ship 4
bash "$setup" --update >/dev/null
[[ $(<"$config/init.lua") == 2 ]] || fail "a copy with a theme of the user's own stays as it is"
pass "an edited Neovim setup is left alone"

bash "$setup" --refresh >/dev/null
echo mine >>"$config/init.lua"
bash "$setup" --refresh >/dev/null
backups=("$config".*)
[[ ${#backups[@]} == 1 && $(tail -n 1 "$config.backup/init.lua") == "mine" && $(<"$config/init.lua") == 4 ]] ||
  fail "--refresh keeps one backup, of the edited config" "${backups[*]}"
pass "going back to Reynard's Neovim setup keeps one backup"
