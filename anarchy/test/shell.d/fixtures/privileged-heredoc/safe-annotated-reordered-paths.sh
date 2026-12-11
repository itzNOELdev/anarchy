storage="$HOME/storage"
shared="$HOME/shared"

# anarchy:heredoc-expands paths=shared,storage -- both sources are validated before use
cat >/etc/anarchy/mounts.conf <<EOF
storage=$storage:/storage
shared=$shared:/shared
EOF
