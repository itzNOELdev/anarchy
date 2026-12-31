mkdir -p ~/.config/reynard

cat >~/.config/reynard/agent.conf <<EOF
helper=$HOME/.local/share/reynard/bin/reynard-agent
EOF

cat >"$HOME/.local/bin/reynard-shim" <<EOF
exec "$REYNARD_PATH/bin/reynard-agent" "$@"
EOF
