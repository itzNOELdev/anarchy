#!/bin/bash

# The lock screen beside the password: the hint, music, layouts and power, by
# keyboard and by mouse. Whatever they do, letters are the password's.

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_quickshell "lock extras test"

run_qml_fixture lock-extras "the hint, music, layouts and power work beside the password" Ui Commons
