#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# The initramfs splash start script copies the theme colors and the monitor
# scales from the ESP into /run/anarchy-splash. An ESP that is already
# mounted must be read from its mountpoint (a vfat mount cannot be
# repeated), a block device that appears after the script runs must be
# picked up, and a partition reached by mounting must be copied from.

start_script="$ROOT/../images/system_files/shared/usr/lib/dracut/modules.d/90anarchy-splash/start"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

# Stubs for the commands the script calls that the test machine does not
# have in the initramfs: mount (fake the ESP files under the mountpoint),
# umount and modprobe.
mkdir -p "$test_tmp/bin"
cat >"$test_tmp/bin/mount" <<'STUB'
#!/bin/bash
mountpoint="${*: -1}"
mkdir -p "$mountpoint/anarchy"
printf 'background=#101010\n' >"$mountpoint/anarchy/splash-colors"
printf '1024x768 2\n' >"$mountpoint/anarchy/splash-scale"
exit 0
STUB
cat >"$test_tmp/bin/umount" <<'STUB'
#!/bin/bash
exit 0
STUB
cat >"$test_tmp/bin/modprobe" <<'STUB'
#!/bin/bash
exit 0
STUB
chmod +x "$test_tmp/bin/mount" "$test_tmp/bin/umount" "$test_tmp/bin/modprobe"

run_start() {
  env -i PATH="$test_tmp/bin:/usr/bin:/bin" HOME="$test_tmp" \
    ANARCHY_SPLASH_RUN_DIR="$1" \
    ANARCHY_SPLASH_BLOCKS="$2" \
    ANARCHY_SPLASH_MOUNTS="$3" \
    ANARCHY_SPLASH_KMSG="$4" \
    bash "$start_script" >/dev/null 2>&1
}

