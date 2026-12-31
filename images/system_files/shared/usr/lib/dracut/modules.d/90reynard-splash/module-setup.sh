#!/bin/bash

# Prerequisite check(s) for module.
check() {
  [[ ${mount_needs:-} ]] && return 1

  require_binaries \
    /usr/lib/reynard-splash/rouse \
    /usr/lib/systemd/systemd-reply-password \
    /usr/share/reynard/default/splash/session \
    /usr/share/reynard/default/splash/stop \
    /usr/share/reynard/default/splash/answer \
    /usr/share/reynard/default/splash/power-button \
    /usr/share/reynard/default/splash/layouts || return 1

  return 0
}

# Module dependency requirements.
depends() {
  echo "drm systemd-initrd crypt"
}

# Include early input, HID, and TPM2 drivers for laptops during LUKS unlock,
# and the vfat driver the start script mounts the ESP with to read the
# splash colors and scales: the image builds with --filesystems 'overlay',
# which excludes every other filesystem module, vfat included, so the
# splash module must bring its own.
installkernel() {
  hostonly='' instmods -o \
    fat vfat \
    atkbd i8042 serio libps2 \
    usbhid hid-generic hid-multitouch hid-apple \
    i2c-hid i2c-hid-acpi i2c-hid-of i2c-i801 i2c-piix4 \
    intel_lpss intel_lpss_pci idma64 \
    "=drivers/input/mouse" \
    "=drivers/input/rmi4" \
    "=drivers/pinctrl" \
    "=drivers/char/tpm" \
    "=drivers/gpu/drm/tiny"
}

# Install rouse, its helper scripts, keyboard/font assets, and systemd units.
install() {
  local root=${dracutsysrootdir-}

  inst_binary /usr/lib/reynard-splash/rouse /usr/lib/reynard-splash/rouse
  inst_binary /usr/lib/systemd/systemd-reply-password /usr/lib/systemd/systemd-reply-password
  inst_multiple -o pidof inotifywait kbd_mode tput setterm udevadm readlink
  inst_multiple mount umount

  inst_dir /usr/lib/reynard-splash
  inst_script /usr/share/reynard/default/splash/session /usr/lib/reynard-splash/session
  inst_script /usr/share/reynard/default/splash/stop /usr/lib/reynard-splash/stop
  inst_script /usr/share/reynard/default/splash/answer /usr/lib/reynard-splash/answer
  inst_script /usr/share/reynard/default/splash/power-button /usr/lib/reynard-splash/power-button
  inst_script "$moddir/start" /usr/lib/reynard-splash/start
  inst_script "$moddir/ask-password" /usr/lib/reynard-splash/ask-password
  inst_script "$moddir/reply-luks" /usr/lib/reynard-splash/reply-luks
  inst_script "$moddir/switch-root-handoff" /usr/lib/reynard-splash/switch-root-handoff

  inst_simple /usr/share/fonts/google-noto/NotoSansMono-Regular.ttf /usr/share/fonts/google-noto/NotoSansMono-Regular.ttf

  if [[ -d ${root}/usr/share/xkeyboard-config-2 ]]; then
    inst_dir /usr/share/xkeyboard-config-2
    cp -a "${root}/usr/share/xkeyboard-config-2/." "$initdir/usr/share/xkeyboard-config-2/"
  fi
  if [[ -e ${root}/usr/share/X11/xkb || -L ${root}/usr/share/X11/xkb ]]; then
    inst_dir /usr/share/X11
    cp -a "${root}/usr/share/X11/xkb" "$initdir/usr/share/X11/xkb"
  fi
  if [[ -d ${root}/usr/share/X11/locale ]]; then
    inst_dir /usr/share/X11/locale
    cp -a "${root}/usr/share/X11/locale/." "$initdir/usr/share/X11/locale/"
  fi
  if [[ -d ${root}/usr/share/libinput ]]; then
    inst_dir /usr/share/libinput
    cp -a "${root}/usr/share/libinput/." "$initdir/usr/share/libinput/"
  fi

  inst_rules 60-input-id.rules

  if [[ -f ${root}/etc/vconsole.conf ]]; then
    inst_simple "${root}/etc/vconsole.conf" /etc/vconsole.conf
    "${root}/usr/share/reynard/default/splash/layouts" "${root}/etc/vconsole.conf" >"$initdir/usr/lib/reynard-splash/vconsole.conf"
  else
    : >"$initdir/usr/lib/reynard-splash/vconsole.conf"
  fi

  inst_hook emergency 50 "$moddir/reynard-splash-emergency.sh"

  inst_script "$moddir/reynard-splash-generator" "$systemdutildir/system-generators/reynard-splash-generator"
  inst_simple "$moddir/reynard-splash.service" "$systemdsystemunitdir/reynard-splash.service"
  inst_simple "$moddir/reynard-splash-ask-password.path" "$systemdsystemunitdir/reynard-splash-ask-password.path"
  inst_simple "$moddir/reynard-splash-ask-password.service" "$systemdsystemunitdir/reynard-splash-ask-password.service"
  inst_simple "$moddir/reynard-splash-switch-root.service" "$systemdsystemunitdir/reynard-splash-switch-root.service"
}
