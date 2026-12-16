#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_command python3

# Sniff's helpers read /proc and sysfs and edit the user's autostart entries;
# their unit tests run against the plugin's own Python files.
plugin="$ROOT/shell/plugins/panels/sniff"
if (cd "$ROOT/test/shell.d/fixtures/sniff" && PYTHONPATH="$plugin" python3 -B -m unittest -v test_manager test_metrics test_sampler); then
  pass "sniff helpers pass their unit tests"
else
  fail "sniff helpers pass their unit tests"
fi

