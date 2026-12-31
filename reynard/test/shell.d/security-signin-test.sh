#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# default/helpers/signin.sh writes what sudo and the desktop's prompts take in
# place of the password. A wrong line there locks people out of both.

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT
pam=$test_tmp/etc
mkdir -p "$pam" "$test_tmp/usr"

sed -e "s|=/etc/pam.d$|=$pam|" -e "s|/usr/lib/pam.d|$test_tmp/usr|" "$ROOT/default/helpers/signin.sh" >"$test_tmp/signin.sh"
as_root() { "$@"; }
source "$test_tmp/signin.sh"

printf 'auth       include      reynard-sudo\nauth       include      system-auth\n' >"$pam/sudo"
printf 'auth       include      reynard-polkit\nauth       include      system-auth\n' >"$test_tmp/usr/polkit-1"
finger=$'auth [success=1 default=ignore] pam_exec.so quiet lid\nauth sufficient pam_fprintd.so'
key="auth sufficient pam_u2f.so"
face=$'auth [success=done default=ignore] pam_mask.so\naccount optional pam_mask.so'
files() {
  for file in reynard-sudo reynard-polkit; do
    [[ $(cat "$pam/$file" 2>/dev/null) == "$1" ]] || fail "$2" "$file: $(cat "$pam/$file" 2>&1)"
  done
}

! signin_has pam_u2f.so || fail "nothing is in use at first"
printf '%s\n' "$face" | tee "$pam/reynard-sudo" >"$pam/reynard-polkit"
(umask 077; signin_add 'pam_u2f\.so' "$key")
signin_add 'pam_fprintd\.so|lid$' "$finger"
signin_add 'pam_u2f\.so' "$key"
files "$key"$'\n'"$finger"$'\n'"$face" "each is there once, whole, and before the face"
[[ $(stat -c %a "$pam/reynard-sudo") == "644" ]] || fail "every program that asks can read it"
signin_has pam_u2f.so || fail "what is in use is found"
pass "a finger and a key go before the face, once each"

signin_remove 'pam_fprintd\.so|lid$'
signin_remove 'pam_fprintd\.so|lid$'
files "$key"$'\n'"$face" "removing one leaves the others"
printf '%s\n' "$key" | tee "$pam/reynard-sudo" >"$pam/reynard-polkit"
signin_remove 'pam_u2f\.so'
[[ $(ls "$pam") == "sudo" ]] || fail "with nothing left the files go" "$(ls "$pam")"
pass "removing one leaves the others, and the last takes the files with it"

# A copy of the system's own that somebody made, without our line in it.
echo "auth include system-auth" >"$pam/polkit-1"
! signin_add 'pam_u2f\.so' "$key" 2>"$test_tmp/said" || fail "adding to a login file that doesn't read ours fails"
grep -q "$pam/polkit-1 was changed" "$test_tmp/said" || fail "and says which one" "$(cat "$test_tmp/said")"
[[ ! -e $pam/reynard-sudo ]] || fail "and changes neither"
pass "a login file that doesn't include ours is said, not worked around"
