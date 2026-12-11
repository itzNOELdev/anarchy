sudo dd status=none of=/etc/anarchy/boot.conf <<EOF
cmdline=$boot_params
EOF
