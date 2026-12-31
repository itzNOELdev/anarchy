tmp=$(mktemp)

cat >"$tmp" <<EOF
#!/bin/bash
exec "$HOME/.local/share/reynard/bin/reynard-agent" "$@"
EOF

sudo install -m 0755 "$tmp" /usr/local/bin/reynard-agent-shim
