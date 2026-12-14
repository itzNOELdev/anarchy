#!/bin/bash
DEV_NAME="Zig"
DEV_DETECT_TOOL="zig"
DEV_TOOLS="zig@latest zls@latest"
DEV_REMOVE_TOOLS="zig zls"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/_dev-mise-combo.sh"
