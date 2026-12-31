sudo dd status=none of=/etc/reynard/boot.conf <<EOF
cmdline=$boot_params
EOF
