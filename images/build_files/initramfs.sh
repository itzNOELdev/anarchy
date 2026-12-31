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

initramfs=/usr/lib/modules/$kernel/initramfs.img
"$dracut" --force --strip --aggressive-strip --reproducible \
  --nolvmconf --nomdadmconf \
  --no-hostonly --no-hostonly-i18n --no-hostonly-cmdline --no-hostonly-default-device \
  --omit plymouth --add 'ostree anarchy-splash' --filesystems overlay \
  --compress "zstd -22 --ultra -T0" --kver "$kernel" "$initramfs"
chmod 0600 "$initramfs"
rm "$quiet"
