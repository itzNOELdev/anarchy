#!/bin/bash

# reynard:heredoc-expands paths=none -- review regression fixture
sudo tee /etc/reynard/review.conf >/dev/null <<EOF
ExecStart=${target:-$HOME/.local/bin/payload}
EOF
