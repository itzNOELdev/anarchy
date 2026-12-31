# reynard:heredoc-expands paths=none -- the positional argument is a scalar
sudo tee /etc/reynard/example.conf <<EOF
argument=$1
command=$HOME/.local/share/reynard/bin/example
EOF
