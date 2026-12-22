#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin=$test_tmp/bin
log=$test_tmp/log
mode_file=$test_tmp/mode
pci=$test_tmp/pci
one_pci=$test_tmp/one-pci
mkdir -p "$mock_bin" "$pci/0000:00:02.0" "$pci/0000:01:00.0" "$one_pci/0000:00:02.0"
printf '0x030000\n' >"$pci/0000:00:02.0/class"
printf '0x030200\n' >"$pci/0000:01:00.0/class"
printf '0x030000\n' >"$one_pci/0000:00:02.0/class"
printf 'Integrated\n' >"$mode_file"
: >"$log"

# cardwire stub: get answers from the mode file, set records and updates it.
cat >"$mock_bin/cardwire" <<EOF
#!/bin/bash
case "\${1:-}" in
  get) printf 'Current Mode: %s\nAvailable Mode: integrated, hybrid, smart\n' "\$(cat "$mode_file")" ;;
  set) printf 'set %s\n' "\$2" >>"$log"; printf '%s\n' "\$2" >"$mode_file" ;;
esac
EOF

# sudo stub: everything runs for real against the stubs above.
cat >"$mock_bin/sudo" <<'EOF'
#!/bin/bash
if [[ $1 == rm ]]; then
  printf 'sudo %s\n' "$*" >>"$LOG"
  exit 0
fi
exec "$@"
EOF

printf '#!/bin/bash\nexit "${GUM_EXIT:-0}"\n' >"$mock_bin/gum"
chmod +x "$mock_bin"/*

hw() {
  LOG=$log ANARCHY_PCI_DEVICES_PATH=$pci PATH="$mock_bin:$ROOT/bin:$PATH" "$ROOT/bin/anarchy-hw-hybrid-gpu" "$@"
}

toggle() {
  LOG=$log ANARCHY_PATH="$ROOT" ANARCHY_PCI_DEVICES_PATH=$pci PATH="$mock_bin:$ROOT/bin:$PATH" "$ROOT/bin/anarchy-device-gpu-hybrid" "$@"
}

# Detection counts display controllers, and --mode reads cardwire's answer.
hw || fail "two display controllers count as hybrid"
[[ $(hw --mode) == "integrated" ]] || fail "--mode prints cardwire's mode lowercased, got: $(hw --mode)"
printf 'Smart\n' >"$mode_file"
[[ $(hw --mode) == "smart" ]] || fail "--mode follows cardwire into smart mode, got: $(hw --mode)"
if LOG=$log ANARCHY_PCI_DEVICES_PATH=$one_pci PATH="$mock_bin:$ROOT/bin:$PATH" "$ROOT/bin/anarchy-hw-hybrid-gpu" --mode; then
  fail "a single GPU is not hybrid"
fi
pass "hybrid detection counts GPUs and --mode reports cardwire's mode"

# Bare toggle flips integrated to hybrid and clears the supergfx leftovers.
printf 'Integrated\n' >"$mode_file"
: >"$log"
toggle || fail "toggle from integrated succeeds" "$(cat "$log")"
grep -qx "set hybrid" "$log" || fail "toggle from integrated sets hybrid" "$(cat "$log")"
pass "bare toggle flips integrated to hybrid"

# An explicit mode argument sets exactly that mode, once.
toggle smart || fail "toggle to smart succeeds" "$(cat "$log")"
grep -qx "set smart" "$log" || fail "explicit smart argument sets smart" "$(cat "$log")"
lines=$(wc -l <"$log")
toggle smart || fail "choosing the current mode succeeds" "$(cat "$log")"
[[ $(wc -l <"$log") == "$lines" ]] || fail "choosing the current mode does not call cardwire again" "$(cat "$log")"
pass "an explicit mode sets it once and repeats are no-ops"

# Declining the confirmation changes nothing; a bogus mode is refused.
printf 'Hybrid\n' >"$mode_file"
: >"$log"
GUM_EXIT=1 toggle || fail "declining the confirmation succeeds without changing anything" "$(cat "$log")"
grep -q "^set " "$log" && fail "declining the confirmation does not call cardwire" "$(cat "$log")"
if toggle bogus 2>/dev/null; then
  fail "an unknown mode argument is refused"
fi
pass "declining and bogus modes change nothing"

# Without cardwire the toggle explains itself, and --mode assumes hybrid.
# Stub the presence helpers rather than narrowing PATH: hosts with cardwire
# installed would otherwise leak the real binary into this case.
no_cardwire_bin=$test_tmp/no-cardwire-bin
mkdir -p "$no_cardwire_bin"
cat >"$no_cardwire_bin/anarchy-cmd-missing" <<EOF
#!/bin/bash
if [[ \${1:-} == cardwire ]]; then exit 0; fi
exec "$ROOT/bin/anarchy-cmd-missing" "\$@"
EOF
cat >"$no_cardwire_bin/anarchy-cmd-present" <<EOF
#!/bin/bash
if [[ \${1:-} == cardwire ]]; then exit 1; fi
exec "$ROOT/bin/anarchy-cmd-present" "\$@"
EOF
chmod +x "$no_cardwire_bin"/*
if LOG=$log ANARCHY_PATH="$ROOT" ANARCHY_PCI_DEVICES_PATH=$pci PATH="$no_cardwire_bin:$ROOT/bin:$PATH" "$ROOT/bin/anarchy-device-gpu-hybrid" smart 2>/dev/null; then
  fail "toggle refuses when cardwire is missing"
fi
[[ $(LOG=$log ANARCHY_PATH="$ROOT" ANARCHY_PCI_DEVICES_PATH=$pci PATH="$no_cardwire_bin:$ROOT/bin:$PATH" "$ROOT/bin/anarchy-hw-hybrid-gpu" --mode) == "hybrid" ]] ||
  fail "--mode without cardwire assumes hybrid"
pass "missing cardwire fails the toggle cleanly and --mode falls back to hybrid"
