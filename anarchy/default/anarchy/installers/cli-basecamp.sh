#!/bin/bash
CLI_NAME="Basecamp CLI"
CLI_BIN="basecamp"
CLI_URL="https://basecamp.com/install-cli"
CLI_SKIP_ENV="BASECAMP_SKIP_SETUP"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/_curl-cli-common.sh"
