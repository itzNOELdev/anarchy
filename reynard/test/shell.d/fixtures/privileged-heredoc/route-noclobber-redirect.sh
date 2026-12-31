# `>|` is a plain redirect with noclobber overridden, not a redirect into a pipe.
cat >|/etc/reynard/agent.conf <<EOF
helper=$HOME/.local/share/reynard/bin/reynard-agent
EOF
