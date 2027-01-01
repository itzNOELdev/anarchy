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

mkdir -p "$tree/etc/reynard"
echo '{"users":{"ann":{"update":"allow"},"bob":{"update":"allow"}}}' >"$tree/etc/reynard/permissions.json"
printf '#!/bin/bash\necho "$*" >>"%s/reset"\n' "$test_tmp" >"$test_tmp/bin/reynard-user"
chmod +x "$test_tmp/bin/reynard-user"
export REYNARD_USER_COMMAND=$test_tmp/bin/reynard-user

kept() { (cd "$tree" && find . -type f -o -type d -path '*fprint/*' | sort); }
before=$(kept)

PATH="$test_tmp/bin:$PATH" TEST_LOOKUP=3 "$forget" "$tree" >/dev/null
[[ $(kept) == "$before" ]] || fail "a failed lookup deletes nothing" "$(kept)"
[[ ! -e $test_tmp/reset ]] || fail "a failed lookup keeps everyone's permissions" "$(<"$test_tmp/reset")"
pass "a failed lookup deletes nothing"

PATH="$test_tmp/bin:$PATH" TEST_LOOKUP=2 "$forget" "$tree" >/dev/null
[[ $(kept) == "$(grep -v '1001\|bob' <<<"$before")" ]] || fail "a deleted account's face, fingerprints and looks go" "$(kept)"
[[ $(<"$test_tmp/reset") == "reset bob" ]] || fail "a deleted account's permissions go" "$(<"$test_tmp/reset")"
pass "a deleted account's face, fingerprints and looks go, and nobody else's"

# --- What the others may do ---

# reynard-user holds root in a namespace, over an /etc of its own.
if ! unshare --user --map-root-user --mount true 2>/dev/null; then
  skip "no unprivileged user and mount namespace; skipping the permissions"
  exit 0
fi
etc=$test_tmp/etc
mkdir -p "$etc/reynard"
printf 'root:x:0:0::/root:/bin/bash\nann:x:1000:1000::/home/ann:/bin/bash\nbob:x:1001:1001::/home/bob:/bin/bash\n' >"$etc/passwd"
printf 'root:x:0:\nwheel:x:10:ann\nann:x:1000:\nbob:x:1001:\n' >"$etc/group"
echo 'passwd: files' >"$etc/nsswitch.conf"
echo 'group: files' >>"$etc/nsswitch.conf"

as_root() {
  env -u REYNARD_ADMIN_GROUP unshare --user --map-root-user --mount \
    /bin/bash -c '/usr/bin/mount --bind "$1" /etc && shift && exec "$@"' _ "$etc" "$ROOT/bin/reynard-user" "$@"
}
saved() { jq -c . "$etc/reynard/permissions.json"; }
enforced() { sed -n 's/^var reynardPermissions = \(.*\);$/\1/p' "$etc/polkit-1/rules.d/10-reynard-permissions.rules"; }
expect_saved() {
  [[ $(saved) == "$1" && $(enforced) == "$1" ]] || fail "$2" "saved $(saved), enforced $(enforced)"
}
refused() {
  local before
  before=$(saved)
  if as_root "$@" >"$test_tmp/out" 2>&1; then
    fail "reynard user $* is refused"
  fi
  [[ $(saved) == "$before" ]] || fail "reynard user $* changes nothing" "$(saved)"
}

as_root allow bob update
as_root deny --default power
as_root allow --default tpm
expect_saved '{"default":{"power":"deny","tpm":"allow"},"users":{"bob":{"update":"allow"}}}' "a person's setting and a default are saved, and polkit gets the same"
[[ $(stat -c %a "$etc/reynard/permissions.json" "$etc/polkit-1/rules.d/10-reynard-permissions.rules" | tr '\n' ' ') == "644 644 " ]] ||
  fail "everybody can read the list, and only root can write it"
answers=$(as_root permissions bob | awk '{ print $1 ":" $2 }' | tr '\n' ' ')
[[ $answers == "update:allow firmware:ask power:deny apps:ask system:ask devices:ask edition:ask tpm:allow " ]] ||
  fail "a person has their own settings, and the defaults for the rest" "$answers"
pass "permissions are kept for one person and for everybody"

refused allow ann update
refused allow carol update
refused allow bob everything
refused allow bob
refused ask bob tpm
refused allow --default update extra
pass "permissions refuse administrators, strangers, and what there is no permission for"

as_root reset bob update
expect_saved '{"default":{"power":"deny","tpm":"allow"},"users":{}}' "a person goes back to the default"
as_root deny bob apps
as_root reset --default
expect_saved '{"default":{},"users":{"bob":{"apps":"deny"}}}' "resetting the defaults leaves each person's own settings"
# Somebody whose account is gone, and a file somebody edited by hand.
echo '{"default":{"update":"yes","tpm":"ask","x":"allow"},"users":{"carol":{"update":"allow"},"bob":[],"dave":{"power":"ask"}}}' >"$etc/reynard/permissions.json"
as_root reset carol
expect_saved '{"default":{},"users":{"dave":{"power":"ask"}}}' "a deleted account's settings go, with whatever else isn't one"
echo 'not json' >"$etc/reynard/permissions.json"
[[ $(as_root permissions bob | awk '$1 == "update" || $1 == "tpm" { print $2 }' | tr '\n' ' ') == "ask deny " ]] ||
  fail "a broken list gives nothing away"
as_root allow bob power
expect_saved '{"default":{},"users":{"bob":{"power":"allow"}}}' "a broken list is replaced by the next change"
pass "permissions are taken back, and a broken list gives nothing away"
