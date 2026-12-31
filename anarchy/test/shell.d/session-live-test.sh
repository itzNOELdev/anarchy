#!/bin/bash

# Real windows in a hidden Hyprland with Anarchy's config: arranged at random, saved,
# closed or killed, and opened again, which has to end where it began.
#
#   SESSION_ROUNDS=40 SESSION_SEED=7 bash test/shell.d/session-live-test.sh

source "$(dirname "$0")/base-test.sh"

if [[ ${SESSION_LIVE:-} != "1" ]]; then
  compositor_reachable || { skip "no Wayland compositor; skipping sessions of real windows"; exit 0; }
  compgen -G "/dev/dri/renderD*" >/dev/null || { skip "no graphics card; skipping sessions of real windows"; exit 0; }
  # One of its own: it loads another config and takes monitors away.
  exec env -u ANARCHY_TEST_HEADLESS_ACTIVE -u ANARCHY_TEST_USE_LIVE_COMPOSITOR SESSION_LIVE=1 "$ROOT/test/headless" bash "$0"
fi

[[ ${ANARCHY_TEST_HEADLESS_ACTIVE:-} == "1" && -f $XDG_RUNTIME_DIR/../cfg/hyprland.lua ]] ||
  fail "sessions of real windows run in a hidden Hyprland only"
require_command foot

python3 "$SHELL_TEST_DIR/fixtures/session/live.py" "$ROOT" || fail "sessions of real windows come back"
