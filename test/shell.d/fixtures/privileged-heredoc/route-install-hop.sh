tmp=$(mktemp)

cat >"$tmp" <<EOF
#!/bin/bash
exec "$HOME/.local/share/anarchy/bin/anarchy-agent" "$@"
EOF

sudo install -m 0755 "$tmp" /usr/local/bin/anarchy-agent-shim
