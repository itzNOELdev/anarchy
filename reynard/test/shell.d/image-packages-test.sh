#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

# 1. CLI routing & metadata.
"$ROOT/bin/reynard" image --help >"$test_tmp/help.out"
for sub in search list add remove; do
  grep -q "reynard image $sub" "$test_tmp/help.out" || fail "missing image subcommand $sub in help" "$(cat "$test_tmp/help.out")"
done
pass "reynard image routes search, list, add, and remove"

# 2. kiln list --json / status works with custom/corrupt package lists.
if command -v kiln >/dev/null 2>&1; then
  pkg="$test_tmp/packages.json"
  printf '{"version":1,"add":["htop"],"remove":[]}\n' >"$pkg"
  st=$(REYNARD_PACKAGES_FILE="$pkg" REYNARD_CONTAINERFILE="$test_tmp/cf" REYNARD_CONTAINERFILE_OFF="$test_tmp/cf.off" kiln status)
  [[ $(jq -r '.mode' <<<"$st") == "list" ]] || fail "expected mode=list" "$st"
  [[ $(jq -r '.packages.add[0]' <<<"$st") == "htop" ]] || fail "expected htop in add" "$st"

  printf '{bad' >"$pkg"
  st_err=$(REYNARD_PACKAGES_FILE="$pkg" REYNARD_CONTAINERFILE="$test_tmp/cf" REYNARD_CONTAINERFILE_OFF="$test_tmp/cf.off" kiln status)
  [[ -n $(jq -r '.error' <<<"$st_err") ]] || fail "expected error on corrupt packages.json" "$st_err"
  [[ $(<"$pkg") == "{bad" ]] || fail "corrupt packages.json must be left untouched"
  pass "kiln status reports list mode and preserves corrupt packages.json"
else
  skip "kiln binary not on PATH; skipping kiln status check"
fi

# 3. Real dnf5 refusal check on host/VM (read-only --assumeno, zero changes).
if dnf5 --disablerepo='*' -C remove --setopt=clean_requirements_on_remove=False --assumeno hyprland >"$test_tmp/hypr.out" 2>&1 || true; then
  if grep -q 'Removing dependent packages:' "$test_tmp/hypr.out"; then
    pass "real dnf5 reports hyprland dependent packages"
  else
    skip "host dnf5 cache does not show hyprland dependents"
  fi
fi
