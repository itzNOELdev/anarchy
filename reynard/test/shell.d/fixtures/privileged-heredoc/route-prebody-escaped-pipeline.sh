#!/bin/bash

cat <<EOF | \
  sudo tee /etc/reynard/review.conf
ExecStart=$HOME/.local/bin/payload
EOF
