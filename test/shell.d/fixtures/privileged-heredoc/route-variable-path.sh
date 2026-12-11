DROP_IN=/etc/systemd/system/anarchy-agent.service.d/override.conf

cat <<EOF | sudo tee "$DROP_IN" >/dev/null
[Service]
ExecStart=$ANARCHY_PATH/bin/anarchy-agent
EOF
