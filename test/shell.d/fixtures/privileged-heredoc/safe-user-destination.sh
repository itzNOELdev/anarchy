mkdir -p ~/.config/omarchy

cat >~/.config/omarchy/agent.conf <<EOF
helper=$HOME/.local/share/omarchy/bin/omarchy-agent
EOF

cat >"$HOME/.local/bin/omarchy-shim" <<EOF
exec "$ANARCHY_PATH/bin/omarchy-agent" "$@"
EOF
