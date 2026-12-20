#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

remove="${REMOVE_SECURITY_SSHD_UNDER_TEST:-$ROOT/bin/anarchy-security-sshd}"
test_dir=$(mktemp -d)
stub_bin="$test_dir/bin"
mkdir -p "$stub_bin"
trap 'rm -rf "$test_dir"' EXIT

cat >"$stub_bin/anarchy-cmd-present" <<'STUB'
#!/bin/bash
[[ $1 == "firewall-cmd" && ${FIREWALLD_PRESENT:-1} == 1 ]]
STUB

cat >"$stub_bin/sudo" <<'STUB'
#!/bin/bash
set -euo pipefail

printf '%s\n' "$*" >>"${CALL_LOG:?}"
[[ $1 == "systemctl" ]] && exit 0
[[ $1 == "firewall-cmd" ]] || exit 97
shift

case "$*" in
  "--permanent --query-service=ssh")
    grep -qx "ssh" "$FIREWALLD_STATE"
    ;;
  "--permanent --remove-service=ssh")
    if [[ ${FAIL_FIREWALLD:-} == "remove-service" ]]; then
      printf 'injected firewalld failure: %s\n' "remove-service" >&2
      exit 1
    fi
    next="${FIREWALLD_STATE:?}.next"
    grep -vx "ssh" "$FIREWALLD_STATE" >"$next" || true
    mv "$next" "$FIREWALLD_STATE"
    ;;
  "--reload")
    if [[ ${FAIL_FIREWALLD:-} == "reload" ]]; then
      printf 'injected firewalld failure: %s\n' "reload" >&2
      exit 1
    fi
    ;;
  *) exit 97 ;;
esac
STUB

cat >"$stub_bin/gum" <<'STUB'
#!/bin/bash
exit 1
STUB

chmod +x "$stub_bin"/*

prepare_case() {
  local name="$1"
  case_dir="$test_dir/$name"
  home="$case_dir/home"
  calls="$case_dir/calls"
  state="$case_dir/firewalld-state"
  mkdir -p "$home/.ssh"
  printf 'ssh-ed25519 fake-key test@example\n' >"$home/.ssh/authorized_keys"
  : >"$calls"
  printf '%s\n' 'ssh' 'https' >"$state"
}

run_remove() {
  local failure="${1:-}"
  set +e
  output=$(env HOME="$home" PATH="$stub_bin:$ROOT/bin:/usr/bin:/bin" \
    CALL_LOG="$calls" FIREWALLD_STATE="$state" FIREWALLD_PRESENT="${FIREWALLD_PRESENT:-1}" FAIL_FIREWALLD="$failure" \
    bash "$remove" --disable 2>&1)
  status=$?
  set -e
}

assert_no_success_claim() {
  if grep -Eiq 'firewall[^[:cntrl:]]*(closed|removed)|((closed|removed)[^[:cntrl:]]*firewall)' <<<"$output"; then
    fail "output does not claim firewall success" "$output"
  fi
}

prepare_case standard
run_remove
(( status == 0 )) || fail "removal succeeds with the standard SSH service rule" "$output"
[[ $(<"$state") == 'https' ]] || fail "removal deletes only the SSH service rule" "$(cat "$state")"
[[ -s $home/.ssh/authorized_keys ]] || fail "declined key removal preserves authorized keys"
pass "removal deletes the SSH service rule"

for failure in remove-service reload; do
  prepare_case "$failure"
  run_remove "$failure"
  (( status != 0 )) || fail "$failure failure makes removal fail" "$output"
  grep -Fq "injected firewalld failure: $failure" <<<"$output" ||
    fail "$failure stderr reaches the caller" "$output"
  assert_no_success_claim
  [[ -s $home/.ssh/authorized_keys ]] || fail "$failure preserves authorized keys"
done
pass "each firewalld removal and reload failure is returned without false success"

prepare_case no-firewalld
FIREWALLD_PRESENT=0 run_remove
(( status == 0 )) || fail "removal succeeds without firewalld" "$output"
! grep -q '^firewall-cmd ' "$calls" || fail "no-firewalld removal does not invoke firewall-cmd" "$(cat "$calls")"
assert_no_success_claim
[[ -s $home/.ssh/authorized_keys ]] || fail "no-firewalld removal preserves authorized keys"
pass "no-firewalld removal does not claim firewall success"
