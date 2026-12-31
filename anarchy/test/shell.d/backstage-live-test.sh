#!/bin/bash

# Backstage on real windows in a hidden Hyprland: apps shown, hidden, limited, closed and
# paused at random, with the helper killed at any moment, after which nothing may stay held.
#
#   BACKSTAGE_ROUNDS=200 BACKSTAGE_SEED=7 bash test/shell.d/backstage-live-test.sh
#   BACKSTAGE_PARTS=service bash test/shell.d/backstage-live-test.sh

source "$(dirname "$0")/base-test.sh"

HELPER=$(command -v "${BACKSTAGE_HELPER:-backstage}") || { skip "no backstage; skipping Backstage on real windows"; exit 0; }
if [[ ${BACKSTAGE_LIVE:-} != "1" ]]; then
  compositor_reachable || { skip "no Wayland compositor; skipping Backstage on real windows"; exit 0; }
  compgen -G "/dev/dri/renderD*" >/dev/null || { skip "no graphics card; skipping Backstage on real windows"; exit 0; }
  [[ -S /run/user/$UID/systemd/private ]] || { skip "no systemd for this user; skipping Backstage on real windows"; exit 0; }
  # One of its own: it hides and closes windows.
  exec env -u ANARCHY_TEST_HEADLESS_ACTIVE -u ANARCHY_TEST_USE_LIVE_COMPOSITOR BACKSTAGE_LIVE=1 "$ROOT/test/headless" bash "$0"
fi

[[ ${ANARCHY_TEST_HEADLESS_ACTIVE:-} == "1" ]] || fail "Backstage on real windows runs in a hidden Hyprland only"
require_command foot

python3 "$SHELL_TEST_DIR/fixtures/backstage/live.py" "$ROOT" "$HELPER" || fail "Backstage on real windows"
