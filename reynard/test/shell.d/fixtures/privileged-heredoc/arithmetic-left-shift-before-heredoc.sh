mask=$((1 << bits))

cat >/etc/reynard/agent.conf <<EOF
helper=$HOME/.local/share/reynard/bin/reynard-agent
EOF
