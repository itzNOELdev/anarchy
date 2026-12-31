tmp=/tmp/reynard-generated
copy=$tmp
cat >"$tmp" <<EOF
command=$HOME/.local/share/reynard/bin/example
EOF
sudo install -m644 "$copy" /etc/reynard/example.conf
