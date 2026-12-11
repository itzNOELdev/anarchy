#!/bin/bash

cat <<EOF | \
  sudo tee /etc/anarchy/review.conf
ExecStart=$HOME/.local/bin/payload
EOF
