#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

export ANARCHY_PATH="$ROOT"
export ANARCHY_PROVISIONING_DIR="$test_tmp/provisioning"

source "$ROOT/default/helpers/browser-policy.sh"

[[ $(browser_policy_theme_hex "242,240,229") == "#f2f0e5" ]] ||
  fail "theme colour converts an RGB triple to hex"
[[ $(browser_policy_theme_hex $'14,31,41\n') == "#0e1f29" ]] ||
  fail "theme colour accepts a trailing newline"
[[ $(browser_policy_theme_hex "0,0,0") == "#000000" ]] ||
  fail "theme colour pads single-digit components"
[[ $(browser_policy_theme_hex " 12 , 11 , 12 ") == "#0c0b0c" ]] ||
  fail "theme colour tolerates surrounding whitespace"
[[ $(browser_policy_theme_hex "08,09,10") == "#08090a" ]] ||
  fail "theme colour treats leading zeros as decimal"
for malformed in "" "not,a,color" "1,2" "1,2,3,4" "256,0,0" "999,999,999" "-1,0,0" \
  "1,2,3;id" '1,2,$(id)' "0x10,0,0" "1,2,3 4,5,6"; do
  [[ $(browser_policy_theme_hex "$malformed") == "#1c2027" ]] ||
    fail "theme colour falls back to the stock grey for '$malformed'"
done
pass "theme colour is six hex digits or the stock grey"

for theme in "$ROOT"/themes/*/chromium.theme; do
  [[ -f $theme ]] || continue
  rgb=$(<$theme)
  hex=$(browser_policy_theme_hex "$rgb")
  [[ $hex =~ ^#[0-9a-f]{6}$ ]] ||
    fail "shipped $(basename "$(dirname "$theme")") chromium.theme parses as hex" "got: $hex from $(printf %q "$rgb")"
  if [[ $hex == "#1c2027" && ! $rgb =~ ^[[:space:]]*28[[:space:]]*,[[:space:]]*32[[:space:]]*,[[:space:]]*39[[:space:]]*$ ]]; then
    fail "shipped $(basename "$(dirname "$theme")") chromium.theme is a valid RGB triple" "got: $(printf %q "$rgb")"
  fi
done
pass "shipped chromium.theme files parse as RGB triples"

grep -F 'browser_policy_theme_hex' "$ROOT/bin/anarchy-theme-set-browser" >/dev/null ||
  fail "anarchy-theme-set-browser parses chromium.theme through browser_policy_theme_hex"
grep -F 'anarchy-theme-set-browser-policy' "$ROOT/bin/anarchy-theme-set-browser" >/dev/null ||
  fail "anarchy-theme-set-browser writes colour through anarchy-theme-set-browser-policy"
if grep -E 'printf.*THEME_RGB_COLOR' "$ROOT/bin/anarchy-theme-set-browser" >/dev/null; then
  fail "anarchy-theme-set-browser does not hand unvetted theme words to printf"
fi
pass "anarchy-theme-set-browser validates the theme colour"

grep -F 'exit "$failed"' "$ROOT/bin/anarchy-theme-set-browser" >/dev/null ||
  fail "anarchy-theme-set-browser exits non-zero when a policy write fails"
pass "anarchy-theme-set-browser exits non-zero when a policy write fails"

# Bash 5.3 adopts the EXIT trap's last status as the script's exit status, so a
# handler ending on a false test turns a clean run into a failure and aborts the
# migration that calls this through anarchy-theme-set-browser.
policy_cleanup=$(sed -n '/^cleanup() {/,/^}/p' "$ROOT/bin/anarchy-theme-set-browser-policy")
[[ -n $policy_cleanup ]] || fail "anarchy-theme-set-browser-policy defines an EXIT cleanup handler"
eval "$policy_cleanup"
staged=""
cleanup || fail "anarchy-theme-set-browser-policy's EXIT trap succeeds with nothing staged"
staged=$test_tmp/staged-policy
: >"$staged"
cleanup || fail "anarchy-theme-set-browser-policy's EXIT trap succeeds with a staged file"
[[ ! -e $staged ]] || fail "anarchy-theme-set-browser-policy's EXIT trap removes the staged file"
unset -f cleanup
pass "anarchy-theme-set-browser-policy's EXIT trap never leaks a failure status"

policy_files=(
  "$ROOT/bin/anarchy-theme-set-browser"
  "$ROOT/bin/anarchy-theme-set-browser-policy"
  "$ROOT/default/helpers/browser-policy.sh"
)
if grep -nE 'chmod a\+rwx\b|chmod a\+rw\b|chmod a\+w\b|chmod o\+w|chmod ugo\+w|chmod 2775\b|chmod 2777\b|chmod 0777\b|chmod 777\b|install -d -m 0?[27]?777|anarchy-browser-policy' "${policy_files[@]}" >/dev/null; then
  fail "browser policy setup is not world-writable and does not use anarchy-browser-policy"
fi
pass "browser policy setup is not world-writable"
