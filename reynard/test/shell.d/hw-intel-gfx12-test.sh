#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

# One GPU in a fake sysfs: its PCI vendor and device ID.
gpu() {
  local device="$test_tmp/devices/0000:00:02.0"
  mkdir -p "$device"
  echo "$1" >"$device/vendor"
  echo "$2" >"$device/device"
  echo 0x030000 >"$device/class"
  REYNARD_PCI_DEVICES_PATH="$test_tmp/devices" bash "$ROOT/bin/reynard-hw-intel-gfx12"
}

gpu 0x8086 0x9a49 || fail "Tiger Lake is Gfx12"
gpu 0x8086 0x46a6 || fail "Alder Lake is Gfx12"
gpu 0x8086 0xa788 || fail "Raptor Lake is Gfx12"
pass "Intel's Gfx12 graphics are found"

! gpu 0x8086 0x8a52 || fail "Ice Lake is Gfx11"
! gpu 0x8086 0x7d55 || fail "Meteor Lake is newer"
! gpu 0x10de 0x9a49 || fail "another maker's GPU with the same ID is not Intel's"
pass "other graphics are left alone"
