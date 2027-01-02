#!/bin/bash
# Virtual machines, on top of dx.
source /ctx/common.sh
has dx || exit 0

LIBVIRT=(
  libvirt-nss libvirt-dbus libvirt-client libvirt-ssh-proxy libvirt-client-qemu
  libvirt-login-shell libvirt-daemon libvirt-daemon-common libvirt-daemon-lock
  libvirt-daemon-log libvirt-daemon-proxy libvirt-daemon-plugin-lockd
  libvirt-daemon-config-network libvirt-daemon-config-nwfilter
  libvirt-daemon-driver-lxc libvirt-daemon-driver-qemu libvirt-daemon-driver-secret
  libvirt-daemon-driver-network libvirt-daemon-driver-nodedev
  libvirt-daemon-driver-nwfilter libvirt-daemon-driver-interface
  libvirt-daemon-driver-storage libvirt-daemon-driver-storage-zfs
)

# Whole computers and single programs, with any processor.
QEMU=(
  qemu qemu-kvm qemu-ui-dbus qemu-docs qemu-rdp qemu-user qemu-user-static qemu-user-binfmt
)

HOST_TOOLS=(
  lshw tuna passt usbip swtpm libnbd nbdkit mdevctl dnsmasq numactl pciutils
  usbredir driverctl edk2-ovmf sg3_utils nfs-utils libguestfs swtpm-tools bridge-utils
  iptables-nft spice-server guestfs-tools python3-libvirt inxi
  nvme-cli dmidecode smartmontools
)

MANAGERS=(
  virt-top virtiofsd virt-viewer virt-install virt-manager virtnbdbackup virt-bootstrap
  virt-lightning incus incus-ui incus-tools incus-client
)

# Looking Glass shows a virtual machine that has a graphics card to itself. The
# client has to be of the same release as the kvmfr module.
LOOKING_GLASS=(
  kvmfr-kmod-common looking-glass-client
)

install_rpms $(kmods kvmfr) \
  "${LIBVIRT[@]}" "${QEMU[@]}" "${HOST_TOOLS[@]}" \
  "${MANAGERS[@]}" "${LOOKING_GLASS[@]}"

# libvirt lets a machine open only the devices listed here: its own list, and
# Looking Glass's. Fails when libvirt's list moves, as it then needs a look.
conf=/etc/libvirt/qemu.conf
grep -q '^#cgroup_device_acl = \[$' "$conf"
cat >>"$conf" <<'EOF'

# Looking Glass (kvmfr)
cgroup_device_acl = [
    "/dev/null", "/dev/full", "/dev/zero",
    "/dev/random", "/dev/urandom",
    "/dev/ptmx", "/dev/userfaultfd",
    "/dev/kvmfr0"
]
EOF

# A name that fits under an icon.
desktop=/usr/share/applications/virt-manager.desktop
grep -q '^Name=Virtual Machine Manager$' "$desktop"
sed -i 's/^Name=.*/Name=VM Manager/; /^Name\[/d' "$desktop"
