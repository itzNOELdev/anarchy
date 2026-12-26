#!/bin/bash

# A closed panel gives its content's memory back, unless text was left in it.

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_quickshell "panel content"

run_qml_fixture panel-content "a closed panel lets its content go, and keeps typed text" Ui Commons
