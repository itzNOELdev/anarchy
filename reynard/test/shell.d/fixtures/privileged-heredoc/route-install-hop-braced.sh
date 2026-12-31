tmp=/tmp/reynard-generated
cat >"$tmp" <<EOF
command=$HOME/.local/share/reynard/bin/example
EOF
sudo install -m644 "${tmp}" /etc/reynard/example.conf
