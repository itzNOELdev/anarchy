# `>|` is a plain redirect with noclobber overridden, not a redirect into a pipe.
cat >|/etc/anarchy/agent.conf <<EOF
helper=$HOME/.local/share/anarchy/bin/anarchy-agent
EOF
