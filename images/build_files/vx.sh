#!/bin/bash
# Virtual machines, on top of dx.
source /ctx/common.sh
has vx || exit 0

LIBVIRT=(
  libvirt libvirt-nss libvirt-dbus libvirt-client libvirt-ssh-proxy libvirt-daemon-kvm
  libvirt-daemon-lxc libvirt-daemon-log libvirt-login-shell libvirt-client-qemu
  libvirt-daemon-qemu libvirt-daemon-lock libvirt-daemon-proxy libvirt-daemon-common
  libvirt-daemon-driver-lxc libvirt-daemon-driver-qemu libvirt-daemon-plugin-lockd
  libvirt-daemon-driver-secret libvirt-daemon-plugin-sanlock
  libvirt-daemon-config-network libvirt-daemon-driver-network
  libvirt-daemon-driver-nodedev libvirt-daemon-config-nwfilter
  libvirt-daemon-driver-nwfilter libvirt-daemon-driver-interface
  libvirt-daemon-driver-storage-rbd libvirt-daemon-driver-storage-zfs
  libvirt-daemon-driver-storage-core libvirt-daemon-driver-storage-disk
  libvirt-daemon-driver-storage-scsi libvirt-daemon-driver-storage-mpath
  libvirt-daemon-driver-storage-iscsi libvirt-daemon-driver-storage-gluster
  libvirt-daemon-driver-storage-logical libvirt-daemon-driver-storage-iscsi-direct
)

QEMU=(
  qemu-img qemu-kvm qemu-rdp qemu-docs qemu-tools qemu-ui-gtk qemu-ui-sdl qemu-common
  qemu-ui-dbus qemu-ui-curses qemu-block-nfs qemu-block-rbd qemu-block-ssh
  qemu-pr-helper qemu-ui-opengl qemu-block-dmg qemu-audio-dbus qemu-audio-alsa
  qemu-block-curl qemu-char-spice qemu-block-iscsi qemu-audio-spice qemu-block-blkio
  qemu-sanity-check qemu-ui-spice-app qemu-ui-spice-core qemu-audio-pipewire
  qemu-device-usb-host qemu-ui-egl-headless qemu-device-uefi-vars
  qemu-device-display-qxl qemu-device-usb-redirect qemu-device-usb-smartcard
  qemu-device-display-virtio-gpu qemu-device-display-virtio-vga
  qemu-device-display-virtio-gpu-gl qemu-device-display-virtio-vga-gl
  qemu-device-display-virtio-gpu-pci qemu-device-display-vhost-user-gpu
  qemu-device-display-virtio-gpu-pci-gl qemu-device-display-virtio-gpu-rutabaga
  qemu-device-display-virtio-vga-rutabaga qemu-device-display-virtio-gpu-pci-rutabaga
)

# Programs and whole computers with another processor than this one.
OTHER_PROCESSORS=(
  qemu-user qemu-system-arm qemu-system-ppc qemu-system-x86 qemu-system-mips
  qemu-user-static qemu-user-binfmt qemu-system-riscv qemu-system-s390x
  qemu-system-aarch64 qemu-user-static-arm qemu-user-static-ppc qemu-user-static-mips
  qemu-user-static-riscv qemu-user-static-s390x qemu-system-loongarch64
  qemu-user-static-aarch64 qemu-user-static-loongarch64
)

HOST_TOOLS=(
  lshw tuna passt usbip swtpm libnbd nbdkit mdevctl sanlock dnsmasq numactl pciutils
  usbredir driverctl edk2-ovmf sg3_utils nfs-utils libguestfs swtpm-tools bridge-utils
  iptables-nft spice-server guestfs-tools python3-libvirt iscsi-initiator-utils inxi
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
  "${LIBVIRT[@]}" "${QEMU[@]}" "${OTHER_PROCESSORS[@]}" "${HOST_TOOLS[@]}" \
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
