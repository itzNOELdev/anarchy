#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

# What the system keeps about people goes once their account is gone, and only
# then: a lookup that fails must not take everyone's faces and fingerprints.
forget=$ROOT/../images/system_files/shared/usr/libexec/reynard/forget-deleted-users
mkdir -p "$test_tmp/bin"
cat >"$test_tmp/bin/getent" <<'SH'
#!/bin/bash
case $2 in
  1000 | ann) echo "ann:x:1000:1000::/home/ann:/bin/bash" ;;
  *) exit "$TEST_LOOKUP" ;;
esac
SH
chmod +x "$test_tmp/bin/getent"

tree=$test_tmp/tree
mkdir -p "$tree"/var/lib/reynard/{mask,login/users} "$tree"/var/lib/fprint/{ann,bob}
touch "$tree"/var/lib/reynard/mask/{1000,1001}.{faces,json,lock} "$tree"/var/lib/reynard/login/users/{1000,1001}

kept() { (cd "$tree" && find . -type f -o -type d -path '*fprint/*' | sort); }
before=$(kept)

PATH="$test_tmp/bin:$PATH" TEST_LOOKUP=3 "$forget" "$tree" >/dev/null
[[ $(kept) == "$before" ]] || fail "a failed lookup deletes nothing" "$(kept)"
pass "a failed lookup deletes nothing"

PATH="$test_tmp/bin:$PATH" TEST_LOOKUP=2 "$forget" "$tree" >/dev/null
[[ $(kept) == "$(grep -v '1001\|bob' <<<"$before")" ]] || fail "a deleted account's face, fingerprints and looks go" "$(kept)"
pass "a deleted account's face, fingerprints and looks go, and nobody else's"
