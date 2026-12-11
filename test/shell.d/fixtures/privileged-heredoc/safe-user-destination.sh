mkdir -p ~/.config/anarchy

cat >~/.config/anarchy/agent.conf <<EOF
helper=$HOME/.local/share/anarchy/bin/anarchy-agent
EOF

cat >"$HOME/.local/bin/anarchy-shim" <<EOF
exec "$ANARCHY_PATH/bin/anarchy-agent" "$@"
EOF
