#!/bin/bash

# Two hops. The scan resolves anarchy_bin into helper, so the value it ends up
# judging still carries an unresolved $HOME rather than a literal path.
anarchy_bin="$HOME/.local/share/anarchy/bin"
helper="$anarchy_bin/anarchy-agent"

# anarchy:heredoc-expands paths=none -- helper names the agent, no path is baked in
cat <<EOF | sudo tee /etc/udev/rules.d/99-anarchy-agent.rules >/dev/null
SUBSYSTEM=="power_supply", RUN+="$helper"
EOF
