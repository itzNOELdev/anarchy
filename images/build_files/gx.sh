#!/bin/bash
# Gaming.
source /ctx/common.sh
has gx || exit 0

GAMING=(
  gamemode mangohud vkBasalt gamescope wine winetricks protontricks libvkd3d steam
  steam-devices
)

# OpenXR, headsets, and the base stations that track them.
VR=(
  monado openxr openhmd monado-vulkan-layers libsurvive
)

# What goes with the controller modules below.
CONTROLLERS=(
  hid-tmff2 new-lg4ff hid-fanatecff openrazer-kmod-common
)

# What 32-bit games load. An overlay such as MangoHud is loaded into the game, so
# it needs a 32-bit copy too.
LIBS_32BIT=(
  glibc.i686 libgcc.i686 libstdc++.i686 mesa-filesystem.i686 mesa-dri-drivers.i686
  mesa-vulkan-drivers.i686 mesa-libGL.i686 mesa-libEGL.i686 mesa-libgbm.i686
  vulkan-loader.i686 gamemode.i686 mangohud.i686 vkBasalt.i686 alsa-lib.i686
  pipewire.i686 pipewire-alsa.i686 pulseaudio-libs.i686 libFAudio.i686
  pipewire-jack-audio-connection-kit.i686 openhmd.i686 openxr-libs.i686 sdl2-compat.i686
  libX11.i686 libXext.i686 libXrandr.i686 libXcursor.i686 libXi.i686 libXinerama.i686
  libXcomposite.i686 libXfixes.i686 libdrm.i686 zlib-ng-compat.i686 libjpeg-turbo.i686
  libpng.i686 freetype.i686 fontconfig.i686 openssl-libs.i686 gnutls.i686 libvkd3d.i686
)

NVIDIA_32BIT=(
  libnvidia-fbc.i686 nvidia-driver-libs.i686 nvidia-driver-common.i686
  nvidia-driver-cuda-libs.i686
)

from=()
if has nvidia; then
  LIBS_32BIT+=("${NVIDIA_32BIT[@]}")
  from=(--enablerepo=fedora-nvidia)
fi

install_rpms "${from[@]}" $(kmods xone xpadneo xpad-noone new-lg4ff hid-tmff2 hid-fanatecff openrazer) \
  "${GAMING[@]}" "${VR[@]}" "${CONTROLLERS[@]}" "${LIBS_32BIT[@]}"
