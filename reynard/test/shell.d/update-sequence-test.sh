#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"
source "$SHELL_TEST_DIR/fixtures/sudo-boundary-test.sh"

for cmd in \
  reynard-cmd-present \
  reynard-cmd-missing \
  reynard-update \
  reynard-update-image \
  reynard-update-flatpak \
  reynard-update-brew \
  reynard-update-mise \
  reynard-update-restart \
  reynard-update-lock \
  reynard-update-confirm; do
  rm -f "$SUDO_TEST_ROOT/bin/$cmd"
  copy_boundary_file "bin/$cmd"
done

test_tmp="$boundary_tmp"
export XDG_RUNTIME_DIR="$test_tmp/runtime"
mkdir -m 700 "$XDG_RUNTIME_DIR"
unset REYNARD_UPDATE_LOGGED REYNARD_UPDATE_LOCK_FD
stub_bin="$SUDO_TEST_ROOT/bin"
state_flag_dir="$test_tmp/flags"
mkdir -p "$state_flag_dir"

for helper in reynard-hook reynard-restart-browser reynard-restart-shell reynard-done reynard-shell reynard-state reynard-system; do
  rm -f "$stub_bin/$helper"
  cat >"$stub_bin/$helper" <<'SH'
#!/bin/bash
printf '%s %s\n' "${0##*/}" "$*" >>"$CALL_LOG"
exit 0
SH
  chmod +x "$stub_bin/$helper"
done

rm -f "$stub_bin/reynard-update-confirm"
cat >"$stub_bin/reynard-update-confirm" <<'SH'
#!/bin/bash
printf 'confirm\n' >>"$CALL_LOG"
[[ ${TEST_CONFIRM:-yes} == "yes" ]]
SH
chmod +x "$stub_bin/reynard-update-confirm"

rm -f "$stub_bin/reynard-update-stay-awake"
cat >"$stub_bin/reynard-update-stay-awake" <<'SH'
#!/bin/bash
printf 'stay-awake %s\n' "$*" >>"$CALL_LOG"
exit 0
SH
chmod +x "$stub_bin/reynard-update-stay-awake"

rm -f "$stub_bin/gum"
cat >"$stub_bin/gum" <<'SH'
#!/bin/bash
printf 'gum %s\n' "$*" >>"$CALL_LOG"
[[ ${TEST_GUM_CONFIRM:-no} == "yes" ]]
SH
chmod +x "$stub_bin/gum"

# Fake external package/image managers: bootc, flatpak, brew, mise.
cat >"$stub_bin/bootc" <<'SH'
#!/bin/bash
printf 'bootc %s\n' "$*" >>"$CALL_LOG"
case "$1" in
  upgrade)
    if [[ ${TEST_BOOTC_FAIL:-0} == "1" ]]; then
      exit 1
    fi
    if [[ ${TEST_BOOTC_STAGE:-0} == "1" ]]; then
      : >"$FLAG_DIR/bootc-staged"
      printf 'Staged update\n'
    else
      printf 'No changes in current image\n'
    fi
    ;;
  status)
    if [[ -e $FLAG_DIR/bootc-staged ]] || [[ ${TEST_BOOTC_ALREADY_STAGED:-0} == "1" ]]; then
      printf '{"status":{"staged":{"image":{"image":{"imageDigest":"sha256:new"}}}}}\n'
    else
      printf '{"status":{"staged":null}}\n'
    fi
    ;;
  *)
    exit 1
    ;;
esac
SH

cat >"$stub_bin/pkexec" <<'SH'
#!/bin/bash
exec "$@"
SH

cat >"$stub_bin/flatpak" <<'SH'
#!/bin/bash
printf 'flatpak %s\n' "$*" >>"$CALL_LOG"
case "$1" in
  list)
    if [[ -e $FLAG_DIR/flatpak-updated ]]; then
      printf 'app.One\tcommit2\n'
    else
      printf 'app.One\tcommit1\n'
    fi
    ;;
  update)
    [[ ${TEST_FLATPAK_FAIL:-0} != "1" ]] || exit 1
    if [[ ${TEST_FLATPAK_UPDATE:-0} == "1" ]]; then
      : >"$FLAG_DIR/flatpak-updated"
      printf 'Updating app.One\n'
    else
      printf 'Nothing to do.\nUpdating appstream data for remote flathub\n'
    fi
    ;;
