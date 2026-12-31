if true; then
  cat <<-EOF | sudo tee /etc/reynard/indented.conf >/dev/null
	helper=$HOME/.local/share/reynard/bin/reynard-agent
	EOF
fi
