#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT
bin="$test_tmp/bin"
mkdir -p "$bin"
export PATH="$bin:$PATH"

log="$test_tmp/log"
: >"$log"

cat >"$bin/bootc" <<'STUB'
#!/bin/bash
if [[ ${1:-} == status ]]; then
  printf '%s\n' "${BOOTC_STATUS_JSON:-}"
else
  printf 'bootc %s\n' "$*" >>"$LOG"
fi
STUB
cat >"$bin/gum" <<'STUB'
#!/bin/bash
exit 0
STUB
cat >"$bin/sudo" <<'STUB'
#!/bin/bash
exec "$@"
STUB
cat >"$bin/anarchy-state" <<'STUB'
#!/bin/bash
printf 'state %s\n' "$*" >>"$LOG"
STUB
cat >"$bin/anarchy-update-restart" <<'STUB'
#!/bin/bash
printf 'restart %s\n' "$*" >>"$LOG"
STUB
chmod +x "$bin"/*
export LOG="$log"

status_for() {
  BOOTC_STATUS_JSON="{\"status\":{\"booted\":{\"image\":{\"image\":{\"image\":\"$1\"}}}}}}" \
    "$ROOT/bin/anarchy-update-image-current"
}

[[ $(status_for ghcr.io/itznoeldev/anarchy:latest) == "normal" ]] ||
  fail "the base image reports the normal flavour"
[[ $(status_for ghcr.io/itznoeldev/anarchy-dx-nvidia:latest) == "dx" ]] ||
  fail "an -nvidia build reports its flavour without the GPU suffix"
[[ $(status_for ghcr.io/itznoeldev/anarchy-ax:latest) == "ax" ]] ||
  fail "ax is recognised as a flavour"
pass "image-current reads the booted flavour from bootc"

cat >"$bin/anarchy-hw-nvidia" <<'STUB'
#!/bin/bash
exit 0
STUB
chmod +x "$bin/anarchy-hw-nvidia"

"$ROOT/bin/anarchy-update-image-switch" gx >/dev/null
grep -qx 'bootc switch ghcr.io/itznoeldev/anarchy-gx-nvidia:latest' "$log" ||
  fail "an NVIDIA machine switches to the flavour's NVIDIA image" "$(cat "$log")"
grep -qx 'state set reboot-required' "$log" ||
  fail "switching images marks a reboot as required" "$(cat "$log")"
grep -qx 'restart --reboot-only' "$log" ||
  fail "switching images offers the reboot prompt" "$(cat "$log")"
pass "image-switch picks the NVIDIA build and queues a reboot"

: >"$log"
cat >"$bin/anarchy-hw-nvidia" <<'STUB'
#!/bin/bash
exit 1
STUB
chmod +x "$bin/anarchy-hw-nvidia"

"$ROOT/bin/anarchy-update-image-switch" ai >/dev/null
grep -qx 'bootc switch ghcr.io/itznoeldev/anarchy-ai:latest' "$log" ||
  fail "a machine without NVIDIA switches to the plain image" "$(cat "$log")"
pass "image-switch picks the plain build without NVIDIA hardware"

: >"$log"
if "$ROOT/bin/anarchy-update-image-switch" mx >"$test_tmp/out" 2>&1; then
  fail "image-switch refuses an unknown flavour"
fi
[[ ! -s $log ]] || fail "an unknown flavour does not touch bootc" "$(cat "$log")"
grep -q 'Usage: anarchy-update-image-switch' "$test_tmp/out" ||
  fail "an unknown flavour prints usage" "$(cat "$test_tmp/out")"
pass "image-switch rejects flavours Anarchy does not build"