esac
SH

cat >"$stub_bin/brew" <<'SH'
#!/bin/bash
printf 'brew %s\n' "$*" >>"$CALL_LOG"
case "$1" in
  list)
    printf '%s\n' "${TEST_BREW_LIST-cloudflared}"
    ;;
  update)
    [[ ${TEST_BREW_FAIL:-0} != "1" ]]
    ;;
  outdated)
    [[ ${TEST_BREW_UPDATE:-0} == "1" ]] && printf 'cloudflared\n' || true
    ;;
  upgrade)
    [[ ${TEST_BREW_FAIL:-0} != "1" ]] || exit 1
    if [[ ${TEST_BREW_UPDATE:-0} == "1" ]]; then
      printf '==> Upgrading cloudflared\n'
    fi
    ;;
esac
SH

cat >"$stub_bin/mise" <<'SH'
#!/bin/bash
printf 'mise %s\n' "$*" >>"$CALL_LOG"
[[ ${TEST_MISE_FAIL:-0} != "1" ]] || exit 1
if [[ ${TEST_MISE_UPDATE:-0} == "1" ]]; then
  printf 'mise bun@latest installed\n'
else
  printf 'mise all tools are up to date\n'
fi
SH

cat >"$stub_bin/id" <<'SH'
#!/bin/bash
[[ $* != "-nG" ]] || exec echo "${TEST_GROUPS:-ann wheel}"
exec /usr/bin/id "$@"
SH

chmod +x "$stub_bin"/{bootc,flatpak,brew,mise,id,pkexec}

run_update() {
  rm -rf "$state_flag_dir" && mkdir -p "$state_flag_dir"
  : >"$test_tmp/calls"
  CALL_LOG="$test_tmp/calls" \
    FLAG_DIR="$state_flag_dir" \
    REYNARD_UPDATE_LOGGED=1 \
    HOME="$SUDO_TEST_HOME" \
    PATH="$stub_bin:/usr/bin:/bin" \
    "$SUDO_TEST_ROOT/bin/reynard-update" "$@" >"$test_tmp/out" 2>"$test_tmp/err"
}

# 1. test_all_current_exits_0
run_update -y || fail "all-current update should exit 0" "out=$(cat "$test_tmp/out") err=$(cat "$test_tmp/err")"
for line in \
  "No changes in current image" \
  "Nothing to do." \
  "mise all tools are up to date"; do
  grep -Fx "$line" "$test_tmp/out" >/dev/null || fail "missing step output '$line'" "$(cat "$test_tmp/out")"
done
grep -Fx 'brew upgrade' "$test_tmp/calls" >/dev/null || fail "all-current update must run the brew step" "$(cat "$test_tmp/calls")"
! grep -q '^gum ' "$test_tmp/calls" || fail "all-current update must not prompt for reboot"
! grep -q 'update\.rebootLater' "$test_tmp/out" || fail "all-current update must not print reboot notice"
pass "all-current update runs every step, skips reboot prompt, and exits 0"

# 2. test_partial_failure_reports_both
if TEST_FLATPAK_FAIL=1 TEST_BOOTC_STAGE=1 run_update; then
  fail "partial failure must exit non-zero"
fi
grep -Fx 'Staged update' "$test_tmp/out" >/dev/null || fail "staged image must be visible in step output" "$(cat "$test_tmp/out")"
grep -Fx 'brew upgrade' "$test_tmp/calls" >/dev/null || fail "later steps must still run after flatpak failure" "$(cat "$test_tmp/calls")"
grep -Fx 'mise up' "$test_tmp/calls" >/dev/null || fail "mise must still run after flatpak failure"
grep -q '^gum confirm' "$test_tmp/calls" || fail "staged image still offers reboot even when flatpak fails" "$(cat "$test_tmp/calls")"
grep -Fx 'reynard-shell -q reynard.system-update clear' "$test_tmp/calls" >/dev/null ||
  fail "succeeded image step clears shell update indicator"
