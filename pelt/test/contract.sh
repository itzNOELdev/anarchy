#!/bin/bash
# pelt contract tests. Assert Anarchy integration contracts hold.
# Usage: test/contract.sh
set -u

PASS=0
FAIL=0

ok() { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

LINK="$HOME/.local/state/anarchy/current/background"

if [[ -L $LINK ]]; then
  ok "background symlink exists"
else
  bad "background symlink exists"
fi

if command -v pelt >/dev/null 2>&1; then
  ok "pelt on PATH"
else
  bad "pelt on PATH"
fi

if [[ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pelt/peltd.sock" ]]; then
  ok "peltd socket exists"
else
  bad "peltd socket exists"
fi

STATUS=$(pelt status 2>/dev/null || true)
if printf '%s' "$STATUS" | grep -q '"status":"ok"'; then
  ok "pelt status replies ok"
else
  bad "pelt status replies ok"
fi

if printf '%s' "$STATUS" | grep -q '"engine":"shell"'; then
  if hyprctl layers 2>/dev/null | grep -q "anarchy-background"; then
    ok "shell background layer present (still)"
  else
    bad "shell background layer present (still)"
  fi
else
  if [[ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pelt/render.sock" ]]; then
    ok "render socket exists"
  else
    bad "render socket exists"
  fi
  if pelt render-status 2>/dev/null | grep -q '"status":"ok"'; then
    ok "pelt render-status replies ok"
  else
    bad "pelt render-status replies ok"
  fi
  if hyprctl layers 2>/dev/null | grep -q "pelt-background"; then
    ok "pelt-background layer present"
  else
    bad "pelt-background layer present"
  fi
fi

echo "pass=$PASS fail=$FAIL"
[[ $FAIL -eq 0 ]]
