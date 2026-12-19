#!/bin/bash
DEV_NAME="Scala"
DEV_DETECT_TOOL="scala"
DEV_TOOLS="java@latest scala@latest scala-cli@latest"
DEV_REMOVE_TOOLS="scala scala-cli"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/dev-mise-combo.sh"
