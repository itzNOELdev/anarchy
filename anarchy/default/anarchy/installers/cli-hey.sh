#!/bin/bash
CLI_NAME="HEY CLI"
CLI_BIN="hey"
CLI_URL="https://hey.com/install-cli"
CLI_SKIP_ENV="HEY_SKIP_SETUP"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/_curl-cli-common.sh"
