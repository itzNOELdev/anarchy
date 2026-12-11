# A plain redirect into /etc, no sudo: the command re-execs itself as root.
cat >/etc/anarchy/agent.conf <<EOF
helper=$HOME/.local/share/anarchy/bin/anarchy-agent
EOF
