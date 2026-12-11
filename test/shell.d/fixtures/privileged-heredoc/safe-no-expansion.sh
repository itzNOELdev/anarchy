cat <<EOF | sudo tee /etc/udev/rules.d/99-anarchy.rules >/dev/null
SUBSYSTEM=="power_supply", ATTR{type}=="Mains", RUN+="/usr/bin/anarchy-powerprofiles-set"
EOF
