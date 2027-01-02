#!/bin/bash

set -euo pipefail

source "$(dirname "$0")/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

stub_bin="$test_tmp/bin"
git_log="$test_tmp/git.log"
skopeo_log="$test_tmp/skopeo.log"
ostree_root="$test_tmp/ostree"
deploy_dir="$ostree_root/deploy/default/deploy"
blob_dir="$ostree_root/repo/refs/heads/ostree/container/blob"
checksum="8289a7af3aa716c3fbfb6a8597b6b8c33b38848ff99eb61c893977e71a95ec05"
layer_a="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
layer_b="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
mkdir -p "$stub_bin" "$test_tmp/home" "$deploy_dir" "$blob_dir"
if kiln_bin=$(command -v kiln 2>/dev/null); then
  ln -s "$kiln_bin" "$stub_bin/kiln"
fi

cat >"$stub_bin/ostree" <<'SH'
#!/bin/bash
[[ ${1:-} == "admin" && ${2:-} == "status" && ${3:-} == "--json" ]] || exit 1
[[ ${TEST_OSTREE_STATUS:-ok} == "ok" ]] || exit 1
printf '{"deployments":[{"checksum":"8289a7af3aa716c3fbfb6a8597b6b8c33b38848ff99eb61c893977e71a95ec05","stateroot":"default","serial":1,"booted":true},{"checksum":"10b9fab65d11beeb3c307fdf091607b0f7cf4d03baf2aa7ab25fdaef71ec0806","stateroot":"default","booted":false,"rollback":true}]}\n'
SH
chmod +x "$stub_bin/ostree"

cat >"$stub_bin/skopeo" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$TEST_SKOPEO_LOG"
[[ ${1:-} == "inspect" && ${2:-} == "--raw" ]] || exit 1
[[ ${TEST_SKOPEO:-ok} == "ok" ]] || exit 1
printf '{"layers":[{"digest":"sha256:%s"},{"digest":"sha256:%s"}]}\n' \
  "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" \
  "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
SH
chmod +x "$stub_bin/skopeo"

cat >"$stub_bin/git" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$TEST_GIT_LOG"
[[ $1 == "-C" ]] || exit 1
shift 2
case "$1" in
  fetch)
    [[ ${TEST_GIT_FETCH:-ok} == "ok" ]]
    ;;
  rev-parse)
    case "$2" in
      --abbrev-ref)
        [[ ${TEST_GIT_UPSTREAM:-origin/main} != "none" ]] || exit 1
        echo "${TEST_GIT_UPSTREAM:-origin/main}"
        ;;
      *) exit 1 ;;
    esac
    ;;
  rev-list)
    echo "${TEST_GIT_BEHIND:-0}"
    ;;
  *) exit 1 ;;
esac
SH
chmod +x "$stub_bin/git"

# Another deployment of the same content, which must not be read instead.
printf '[origin]\ncontainer-image-reference=ostree-unverified-registry:example.com/other:old\n' >"$deploy_dir/$checksum.0.origin"

write_origin() {
  printf '[origin]\ncontainer-image-reference=%s\n' "$1" >"$deploy_dir/$checksum.1.origin"
}

run_checker() {
  REYNARD_PATH="${TEST_REYNARD_PATH:-/usr/share/reynard}" \
    REYNARD_OSTREE_ROOT="$ostree_root" \
    HOME="${TEST_HOME:-$test_tmp/home}" \
    TEST_SKOPEO_LOG="$skopeo_log" \
    TEST_GIT_LOG="$git_log" \
    PATH="$stub_bin:$ROOT/bin:/usr/bin:/bin" \
    "$ROOT/bin/reynard-update-available"
}

capture_checker() {
  local stdout_file="$1"
  local stderr_file="$2"
  shift 2

  set +e
  (
    export "$@"
    run_checker
  ) >"$stdout_file" 2>"$stderr_file"
  local status=$?
  set -e
  return "$status"
}

stdout="$test_tmp/stdout"
stderr="$test_tmp/stderr"

# 1. Every layer of the published image is already in the local ostree repo.
touch "$blob_dir/sha256_3A_$layer_a" "$blob_dir/sha256_3A_$layer_b"
write_origin "ostree-unverified-registry:example.com/reynard"
if capture_checker "$stdout" "$stderr"; then status=0; else status=$?; fi
[[ $status -eq 1 ]] || fail "update checker exits 1 when every published layer is present locally"
grep -q '^Reynard is up to date$' "$stdout" || fail "update checker reports up to date" "$(cat "$stdout")"
grep -Fx 'inspect --raw docker://example.com/reynard:latest' "$skopeo_log" >/dev/null ||
  fail "update checker inspects the untagged ref as :latest" "$(cat "$skopeo_log")"
pass "update checker is current when all published layers are present locally"

# 2. A layer of the published image is missing locally: an update is waiting.
rm -f "$blob_dir/sha256_3A_$layer_b"
if capture_checker "$stdout" "$stderr"; then status=0; else status=$?; fi
[[ $status -eq 0 ]] || fail "update checker exits 0 when a published layer is missing locally"
grep -Fx 'Update available: docker://example.com/reynard:latest' "$stdout" >/dev/null ||
  fail "update checker prints the update line" "$(cat "$stdout")"
