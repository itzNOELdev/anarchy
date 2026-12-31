cat <<'EOF' | sudo tee /etc/udev/rules.d/99-reynard.rules >/dev/null
SUBSYSTEM=="power_supply", RUN+="/usr/bin/reynard-powerprofiles-set $HOME"
EOF

cat <<"XML" | sudo tee /etc/reynard/agent.xml >/dev/null
<config path="$HOME/.local/share/reynard" />
XML
