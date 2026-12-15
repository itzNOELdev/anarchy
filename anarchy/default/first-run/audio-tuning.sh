#!/bin/bash

# Apply the speaker tuning for this laptop. Runs at first login, once the
# session's audio server is up and the speaker sink the tuning targets exists.
#
# A no-op on machines no tuning matches.

set -euo pipefail

anarchy-audio-tuning on