pass "update checker detects a published layer that is not present locally"

# 3. A failed registry check is not reported as up to date, so the bar keeps
# what it last knew.
if capture_checker "$stdout" "$stderr" TEST_SKOPEO=fail; then status=0; else status=$?; fi
(( status == 2 )) || fail "update checker exits 2 when the registry check fails" "got exit $status"
[[ ! -s $stdout ]] || fail "update checker does not report up to date when the check fails" "$(cat "$stdout")"
[[ -s $stderr ]] || fail "update checker says on stderr that the check failed"
pass "update checker distinguishes a failed registry check from up to date"

# 4. Signed-image origins keep their tag; local-storage origins are not
# published updates and fail the check instead.
write_origin "ostree-image-signed:docker://example.com/reynard:v1"
if capture_checker "$stdout" "$stderr"; then status=0; else status=$?; fi
[[ $status -eq 0 ]] || fail "update checker exits 0 for a signed missing layer"
grep -Fx 'Update available: docker://example.com/reynard:v1' "$stdout" >/dev/null ||
  fail "signed origin keeps its tag" "$(cat "$stdout")"
pass "update checker handles signed-image origins"

write_origin "ostree-unverified-image:containers-storage:localhost/reynard:v1"
if capture_checker "$stdout" "$stderr"; then status=0; else status=$?; fi
(( status == 2 )) || fail "containers-storage origin fails the check instead of reporting current" "got exit $status"
pass "update checker fails closed on local-storage origins"

# 5. Dev checkout reports already-fetched local commits without running git fetch.
write_origin "ostree-unverified-registry:example.com/reynard"
: >"$git_log"
touch "$blob_dir/sha256_3A_$layer_b"
if capture_checker "$stdout" "$stderr" \
  TEST_REYNARD_PATH="$test_tmp/checkout" \
  TEST_GIT_BEHIND=2; then status=0; else status=$?; fi
[[ $status -eq 0 ]] || fail "update checker exits 0 when dev checkout has local upstream commits"
grep -Fx 'reynard-dev-checkout 2 new commits on origin/main' "$stdout" >/dev/null ||
  fail "update checker reports available dev commits" "$(cat "$stdout")"
if grep -q 'fetch' "$git_log"; then
  fail "update checker must never fetch into an administrator's checkout" "$(cat "$git_log")"
fi
pass "update checker reports local dev commits without fetching into the checkout"

if capture_checker "$stdout" "$stderr" \
  TEST_REYNARD_PATH="$test_tmp/checkout" \
  TEST_GIT_BEHIND=0; then status=0; else status=$?; fi
[[ $status -eq 1 ]] || fail "update checker exits 1 when dev checkout and image are current"
pass "update checker ignores a current dev checkout"

# 5b. Local build.json identity takes precedence over containers-storage origin.
meta_file="$test_tmp/build.json"
pkg_file="$test_tmp/packages.json"
printf '{"version":1,"channel":"stable","edition":"sx","nvidia":false,"upstreamRepo":"ghcr.io/reynard-linux/reynard-sx","releaseDigest":"sha256:%s","customizationFingerprint":"oldfp","packages":{"version":1,"add":["htop"],"remove":[]}}\n' \
  "$layer_a" >"$meta_file"
printf '{"version":1,"add":["htop"],"remove":[]}\n' >"$pkg_file"
write_origin "ostree-unverified-image:containers-storage:localhost/reynard-build/sx-abc"
if capture_checker "$stdout" "$stderr" \
  REYNARD_BUILD_METADATA_FILE="$meta_file" \
  REYNARD_PACKAGES_FILE="$pkg_file"; then status=0; else status=$?; fi
[[ $status -eq 0 ]] || fail "update checker detects changed package list fingerprint for local build"
grep -q 'Rebuild available: package list changed' "$stdout" ||
  fail "update checker reports package list rebuild" "$(cat "$stdout")"
pass "update checker uses local build.json without querying local tag on GHCR"

printf '{corrupt' >"$meta_file"
if capture_checker "$stdout" "$stderr" \
  REYNARD_BUILD_METADATA_FILE="$meta_file" \
  REYNARD_PACKAGES_FILE="$pkg_file"; then status=0; else status=$?; fi
(( status == 2 )) || fail "malformed build.json exits 2" "got exit $status"
pass "update checker exits 2 on malformed local build.json"

# 6. Unset REYNARD_PATH does not trigger set -u unbound variable errors.
write_origin "ostree-unverified-registry:example.com/reynard"
rm -f "$blob_dir/sha256_3A_$layer_b"
status=0
env -u REYNARD_PATH REYNARD_OSTREE_ROOT="$ostree_root" HOME="${TEST_HOME:-$test_tmp/home}" \
  TEST_SKOPEO_LOG="$skopeo_log" TEST_GIT_LOG="$git_log" \
  PATH="$stub_bin:$ROOT/bin:/usr/bin:/bin" \
  "$ROOT/bin/reynard-update-available" >"$stdout" 2>"$stderr" || status=$?
[[ $status -eq 0 ]] || fail "update checker fails with unset REYNARD_PATH" "$(cat "$stderr")"
pass "update checker runs cleanly when REYNARD_PATH is unset"
