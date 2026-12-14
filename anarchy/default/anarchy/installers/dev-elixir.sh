#!/bin/bash
DEV_NAME="Elixir"
DEV_DETECT_TOOL="elixir"
DEV_TOOLS="erlang@latest elixir@latest"
DEV_REMOVE_TOOLS="elixir erlang"
post_install() { mise x elixir -- mix local.hex --force; }
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/_dev-mise-combo.sh"
