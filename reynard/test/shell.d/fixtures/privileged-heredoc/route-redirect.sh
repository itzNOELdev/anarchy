# A plain redirect into /etc, no sudo: the command re-execs itself as root.
cat >/etc/reynard/agent.conf <<EOF
helper=$HOME/.local/share/reynard/bin/reynard-agent
EOF
