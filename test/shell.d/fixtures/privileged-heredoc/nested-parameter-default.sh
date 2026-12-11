#!/bin/bash

# anarchy:heredoc-expands paths=none -- review regression fixture
sudo tee /etc/anarchy/review.conf >/dev/null <<EOF
ExecStart=${target:-$HOME/.local/bin/payload}
EOF