pass "partial failure continues later steps, offers reboot, and exits non-zero"

# 3. Bootc failure still runs user tools and does not clear update indicator.
if TEST_BOOTC_FAIL=1 TEST_MISE_UPDATE=1 run_update -y; then
  fail "bootc failure must exit non-zero"
fi
grep -Fx 'mise bun@latest installed' "$test_tmp/out" >/dev/null || fail "later steps must still run when image fails"
! grep -q '^reynard-shell -q reynard\.system-update clear$' "$test_tmp/calls" ||
  fail "failed image step must not clear shell update indicator"
pass "image failure skips clearing indicator, still runs remaining steps, and exits non-zero"

# 4. test_brew_left_alone
TEST_GROUPS="bo" REYNARD_ADMIN_GROUP=nobody-here run_update -y || fail "an update by somebody who is no administrator should exit 0"
! grep -q '^bootc upgrade' "$test_tmp/calls" || fail "only an administrator updates the system image" "$(cat "$test_tmp/calls")"
echo '{"default":{"update":"allow"}}' >"$test_tmp/permissions.json"
TEST_GROUPS="bo" REYNARD_ADMIN_GROUP=nobody-here REYNARD_PERMISSIONS_FILE="$test_tmp/permissions.json" run_update -y || fail "an update by somebody who may should exit 0"
grep -q 'bootc upgrade' "$test_tmp/calls" || fail "somebody administrators let updates the system image" "$(cat "$test_tmp/calls")"
grep -Fx 'mise up' "$test_tmp/calls" >/dev/null || fail "somebody who is no administrator updates their own tools" "$(cat "$test_tmp/calls")"
! grep -q '^brew' "$test_tmp/calls" || fail "only an administrator updates everyone's Homebrew" "$(cat "$test_tmp/calls")"
TEST_BREW_LIST="" run_update -y || fail "an update with nothing from Homebrew should exit 0"
! grep -q '^brew up' "$test_tmp/calls" || fail "Homebrew is left alone with nothing installed" "$(cat "$test_tmp/calls")"
pass "Homebrew is updated by administrators, and only when it is used"

# 5. test_staged_image_offers_reboot / test_no_staged_image_no_reboot_prompt
: >"$test_tmp/calls"
CALL_LOG="$test_tmp/calls" FLAG_DIR="$state_flag_dir" \
  HOME="$SUDO_TEST_HOME" PATH="$stub_bin:/usr/bin:/bin" \
  TEST_BOOTC_ALREADY_STAGED=1 \
  "$SUDO_TEST_ROOT/bin/reynard-update-restart" --reboot-only >"$test_tmp/restart.out" 2>"$test_tmp/restart.err"
grep -q '^gum confirm ' "$test_tmp/calls" ||
  fail "reynard-update-restart must prompt for reboot when bootc status has staged image" "$(cat "$test_tmp/calls")"
pass "staged image triggers reboot prompt"

: >"$test_tmp/calls"
CALL_LOG="$test_tmp/calls" FLAG_DIR="$state_flag_dir" \
  HOME="$SUDO_TEST_HOME" PATH="$stub_bin:/usr/bin:/bin" \
  TEST_BOOTC_ALREADY_STAGED=0 \
  "$SUDO_TEST_ROOT/bin/reynard-update-restart" --reboot-only >"$test_tmp/restart.out" 2>"$test_tmp/restart.err"
! grep -q '^gum ' "$test_tmp/calls" ||
  fail "reynard-update-restart must not prompt for reboot when no image is staged" "$(cat "$test_tmp/calls")"
pass "no staged image leaves reboot unprompted"
