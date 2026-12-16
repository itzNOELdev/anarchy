#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

# lure records the arguments it was started with.
mock_bin="$test_tmp/bin"
mkdir -p "$mock_bin"
printf '#!/bin/bash\nprintf "%%s\\n" "$@" >"%s/args"\n' "$test_tmp" >"$mock_bin/lure"
chmod +x "$mock_bin/lure"
launch() {
  : >"$test_tmp/args"
  env -u XDG_CONFIG_HOME HOME="$test_tmp/home" PATH="$mock_bin:$PATH" ANARCHY_PATH="$ROOT" \
    ANARCHY_XDPH_CONFIG_HOME="$test_tmp/home/.config" "$ROOT/bin/anarchy-launch-share-picker"
}

mkdir -p "$test_tmp/home/.config"
launch
[[ $(<"$test_tmp/args") == "--config"$'\n'"$ROOT/config/lure/config.yaml" ]] ||
  fail "the picker gets Anarchy's config when the user has none" "$(<"$test_tmp/args")"
pass "the picker gets Anarchy's config when the user has none"

mkdir -p "$test_tmp/home/.config/lure"
touch "$test_tmp/home/.config/lure/config.yaml"
launch
[[ -z $(<"$test_tmp/args") ]] || fail "the user's own picker config wins" "$(<"$test_tmp/args")"
pass "the user's own picker config wins"
