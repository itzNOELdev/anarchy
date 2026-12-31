#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

sudoers_dir="$ROOT/etc/sudoers.d"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

# --- Each shipped drop-in holds exactly its expected rule ---

# What the desktop does without a terminal goes through polkit instead
# (default/polkit/49-reynard.rules). Matched whole, so a second line, or a command whose arguments were dropped
# (which sudoers reads as "any arguments"), widens a grant and fails here. A new
# drop-in needs a row: the grant it carries is reviewed here or nowhere.
declare -A expected=(
  [reynard-passwd-tries]='Defaults passwd_tries=10'
  [reynard-path]=$'Defaults:%wheel !secure_path\nDefaults:%wheel env_keep += "PATH"'
  [reynard-sudo-no-lecture]='Defaults lecture=never'
  [reynard-sudo-timeout]='Defaults timestamp_timeout=10'
  [reynard-update-image]='%wheel ALL=(root) NOPASSWD: /usr/bin/bootc upgrade, /usr/bin/bootc status --format json'
)

rules_in() {
  grep -vE '^[[:space:]]*(#|$)' "$1"
}

have_visudo=0
command -v visudo >/dev/null && have_visudo=1

for dropin in "$sudoers_dir"/*; do
  name=${dropin##*/}
  [[ -v expected[$name] ]] || fail "etc/sudoers.d/$name has an expected rule in this test"
  rules=$(rules_in "$dropin")
  [[ $rules == "${expected[$name]}" ]] ||
    fail "etc/sudoers.d/$name carries exactly its expected rule and nothing else" "got: $rules"
  if (( have_visudo )); then
    visudo -cf "$dropin" >/dev/null || fail "etc/sudoers.d/$name parses"
  fi
done
for name in "${!expected[@]}"; do
  [[ -f $sudoers_dir/$name ]] || fail "etc/sudoers.d/$name still ships"
done
pass "each sudoers drop-in carries exactly its expected rule"
if (( have_visudo )); then
  pass "each sudoers drop-in parses"
else
  skip "visudo is not installed; skipping the sudoers parse check"
fi
