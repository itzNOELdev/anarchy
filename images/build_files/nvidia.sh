#!/bin/bash
# NVIDIA's driver, and CUDA's tools where the edition is for building with it.
source /ctx/common.sh
has nvidia || exit 0

DRIVER=(
  nvidia-modprobe nvidia-kmod-common nvidia-driver nvidia-driver-common
  nvidia-driver-selinux nvidia-driver-cuda nvidia-driver-cuda-libs
  nvidia-driver-NvFBCOpenGL libnvidia-fbc nvidia-libXNVCtrl libva-nvidia-driver
  nvidia-persistenced nvidia-xconfig xorg-x11-nvidia nvidia-settings prime-run
)

# Lets containers use the card.
CONTAINERS=(
  nvidia-container-toolkit nvidia-container-toolkit-base libnvidia-container-tools
  libnvidia-container1 nvidia-container-toolkit-selinux
)

CUDA=()
if has dx; then
  CUDA=(cuda cuda-gcc cuda-libs cuda-extra-libs criu-cuda-plugin)
fi

# Only the kernel's own driver reads it, which is blocked here; NVIDIA's brings its
# own. It is in Fedora's image, and install_rpms keeps it from coming back. rpm
# takes out nothing else, and leaves it if a package ever needs it.
rpm -e nvidia-gpu-firmware || true

install_rpms --enablerepo=fedora-nvidia \
  $(kmods nvidia) "${DRIVER[@]}" "${CONTAINERS[@]}" "${CUDA[@]}"

# The package keeps the driver out of the initramfs. The boot splash needs it
# there, after the drivers of the processor's own graphics.
conf=/usr/lib/dracut/dracut.conf.d/99-nvidia.conf
grep -q omit_drivers "$conf"
sed -i 's/omit_drivers/force_drivers/; s/ nvidia / i915 amdgpu nvidia /' "$conf"

# It edits the bootloader's kernel arguments, which bootc sets here.
rm -f /usr/bin/nvidia-boot-update

# With the card switched off by cardwire there is no /dev/nvidia0, and the check
# for it counts as a failure at every login.
sed -i 's/\[ -e \/dev\/nvidia0 \] && exec/[ ! -e \/dev\/nvidia0 ] || exec/' /etc/xdg/autostart/nvidia-settings-load.desktop
