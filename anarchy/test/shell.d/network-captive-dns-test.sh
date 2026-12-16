#!/bin/bash

set -euo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

hook="$ROOT/etc/NetworkManager/dispatcher.d/95-anarchy-captive-dns"
helper="$ROOT/bin/anarchy-network-captive-dns"

[[ -x $hook ]] || fail "95-anarchy-captive-dns dispatcher script is executable"
pass "95-anarchy-captive-dns dispatcher script is executable"
[[ -x $helper ]] || fail "anarchy-network-captive-dns helper is executable"
pass "anarchy-network-captive-dns helper is executable"

for action in up reapply dhcp4-change vpn-up pre-down; do
  "$hook" wlan0 "$action" || fail "dispatcher ignores $action"
done
pass "dispatcher ignores up, reapply, dhcp4-change, vpn-up, and pre-down"

python3 "$ROOT/test/shell.d/fixtures/network-captive-dns/test_captive_dns.py" -v
pass "captive DNS helper unit tests pass"
