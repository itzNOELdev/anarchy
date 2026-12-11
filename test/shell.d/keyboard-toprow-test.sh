#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

stub_bin="$test_tmp/bin"
modprobe_dir="$test_tmp/modprobe.d"
sys_module="$test_tmp/sys-module"
conf="$modprobe_dir/omarchy-toprow.conf"
mkdir -p "$stub_bin" "$modprobe_dir" "$sys_module/hid_asus" "$sys_module/hid_apple/parameters"
printf '3\n' >"$sys_module/hid_apple/parameters/fnmode"

cat >"$stub_bin/omarchy-hw-aarch64-apple" <<'SH'
#!/bin/bash
exit 1
SH

cat >"$stub_bin/sudo" <<'SH'
#!/bin/bash
"$@"
SH

chmod +x "$stub_bin"/*

toprow() {
  OMARCHY_MODPROBE_DIR="$modprobe_dir" OMARCHY_SYS_MODULE="$sys_module" \
    PATH="$stub_bin:$ROOT/bin:$PATH" \
    bash "$ROOT/bin/omarchy-device-keyboard-toprow" "$@"
}

# Before anything is chosen, the top row reports what the loaded driver booted
# with, and unsupported when no driver leaves Fn-lock to Linux.
bare="$test_tmp/bare-sys-module"
mkdir -p "$bare"
[[ $(sys_module="$bare" toprow) == "unsupported" ]] || fail "toprow is unsupported without a host-kept Fn-lock"
mkdir -p "$bare/hid_asus/parameters"
printf 'Y\n' >"$bare/hid_asus/parameters/fnlock_default"
[[ $(sys_module="$bare" toprow) == "fnkeys" ]] || fail "toprow reports the booted hid_asus Fn-lock"
printf 'N\n' >"$bare/hid_asus/parameters/fnlock_default"
[[ $(sys_module="$bare" toprow) == "mediakeys" ]] || fail "toprow reports hid_asus mediakeys"
apple_only="$test_tmp/apple-sys-module"
mkdir -p "$apple_only/hid_apple/parameters"
printf '2\n' >"$apple_only/hid_apple/parameters/fnmode"
[[ $(sys_module="$apple_only" toprow) == "fnkeys" ]] || fail "toprow reports an Apple-style keyboard without the ASUS drivers"
pass "toprow reports the booted mode before anything is chosen"

# Omarchy's own earlier file goes; an administrator's own stays and is overridden.
printf 'options hid_apple fnmode=2\n' >"$modprobe_dir/hid_apple.conf"
printf 'options hid_asus fnlock_default=1\n' >"$modprobe_dir/hid_asus.conf"
toprow mediakeys >/dev/null
[[ ! -e $modprobe_dir/hid_apple.conf && -e $modprobe_dir/hid_asus.conf ]] || fail "toprow replaces only Omarchy's earlier files"
grep -qx 'options asus_wmi fnlock_default=0' "$conf" || fail "toprow mediakeys sets every host-kept Fn-lock" "$(cat "$conf")"
[[ $(<"$sys_module/hid_apple/parameters/fnmode") == "1" ]] || fail "toprow switches hid_apple right away"
[[ $(toprow) == "mediakeys" ]] || fail "toprow reports mediakeys once chosen"
pass "toprow mediakeys sets every host-kept Fn-lock"

printf '2\n' >"$sys_module/hid_apple/parameters/fnmode"
toprow mediakeys >/dev/null
[[ $(<"$sys_module/hid_apple/parameters/fnmode") == "1" ]] || fail "toprow restores a drifted hid_apple mode"
pass "toprow restores a drifted hid_apple mode"

toprow fnkeys >/dev/null
[[ $(toprow) == "fnkeys" ]] || fail "toprow switches back to fnkeys"
pass "toprow switches back to fnkeys"

# A writable mount does not make every parameter writable. Keep such errors
# visible rather than treating them as the install chroot's deferred change.
chmod a-w "$apple_only/hid_apple/parameters/fnmode"
if [[ ! -w $apple_only/hid_apple/parameters/fnmode ]]; then
  if LC_ALL=C sys_module="$apple_only" toprow mediakeys >"$test_tmp/write-error" 2>&1; then
    fail "toprow rejects a live parameter write failure on a writable mount"
  fi
  grep -q 'Permission denied' "$test_tmp/write-error" || fail "toprow reports the live parameter write failure"
  [[ $(<"$apple_only/hid_apple/parameters/fnmode") == "2" ]] || fail "toprow leaves the mode alone after a write failure"
  pass "toprow preserves live write errors on writable mounts"
else
  skip "live write permission regression needs a user without DAC override"
fi
chmod u+w "$apple_only/hid_apple/parameters/fnmode"
