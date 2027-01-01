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
printf 'bootc %s\n' "$*" >>"$LOG"
STUB
cat >"$bin/ostree" <<'STUB'
#!/bin/bash
[[ ${1:-} == "admin" && ${2:-} == "status" && ${3:-} == "--json" ]] || exit 1
printf '{"deployments":[{"checksum":"8289a7af3aa716c3fbfb6a8597b6b8c33b38848ff99eb61c893977e71a95ec05","stateroot":"default","serial":1,"booted":true}]}\n'
STUB
cat >"$bin/gum" <<'STUB'
#!/bin/bash
exit 0
STUB
cat >"$bin/sudo" <<'STUB'
#!/bin/bash
exec "$@"
STUB
cat >"$bin/reynard-state" <<'STUB'
#!/bin/bash
printf 'state %s\n' "$*" >>"$LOG"
STUB
cat >"$bin/reynard-update-restart" <<'STUB'
#!/bin/bash
printf 'restart %s\n' "$*" >>"$LOG"
STUB
chmod +x "$bin"/*
export LOG="$log"

ostree_root="$test_tmp/ostree"
deploy_dir="$ostree_root/deploy/default/deploy"
mkdir -p "$deploy_dir"

# Another deployment of the same content, which must not be read instead.
printf '[origin]\ncontainer-image-reference=ostree-unverified-registry:example.com/other:old\n' \
  >"$deploy_dir/8289a7af3aa716c3fbfb6a8597b6b8c33b38848ff99eb61c893977e71a95ec05.0.origin"

status_for() {
  printf '[origin]\ncontainer-image-reference=%s\n' "$1" \
    >"$deploy_dir/8289a7af3aa716c3fbfb6a8597b6b8c33b38848ff99eb61c893977e71a95ec05.1.origin"
  REYNARD_OSTREE_ROOT="$ostree_root" "$ROOT/bin/reynard-update-image-current"
}

[[ $(status_for "ostree-unverified-registry:ghcr.io/reynard-linux/reynard-sx:latest") == "sx" ]] ||
  fail "a plain build reports its edition"
[[ $(status_for "ostree-unverified-registry:ghcr.io/reynard-linux/reynard-dx-nvidia:latest") == "dx" ]] ||
  fail "an -nvidia build reports its edition without the GPU suffix"
[[ $(status_for "ostree-image-signed:docker://ghcr.io/reynard-linux/reynard-ax:latest") == "unknown" ]] ||
  fail "an image that is no longer built is no edition"
[[ $(status_for "ostree-unverified-image:docker://ghcr.io/reynard-linux/reynard-gx@sha256:abc123") == "gx" ]] ||
  fail "a digest-pinned ref still reports its edition"
pass "image-current reads the booted edition from the ostree origin"

cat >"$bin/reynard-hw-nvidia" <<'STUB'
#!/bin/bash
exit 0
STUB
chmod +x "$bin/reynard-hw-nvidia"

"$ROOT/bin/reynard-update-image-switch" gx >/dev/null
grep -qx 'bootc switch ghcr.io/reynard-linux/reynard-gx-nvidia:latest' "$log" ||
  fail "an NVIDIA machine switches to the edition's NVIDIA image" "$(cat "$log")"
grep -qx 'state set reboot-required' "$log" ||
  fail "switching images marks a reboot as required" "$(cat "$log")"
grep -qx 'restart --reboot-only' "$log" ||
  fail "switching images offers the reboot prompt" "$(cat "$log")"
pass "image-switch picks the NVIDIA build and queues a reboot"

: >"$log"
cat >"$bin/reynard-hw-nvidia" <<'STUB'
#!/bin/bash
exit 1
STUB
chmod +x "$bin/reynard-hw-nvidia"

"$ROOT/bin/reynard-update-image-switch" dx >/dev/null
grep -qx 'bootc switch ghcr.io/reynard-linux/reynard-dx:latest' "$log" ||
  fail "a machine without NVIDIA switches to the plain image" "$(cat "$log")"
pass "image-switch picks the plain build without NVIDIA hardware"

: >"$log"
printf '#!/bin/bash\nprintf "pkexec " >>"$LOG"\nexec "$@"\n' >"$bin/pkexec"
chmod +x "$bin/pkexec"
REYNARD_ADMIN_GROUP=nobody-here "$ROOT/bin/reynard-update-image-switch" dx >/dev/null
grep -qx 'pkexec bootc switch ghcr.io/reynard-linux/reynard-dx:latest' "$log" ||
  fail "someone sudo refuses can have an administrator type their password" "$(cat "$log")"
pass "image-switch lets an administrator approve it for somebody else"

: >"$log"
echo '{"default":{"edition":"deny"}}' >"$test_tmp/permissions.json"
if REYNARD_ADMIN_GROUP=nobody-here REYNARD_PERMISSIONS_FILE="$test_tmp/permissions.json" "$ROOT/bin/reynard-update-image-switch" dx >/dev/null 2>&1; then
  fail "image-switch refuses somebody administrators don't let"
fi
[[ ! -s $log ]] || fail "a refused switch never asks for a password" "$(cat "$log")"
pass "image-switch refuses somebody administrators don't let"

: >"$log"
if "$ROOT/bin/reynard-update-image-switch" mx >"$test_tmp/out" 2>&1; then
  fail "image-switch refuses an unknown edition"
fi
[[ ! -s $log ]] || fail "an unknown edition does not touch bootc" "$(cat "$log")"
grep -q 'Usage: reynard-update-image-switch' "$test_tmp/out" ||
  fail "an unknown edition prints usage" "$(cat "$test_tmp/out")"
pass "image-switch rejects editions Reynard does not build"
