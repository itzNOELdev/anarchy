#!/bin/bash
# The system under the desktop: hardware support, media, the network, the
# shells and their tools. Every image has it.
source /ctx/common.sh

# What the hardware needs: sensors, docks, lighting, fingerprints, power.
# thermald keeps Intel laptops from overheating before the chip throttles hard.
HARDWARE=(
  libinput pciutils usbutils tpm2-tools lm_sensors libinput-utils bolt upower ddcutil
  fprintd usbmuxd liquidctl fprintd-pam brightnessctl libratbag-ratbagd
  power-profiles-daemon thermald scx-tools scx-scheds
)

# Firmware for whatever is in the computer. qcom-firmware is left out: it is for
# ARM chips, and no driver of this kernel's asks for it. nvidia-gpu-firmware is
# for the kernel's own driver; nvidia.sh takes it out.
FIRMWARE=(
  iwlwifi-mld-firmware iwlwifi-mvm-firmware iwlwifi-dvm-firmware dvb-firmware
  alsa-firmware linux-firmware atmel-firmware mt7xxx-firmware
  amd-gpu-firmware atheros-firmware realtek-firmware brcmfmac-firmware iwlegacy-firmware
  libertas-firmware mediatek-firmware tiwilink-firmware alsa-sof-firmware
  amd-ucode-firmware intel-gpu-firmware intel-vsc-firmware qcom-wwan-firmware
  nvidia-gpu-firmware alsa-tools-firmware intel-audio-firmware nxpwireless-firmware
  cirrus-audio-firmware
)

# Access to devices without root.
DEVICE_RULES=(
  udev-hid-bpf udev-hid-bpf-stable solaar-udev xr-hardware trezor-common oversteer-udev
  liquidctl-udev mooltipass-udev openrgb-udev-rules ublue-os-udev-rules
  3dprinter-udev-rules python-btchip-common unifying-receiver-udev
  system-config-printer-udev
)

# What goes with the kernel modules below. The ZFS libraries are left out: their
# names carry a version, and zfs requires the right ones.
KMOD_TOOLS=(
  zfs libevdi zenergy zfs-dracut displaylink v4l2loopback sc0710 python3-pyzfs
)

# Game controllers and wheels, for games from anywhere.
CONTROLLERS=(
  gamemode steam-devices hid-tmff2 new-lg4ff hid-fanatecff openrazer-kmod-common
)

# Intel's graphics for computing, and the AI chip in Core Ultra processors.
INTEL_COMPUTE=(intel-level-zero oneapi-level-zero intel-npu-driver)

# Mesa, video decoding, and the tools to look at both.
GRAPHICS=(
  mesa-libGL mesa-libEGL mesa-libgbm intel-gmmlib mesa-libOpenCL intel-mediasdk
  mesa-libTeflon mesa-filesystem mesa-va-drivers intel-vpl-gpu-rt mesa-dri-drivers
  intel-vaapi-driver mesa-vulkan-drivers libva-intel-media-driver vdpauinfo libva-utils
  vulkan-tools nvtop
)

# The last two are what the speaker tunings of some laptops are made with.
AUDIO=(
  alsa-ucm pipewire alsa-utils alsa-tools wireplumber pipewire-alsa pipewire-libs pipewire-v4l2
  alsa-ucm-utils pipewire-gstreamer pipewire-libs-extra pipewire-pulseaudio
  alsa-topology-utils pipewire-config-raop pipewire-config-rates
  pipewire-plugin-libcamera pipewire-jack-audio-connection-kit
  pipewire-jack-audio-connection-kit-libs
  pipewire-module-filter-chain-lv2 lsp-plugins-lv2
)

CAMERA=(
  gphoto2 libcamera v4l-utils libgphoto2 libcamera-ipa libcamera-v4l2
  libcamera-gstreamer
)

# Pictures, video and sound, with the codecs Fedora leaves out.
CODECS=(
  LibRaw giflib libjxl libtiff libspng libavif libheif libwebp openexr librsvg2
  libjpeg-turbo exiv2 ffmpeg libldac libfdk-aac ffmpeg-libs libfreeaptx openapv-libs
  gstreamer1 gstreamer1-vaapi gstreamer1-plugins-bad gstreamer1-plugins-base
  gstreamer1-plugin-libav gstreamer1-plugins-good gstreamer1-plugins-ugly
  gstreamer1-plugins-base-tools gstreamer1-plugins-good-extras
)

SYSTEM=(
  xsel mise which xclip otter audit fwupd polkit udisks2 flatpak freerdp plymouth
  cliphist i2c-tools uresourced dbus-daemon homebrew shadow-utils wl-clipboard
  nodejs26-bin inotify-tools unbound-anchor usb_modeswitch zram-generator
  nodejs26-npm-bin kernel-tools-libs fuse
  fuse3 fuse-libs fuse3-libs fuse-common crun bootc podman
)

# Phones, cameras, disks of other systems, archives and servers, as folders.
FILE_SYSTEMS=(
  ifuse bindfs jmtpfs nbdfuse chunkfs gphotofs fuse-zip fuse-afp apfs-fuse s3fs-fuse
  fuse-encfs erofs-fuse fuse-sshfs squashfuse archivemount fuse-bcachefs fuse-dislocker
)

