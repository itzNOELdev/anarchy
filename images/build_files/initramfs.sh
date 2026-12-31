#!/bin/bash
# Builds the initramfs, with the boot splash and every image's kernel modules.
source /ctx/common.sh

depmod -a "$kernel"

# rpm-ostree puts a wrapper in dracut's place, which does nothing in a build.
dracut=/usr/libexec/rpm-ostree/wrapped/dracut
[[ -x $dracut ]] || dracut=/usr/bin/dracut

# Quiet, for this build only.
quiet=/etc/dracut.conf.d/zzz-quiet-build.conf
cat >"$quiet" <<'EOF'
stdloglvl=4
sysloglvl=0
kmsgloglvl=0
fileloglvl=0
EOF

# ZFS's part writes this computer's id into it, which in a build is a random one.
# All zeros is none at all.
truncate -s 4 /etc/hostid

omit=(--omit plymouth)
if has nvidia; then
  # Blocked in these images, with firmware that is a third of the whole.
  omit+=(--omit-drivers "nouveau nova_core nova_drm")
fi

initramfs=/usr/lib/modules/$kernel/initramfs.img
"$dracut" --force --strip --aggressive-strip --reproducible \
  --nolvmconf --nomdadmconf \
  --no-hostonly --no-hostonly-i18n --no-hostonly-cmdline --no-hostonly-default-device \
  "${omit[@]}" --add 'ostree reynard-splash' --filesystems overlay \
  --compress "zstd -22 --ultra -T0" --kver "$kernel" "$initramfs"
chmod 0600 "$initramfs"
rm "$quiet" /etc/hostid
