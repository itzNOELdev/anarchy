tmp=/tmp/anarchy-generated
copy=$tmp
cat >"$tmp" <<EOF
command=$HOME/.local/share/anarchy/bin/example
EOF
sudo install -m644 "$copy" /etc/anarchy/example.conf
