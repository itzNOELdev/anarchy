#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

if ! qml_test_runner=$(find_qml_test_runner); then
  skip "qt6 qmltestrunner not found; skipping filter input tests"
  exit 0
fi

output=$(QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software "$qml_test_runner" -input "$SHELL_TEST_DIR/filter-input/qml" -o -,txt 2>&1) ||
  fail "filter input types only what its panel leaves alone" "$output"
pass "filter input types only what its panel leaves alone"
