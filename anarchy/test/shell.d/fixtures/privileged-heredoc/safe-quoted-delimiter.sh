cat <<'EOF' | sudo tee /etc/udev/rules.d/99-anarchy.rules >/dev/null
SUBSYSTEM=="power_supply", RUN+="/usr/bin/anarchy-powerprofiles-set $HOME"
EOF

cat <<"XML" | sudo tee /etc/anarchy/agent.xml >/dev/null
<config path="$HOME/.local/share/anarchy" />
XML