# Fedora's Development Tools group, which Homebrew asks for, and C++.
DEVELOPMENT=(
  gettext diffstat doxygen patch patchutils subversion systemtap gcc-c++ glibc-devel
  libxcrypt-compat pkgconf-pkg-config
)

SHELLS=(
  zsh fish bash nushell bash-completion zsh-autosuggestions zsh-syntax-highlighting
)

COMMANDS=(
  aria2 bat eza fzf gum dust btop curl neovim zfetch zoxide fd-find ripgrep starship trash-cli
  git git-lfs git-credential-libsecret gcc rar tar zip cpio file just make zstd wget2
  unzip glibc rsync sqlite procps-ng wget2-libs wget2-wget
)

NETWORK=(
  bluez avahi iproute firewalld bluez-libs cifs-utils avahi-tools iptables-nft
  ModemManager wpa_supplicant NetworkManager NetworkManager-wifi NetworkManager-wwan
  NetworkManager-bluetooth mobile-broadband-provider-info
  NetworkManager-config-connectivity-fedora openvpn usbguard openconnect wireguard-tools
  NetworkManager-openvpn NetworkManager-openconnect openssh pcsc-lite openssh-server
  openssh-askpass openssh-clients openssh-keysign mosh
)

# Printers and scanners.
PRINTING=(
  cups hplip ipp-usb nss-mdns cups-client foomatic-db cups-browsed cups-filters
  samba-client sane-airscan sane-backends cups-pk-helper gutenprint-cups
  system-config-printer cups-filters-driverless
)

# CDs, DVDs and Blu-ray.
DISCS=(
  mkisofs cdda2wav cdrecord libbluray schily-libs dvd+rw-tools libbluray-utils
)

FONTS=(
  harfbuzz fontconfig stix-fonts langpacks-en unicode-emoji cracklib-dicts
  hack-nerd-fonts langpacks-fonts-en glibc-all-langpacks glibc-locale-source
  liberation-fonts-all dejavu-sans-mono-fonts google-noto-emoji-fonts
  google-noto-sans-vf-fonts google-noto-serif-vf-fonts google-noto-color-emoji-fonts
  google-noto-sans-cjk-vf-fonts google-noto-sans-mono-vf-fonts
  google-noto-serif-cjk-vf-fonts nerdfontssymbolsonly-nerd-fonts dejavu-sans-fonts
  dejavu-serif-fonts google-noto-sans-lao-vf-fonts google-noto-sans-thai-vf-fonts
  google-noto-sans-khmer-vf-fonts google-noto-sans-tamil-vf-fonts
  google-noto-sans-arabic-vf-fonts google-noto-sans-hebrew-vf-fonts
  google-noto-sans-symbols-2-fonts google-noto-sans-sinhala-vf-fonts
  google-noto-sans-myanmar-vf-fonts google-noto-sans-bengali-vf-fonts
  google-noto-sans-symbols-vf-fonts google-noto-sans-armenian-vf-fonts
  google-noto-sans-georgian-vf-fonts google-noto-sans-ethiopic-vf-fonts
  google-noto-sans-devanagari-vf-fonts google-noto-naskh-arabic-vf-fonts
  google-noto-nastaliq-urdu-vf-fonts
)

# Modules Fedora's kernel lacks, each built for the exact kernel in the image.
KERNEL_MODULES=(
  zfs evdi zenergy v4l2loopback sc0710 xone xpadneo xpad-noone new-lg4ff hid-tmff2
  hid-fanatecff openrazer
)

install_rpms "kernel-modules-extra-$kernel" "kernel-devel-matched-$kernel" $(kmods "${KERNEL_MODULES[@]}") \
  "${HARDWARE[@]}" "${FIRMWARE[@]}" "${DEVICE_RULES[@]}" "${KMOD_TOOLS[@]}" \
  "${CONTROLLERS[@]}" "${INTEL_COMPUTE[@]}" "${FILE_SYSTEMS[@]}" "${DEVELOPMENT[@]}" \
  "${GRAPHICS[@]}" "${AUDIO[@]}" "${CAMERA[@]}" "${CODECS[@]}" "${SYSTEM[@]}" \
  "${SHELLS[@]}" "${COMMANDS[@]}" "${NETWORK[@]}" "${PRINTING[@]}" "${DISCS[@]}" \
  "${FONTS[@]}"

# Fedora's choices that ours replace, or that nothing here uses.
dnf5 remove -y nano htop micro toolbox firefox firefox-langpacks fdk-aac-free \
  fedora-repos-archive glibc-minimal-langpack jack-audio-connection-kit \
  gstreamer1-plugins-bad-free gstreamer1-plugins-bad-free-extras
# Fedora has the out-of-memory guard end programs in any part of a session, the
# compositor's included. Ours may end apps only (app.slice.d/10-oomd.conf).
if rpm -q systemd-oomd-defaults; then
  dnf5 remove -y --no-autoremove systemd-oomd-defaults
fi
dnf5 autoremove -y
