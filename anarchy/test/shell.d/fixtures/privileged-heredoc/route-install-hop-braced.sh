tmp=/tmp/anarchy-generated
cat >"$tmp" <<EOF
command=$HOME/.local/share/anarchy/bin/example
EOF
sudo install -m644 "${tmp}" /etc/anarchy/example.conf
