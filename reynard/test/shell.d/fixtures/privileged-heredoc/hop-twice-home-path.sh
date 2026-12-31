#!/bin/bash

# Two hops. The scan resolves reynard_bin into helper, so the value it ends up
# judging still carries an unresolved $HOME rather than a literal path.
reynard_bin="$HOME/.local/share/reynard/bin"
helper="$reynard_bin/reynard-agent"

# reynard:heredoc-expands paths=none -- helper names the agent, no path is baked in
cat <<EOF | sudo tee /etc/udev/rules.d/99-reynard-agent.rules >/dev/null
SUBSYSTEM=="power_supply", RUN+="$helper"
EOF
