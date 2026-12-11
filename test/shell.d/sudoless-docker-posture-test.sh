#!/bin/bash
#
# Docker is root-equivalent, so no automatic path may grant it. Raw input access
# is likewise excluded unless a feature that explicitly needs it is installed.

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT

# Docker group membership is granted in one place, the opt-in setup command.
# Nothing else that ships may add a user to the group.
grants=$(rg -n --no-heading -e '(usermod|gpasswd|groupmems|adduser)\b.*\bdocker\b' \
  "$ROOT/bin" "$ROOT/migrations" "$ROOT/default" "$ROOT/config" |
  grep -vE '^[^:]+:[0-9]+:\s*#' |
  grep -vE 'gpasswd (-d|--delete)' |
  grep -vF "$ROOT/bin/omarchy-security-sudoless-docker:" || true)
[[ -z $grants ]] || fail "only the sudoless Docker setup adds a user to the docker group" "$grants"
pass "only the sudoless Docker setup adds a user to the docker group"
