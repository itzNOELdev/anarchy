cat <<EOF | sudo tee /etc/udev/rules.d/99-reynard.rules >/dev/null
SUBSYSTEM=="power_supply", ATTR{type}=="Mains", RUN+="/usr/bin/reynard-powerprofiles-set"
EOF
