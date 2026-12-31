DROP_IN=/etc/systemd/system/reynard-agent.service.d/override.conf

cat <<EOF | sudo tee "$DROP_IN" >/dev/null
[Service]
ExecStart=$REYNARD_PATH/bin/reynard-agent
EOF
