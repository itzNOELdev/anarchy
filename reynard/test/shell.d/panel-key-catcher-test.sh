#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

if ! qml_test_runner=$(find_qml_test_runner); then
  skip "qt6 qmltestrunner not found; skipping panel key catcher tests"
  exit 0
fi

output=$(QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software "$qml_test_runner" -input "$SHELL_TEST_DIR/panel-key-catcher/qml" -o -,txt 2>&1) ||
  fail "panel key catcher passes modifiers with text keys" "$output"
pass "panel key catcher passes modifiers with text keys"
