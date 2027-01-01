#!/bin/bash

set -euo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

REYNARD_PATH="$ROOT" python "$ROOT/test/shell.d/input-method-checks.py"
REYNARD_PATH="$ROOT" python "$ROOT/test/shell.d/typing-setup-checks.py"
