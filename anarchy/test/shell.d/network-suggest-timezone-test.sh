#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

# The desktop can suggest local time on a direct connection. A VPN must
# suppress the lookup itself, including when it only takes the IPv6 route.
export XDG_RUNTIME_DIR=$tmpdir
export profile=12345678-1234-1234-1234-123456789abc
ip() {
  if [[ $3 == *:* ]]; then
    echo "$3 dev ${ipv6:-wlan0}"
  else
    echo "$3 dev wlan0"
  fi
}
nmcli() { printf '%s\n%s\n' wifi "$profile"; }
# wttr.in answers ?format=%Z with the zone name and a newline.
curl() { echo lookup >"$XDG_RUNTIME_DIR/lookup"; printf '%s\n' "$guess"; }
timedatectl() {
  if [[ $1 == "show" ]]; then
    echo America/New_York
  elif [[ $* == *set-timezone* ]]; then
    echo "$*" >>"$XDG_RUNTIME_DIR/changes"
  else
    printf '%s\n' America/Toronto Europe/Copenhagen
  fi
}
anarchy-notification-send() { echo "$*" >>"$XDG_RUNTIME_DIR/events"; }
anarchy-shell() { :; }
export -f ip nmcli curl timedatectl anarchy-notification-send anarchy-shell

suggest="$ROOT/bin/anarchy-network-suggest-timezone"
export guess=Europe/Copenhagen
ipv6=tailscale0 "$suggest"
[[ ! -e $tmpdir/lookup ]] || fail "a VPN route skips geolocation"
guess=America/Toronto "$suggest"
guess=Unknown/City "$suggest"
guess="Unknown location; please try ~-33.86,151.21" "$suggest"
[[ ! -e $tmpdir/events ]] || fail "equal offsets, invalid zones and error replies stay silent"
"$suggest"
"$suggest"
[[ $(<"$tmpdir/events") == *"Switch to Copenhagen time?"* && $(wc -l <"$tmpdir/events") == 1 ]] ||
  fail "only a valid change of local time prompts, once per connection" "$(<"$tmpdir/events")"
profile=aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa "$suggest" switch "$profile" America/New_York "$guess"
[[ ! -e $tmpdir/changes ]] || fail "suggestions and stale clicks leave the clock alone"
"$suggest" switch "$profile" America/New_York "$guess"
[[ $(<"$tmpdir/changes") == "--no-ask-password set-timezone Europe/Copenhagen" ]] ||
  fail "accepting the current suggestion sets the offered zone"
pass "timezone suggestions respect VPN routes, dismissals and network changes"
