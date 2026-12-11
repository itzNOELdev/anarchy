# anarchy:heredoc-expands paths=none -- the positional argument is a scalar
sudo tee /etc/anarchy/example.conf <<EOF
argument=$1
command=$HOME/.local/share/anarchy/bin/example
EOF
