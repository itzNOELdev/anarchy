#!/bin/bash
# Epic Games runs via Heroic on Linux.
exec "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/gaming-heroic.sh" "$@"
