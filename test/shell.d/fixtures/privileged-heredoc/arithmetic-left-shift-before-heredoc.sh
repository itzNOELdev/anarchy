mask=$((1 << bits))

cat >/etc/anarchy/agent.conf <<EOF
helper=$HOME/.local/share/anarchy/bin/anarchy-agent
EOF
