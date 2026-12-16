#!/bin/bash

set -euo pipefail

source "$(dirname "$0")/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

stub_bin="$test_tmp/bin"
git_log="$test_tmp/git.log"
bootc_log="$test_tmp/bootc.log"
mkdir -p "$stub_bin" "$test_tmp/home"

cat >"$stub_bin/bootc" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$TEST_BOOTC_LOG"
[[ $1 == "upgrade" && ${2:-} == "--check" ]] || exit 2
case "${TEST_BOOTC_CHECK:-current}" in
  update)
    printf 'Update available: ostree-image-signed:docker://ghcr.io/ferret-linux/anarchy:latest\n'
    exit 0
    ;;
  current)
    printf 'No changes in ostree-image-signed:docker://ghcr.io/ferret-linux/anarchy:latest\n'
    exit 0
    ;;
  fail)
    echo "error: network unreachable" >&2
    exit 1
    ;;
esac
SH
chmod +x "$stub_bin/bootc"

cat >"$stub_bin/sudo" <<'SH'
#!/bin/bash
[[ ${1:-} == "-n" ]] && shift
if [[ ${1:-} == "bootc" ]]; then
  shift
  exec "$STUB_BIN/bootc" "$@"
fi
exit 1
SH
chmod +x "$stub_bin/sudo"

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

run_checker() {
  ANARCHY_PATH="${TEST_ANARCHY_PATH:-/usr/share/anarchy}" \
    HOME="${TEST_HOME:-$test_tmp/home}" \
    STUB_BIN="$stub_bin" \
    TEST_GIT_LOG="$git_log" \
    TEST_BOOTC_LOG="$bootc_log" \
    PATH="$stub_bin:$ROOT/bin:$PATH" \
    "$ROOT/bin/anarchy-update-available"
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

# 1. bootc upgrade --check reports an available image update.
: >"$bootc_log"
if capture_checker "$stdout" "$stderr" TEST_BOOTC_CHECK=update; then status=0; else status=$?; fi
[[ $status -eq 0 ]] || fail "update checker exits 0 when bootc upgrade --check sees an update"
grep -q '^Update available:' "$stdout" || fail "update checker prints bootc update line" "$(cat "$stdout")"
grep -Fx 'upgrade --check' "$bootc_log" >/dev/null || fail "update checker calls bootc upgrade --check"
pass "update checker uses bootc upgrade --check to detect image updates"

# 2. bootc upgrade --check reports up-to-date when no changes exist.
if capture_checker "$stdout" "$stderr" TEST_BOOTC_CHECK=current; then status=0; else status=$?; fi
[[ $status -eq 1 ]] || fail "update checker exits 1 when image is current"
grep -q '^Anarchy is up to date$' "$stdout" || fail "update checker reports up to date" "$(cat "$stdout")"
pass "update checker exits non-zero when bootc reports no changes"

# 3. A failed bootc check is not reported as up to date, so the bar keeps
# what it last knew.
if capture_checker "$stdout" "$stderr" TEST_BOOTC_CHECK=fail; then status=0; else status=$?; fi
(( status == 2 )) || fail "update checker exits 2 when bootc upgrade --check fails" "got exit $status"
[[ ! -s $stdout ]] || fail "update checker does not report up to date when the check fails" "$(cat "$stdout")"
[[ -s $stderr ]] || fail "update checker says on stderr that the check failed"
pass "update checker distinguishes a failed bootc check from up to date"

if capture_checker "$stdout" "$stderr" \
  TEST_BOOTC_CHECK=fail \
  TEST_ANARCHY_PATH="$test_tmp/checkout" \
  TEST_GIT_BEHIND=1; then status=0; else status=$?; fi
(( status == 0 )) || fail "update checker still reports dev commits when the bootc check fails" "got exit $status"
grep -Fx 'anarchy-dev-checkout 1 new commit on origin/main' "$stdout" >/dev/null ||
  fail "update checker prints dev commits when the bootc check fails" "$(cat "$stdout")"
pass "update checker keeps dev checkout updates when the bootc check fails"

# 4. Dev checkout commits still report via git when ANARCHY_PATH != /usr/share/anarchy.
: >"$git_log"
if capture_checker "$stdout" "$stderr" \
  TEST_BOOTC_CHECK=current \
  TEST_ANARCHY_PATH="$test_tmp/checkout" \
  TEST_GIT_BEHIND=2; then status=0; else status=$?; fi
[[ $status -eq 0 ]] || fail "update checker exits 0 when dev checkout has new commits"
grep -Fx 'anarchy-dev-checkout 2 new commits on origin/main' "$stdout" >/dev/null ||
  fail "update checker reports available dev commits" "$(cat "$stdout")"
grep -Fx -- "-C $test_tmp/checkout fetch --quiet" "$git_log" >/dev/null ||
  fail "update checker fetches dev checkout upstream"
pass "update checker detects new commits in the dev checkout"

if capture_checker "$stdout" "$stderr" \
  TEST_BOOTC_CHECK=current \
  TEST_ANARCHY_PATH="$test_tmp/checkout" \
  TEST_GIT_BEHIND=0; then status=0; else status=$?; fi
[[ $status -eq 1 ]] || fail "update checker exits 1 when dev checkout and image are current"
pass "update checker ignores a current dev checkout"

if capture_checker "$stdout" "$stderr" \
  TEST_BOOTC_CHECK=current \
  TEST_ANARCHY_PATH="$test_tmp/checkout" \
  TEST_GIT_FETCH=fail \
  TEST_GIT_BEHIND=0; then
  status=0
else
  status=$?
fi
[[ $status -eq 2 ]] || fail "a failed fetch with no known updates needs a retry"
[[ ! -s $stdout ]] || fail "a cached ref alone cannot establish that a dev checkout is up to date" "$(cat "$stdout")"
pass "update checker distinguishes a failed dev fetch from a current checkout"

if capture_checker "$stdout" "$stderr" \
  TEST_BOOTC_CHECK=current \
  TEST_ANARCHY_PATH="$test_tmp/checkout" \
  TEST_GIT_BEHIND=1 \
  TEST_GIT_FETCH=fail; then status=0; else status=$?; fi
[[ $status -eq 0 ]] || fail "update checker uses cached state on git fetch failure"
grep -Fx 'anarchy-dev-checkout 1 new commit on origin/main' "$stdout" >/dev/null ||
  fail "update checker reports cached dev commits after fetch failure" "$(cat "$stdout")"
[[ ! -s $stderr ]] || fail "update checker keeps git fetch failure quiet" "$(cat "$stderr")"
pass "update checker uses cached dev state when fetching is unavailable"

# 5. Unset ANARCHY_PATH does not trigger set -u unbound variable errors.
status=0
env -u ANARCHY_PATH HOME="${TEST_HOME:-$test_tmp/home}" STUB_BIN="$stub_bin" TEST_BOOTC_LOG="$bootc_log" \
  TEST_BOOTC_CHECK=update PATH="$stub_bin:$ROOT/bin:$PATH" \
  "$ROOT/bin/anarchy-update-available" >"$stdout" 2>"$stderr" || status=$?
[[ $status -eq 0 ]] || fail "update checker fails with unset ANARCHY_PATH" "$(cat "$stderr")"
pass "update checker runs cleanly when ANARCHY_PATH is unset"
