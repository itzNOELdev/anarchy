#!/bin/bash
# Verifies the initramfs splash start script copies the theme colors and
# scales published on the ESP into /run/anarchy-splash before rouse runs:
# seeds distinctive colors on the ESP, reboots, and checks the new boot's
# journal for the publish line plus the accent color on screen.

source "$(dirname -- "${BASH_SOURCE[0]}")/desktop.sh"

test_esp_colors_reach_rouse() {
  root_vm bash -ec '
    mkdir -p /boot/efi/anarchy
    printf "background=#101010\nforeground=#fafafa\naccent=#ff00ff\nerror=#ff00ff\n" > /boot/efi/anarchy/splash-colors
    printf "* 1.6\n" > /boot/efi/anarchy/splash-scale
  ' || return 1

  local old_boot
  old_boot=$(ssh_vm cat /proc/sys/kernel/random/boot_id) || return 1
  root_vm systemctl --no-block reboot || true

  # Capture the boot splash while the guest comes back up.
  (
    for frame in 1 2 3 4 5 6 7 8 9 10 11 12; do
      qmp screenshot "$out/esp-splash-$frame.png" || break
      sleep 1
    done
  ) >"$out/esp-capture.log" 2>&1 &
  local capture_pid=$!

  booted_again() {
    local boot
    boot=$(ssh_vm cat /proc/sys/kernel/random/boot_id 2>/dev/null) && [[ $boot != "$old_boot" ]]
  }
  if ! wait_for 300 booted_again; then
    echo "guest did not come back after reboot" >&2
    kill "$capture_pid" 2>/dev/null || true
    return 1
  fi
  wait "$capture_pid" 2>/dev/null || true

  local boot_journal
  boot_journal=$(root_vm journalctl -b --no-pager) || return 1
  grep -q 'anarchy-splash: published splash colors and scale from the ESP' <<<"$boot_journal" || {
    echo "missing 'published splash colors and scale from the ESP' in boot journal" >&2
    return 1
  }

  wait_for 100 greeter_visible || {
    echo "greetd did not expose the anarchy-splash adoption layer" >&2
    return 1
  }
  qmp screenshot "$out/esp-greeter.png" || true

  # The seeded accent (#ff00ff) is not in any built-in palette: finding it
  # in a boot screenshot proves rouse drew with the ESP colors.
  if ! python3 - "$out"/esp-splash-*.png "$out/esp-greeter.png" <<'PYTHON'; then
import sys
from PIL import Image

target = (255, 0, 255)
found = False
for path in sorted(set(sys.argv[1:])):
    try:
        im = Image.open(path).convert("RGB")
    except Exception:
        continue
    im.thumbnail((480, 480))
    hit = any(all(abs(a - b) <= 16 for a, b in zip(px, target)) for px in im.getdata())
    print(path, "magenta" if hit else "no magenta")
    found = found or hit
sys.exit(0 if found else 1)
PYTHON
    echo "seeded accent #ff00ff not found in any boot screenshot" >&2
    return 1
  fi
}

test_esp_colors_reach_rouse
echo "ok - test_esp_colors_reach_rouse"