# A block partition that exists on the machine (with its device node).
block_part=""
for candidate in /sys/class/block/*; do
  if [[ -e $candidate/partition && -b /dev/${candidate##*/} ]]; then
    block_part=${candidate##*/}
    break
  fi
done

# Case 1: the ESP is already mounted; its mountpoint is in the mounts file.
run_dir="$test_tmp/run-mounted"
blocks_dir="$test_tmp/blocks-mounted"
mounts_file="$test_tmp/mounts-mounted"
kmsg_file="$test_tmp/kmsg-mounted"
mkdir -p "$blocks_dir" "$run_dir" "$test_tmp/esp/anarchy"
printf 'background=#111111\nforeground=#222222\n' >"$test_tmp/esp/anarchy/splash-colors"
printf '* 1.6\n' >"$test_tmp/esp/anarchy/splash-scale"
printf '%s %s vfat rw,relatime\n' /dev/fake-esp "$test_tmp/esp" >"$mounts_file"
run_start "$run_dir" "$blocks_dir" "$mounts_file" "$kmsg_file"
[[ -f $run_dir/colors ]] || fail "already-mounted ESP: colors copied" "$(cat "$kmsg_file" 2>/dev/null)"
[[ -f $run_dir/scale ]] || fail "already-mounted ESP: scale copied" "$(cat "$kmsg_file" 2>/dev/null)"
grep -qx 'background=#111111' "$run_dir/colors" ||
  fail "already-mounted ESP: colors from the mountpoint" "$(cat "$run_dir/colors" 2>/dev/null)"
grep -qx '* 1.6' "$run_dir/scale" ||
  fail "already-mounted ESP: scale from the mountpoint" "$(cat "$run_dir/scale" 2>/dev/null)"
grep -q "anarchy-splash: published splash colors and scale from the ESP" "$kmsg_file" ||
  fail "already-mounted ESP: kmsg reports the published files" "$(cat "$kmsg_file" 2>/dev/null)"
pass "already-mounted ESP: files copied from its mountpoint"

# Case 2: a block partition exists; the script mounts it read-only.
if [[ -z $block_part ]]; then
  skip "no block partition on this machine; mount path untested"
  exit 0
fi
run_dir="$test_tmp/run-mount"
blocks_dir="$test_tmp/blocks-mount"
mounts_file="$test_tmp/mounts-mount"
kmsg_file="$test_tmp/kmsg-mount"
mkdir -p "$blocks_dir/$block_part" "$run_dir"
touch "$blocks_dir/$block_part/partition"
: >"$mounts_file"
run_start "$run_dir" "$blocks_dir" "$mounts_file" "$kmsg_file"
[[ -f $run_dir/colors ]] || fail "block partition: colors copied" "$(cat "$kmsg_file" 2>/dev/null)"
[[ -f $run_dir/scale ]] || fail "block partition: scale copied" "$(cat "$kmsg_file" 2>/dev/null)"
grep -qx 'background=#101010' "$run_dir/colors" ||
  fail "block partition: colors from the mounted partition" "$(cat "$run_dir/colors" 2>/dev/null)"
grep -qx '1024x768 2' "$run_dir/scale" ||
  fail "block partition: scale from the mounted partition" "$(cat "$run_dir/scale" 2>/dev/null)"
grep -q "anarchy-splash: published splash colors and scale from the ESP" "$kmsg_file" ||
  fail "block partition: kmsg reports the published files" "$(cat "$kmsg_file" 2>/dev/null)"
pass "block partition: files copied after mounting"

# Case 3: the block partition appears after the script runs.
run_dir="$test_tmp/run-late"
blocks_dir="$test_tmp/blocks-late"
mounts_file="$test_tmp/mounts-late"
kmsg_file="$test_tmp/kmsg-late"
mkdir -p "$blocks_dir" "$run_dir"
: >"$mounts_file"
env -i PATH="$test_tmp/bin:/usr/bin:/bin" HOME="$test_tmp" \
  ANARCHY_SPLASH_RUN_DIR="$run_dir" \
  ANARCHY_SPLASH_BLOCKS="$blocks_dir" \
  ANARCHY_SPLASH_MOUNTS="$mounts_file" \
  ANARCHY_SPLASH_KMSG="$kmsg_file" \
  bash "$start_script" >/dev/null 2>&1 &
late_pid=$!
sleep 0.3
mkdir -p "$blocks_dir/$block_part"
touch "$blocks_dir/$block_part/partition"
for _ in {1..100}; do
  [[ -f $run_dir/colors && -f $run_dir/scale ]] && break
  sleep 0.1
done
wait "$late_pid" || true
[[ -f $run_dir/colors ]] || fail "late block partition: colors copied" "$(cat "$kmsg_file" 2>/dev/null)"
[[ -f $run_dir/scale ]] || fail "late block partition: scale copied" "$(cat "$kmsg_file" 2>/dev/null)"
grep -qx 'background=#101010' "$run_dir/colors" ||
  fail "late block partition: colors from the mounted partition" "$(cat "$run_dir/colors" 2>/dev/null)"
grep -qx '1024x768 2' "$run_dir/scale" ||
  fail "late block partition: scale from the mounted partition" "$(cat "$run_dir/scale" 2>/dev/null)"
grep -q "anarchy-splash: published splash colors and scale from the ESP" "$kmsg_file" ||
  fail "late block partition: kmsg reports the published files" "$(cat "$kmsg_file" 2>/dev/null)"
pass "late block partition: files copied after it appears"

# Case 4: an ESP without the files, as on a new installation, is not waited for.
printf '#!/bin/bash\nexit 0\n' >"$test_tmp/bin/mount"
run_dir="$test_tmp/run-new"
kmsg_file="$test_tmp/kmsg-new"
mkdir -p "$run_dir"
started=${EPOCHREALTIME/./}
run_start "$run_dir" "$test_tmp/blocks-mount" "$test_tmp/mounts-mount" "$kmsg_file"
took=$(((${EPOCHREALTIME/./} - started) / 1000))
grep -q "using built-in splash colors and scale" "$kmsg_file" ||
  fail "new installation: built-in colors" "$(cat "$kmsg_file" 2>/dev/null)"
(( took < 3000 )) || fail "new installation: the splash starts without a long wait" "${took} ms"
pass "new installation: the splash starts without the files"
