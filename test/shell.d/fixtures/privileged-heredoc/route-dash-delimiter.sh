if true; then
  cat <<-EOF | sudo tee /etc/anarchy/indented.conf >/dev/null
	helper=$HOME/.local/share/anarchy/bin/anarchy-agent
	EOF
fi
