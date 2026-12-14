#!/bin/bash
# Verifies that the native initramfs splash (rouse) draws at boot, unlocks an
# encrypted LUKS2 disk when attached, and hands off seamlessly to greetd.

source "$(dirname -- "${BASH_SOURCE[0]}")/desktop.sh"

test_boot_splash_hands_off() {
  local boot_journal masked_state

  boot_journal=$(root_vm journalctl -b --no-pager) || return 1

  grep -q 'anarchy-splash: drawing on ' <<<"$boot_journal" || {
    echo "missing 'anarchy-splash: drawing on' in boot journal" >&2
    return 1
  }
  if grep -q 'Failed to start anarchy-splash.service' <<<"$boot_journal"; then
    echo "anarchy-splash.service failed in initramfs" >&2
    return 1
  fi

  grep -q 'anarchy-splash-hold.*holding /dev/dri/' <<<"$boot_journal" || {
    echo "anarchy-splash-hold did not hold DRM device from rouse" >&2
    return 1
  }

  masked_state=$(root_vm systemctl show -p LoadState --value plymouth-start.service)
  [[ $masked_state == "masked" ]] || {
    echo "expected plymouth-start.service masked, got '$masked_state'" >&2
    return 1
  }

  if [[ -n ${LUKS_UUID:-} ]]; then
    root_vm test -b "/dev/mapper/luks-$LUKS_UUID" || {
      echo "expected /dev/mapper/luks-$LUKS_UUID unlocked via rouse" >&2
      return 1
    }
  fi

  wait_for 100 greeter_visible || {
    echo "greetd did not expose the anarchy-splash adoption layer" >&2
    return 1
  }
  qmp screenshot "$out/greeter-splash.png" || true

  # Every frame captured after LUKS unlocking should remain non-blank through switch-root.
  if [[ -n ${LUKS_UUID:-} ]]; then
    local shot size blank_after_unlock=0 saw_unlock=0
    for shot in "$out"/luks-prompt.png "$out"/luks-wrong.png "$out"/luks-unlocking.png; do
      [[ -f $shot ]] || continue
      size=$(stat -c %s "$shot")
      if (( size <= 3200 )); then
        echo "blank screen captured in ${shot##*/} ($size bytes)" >&2
        blank_after_unlock=1
      fi
      saw_unlock=1
    done
    (( saw_unlock && ! blank_after_unlock ))
  fi
}

test_boot_splash_hands_off
echo "ok - test_boot_splash_hands_off"
