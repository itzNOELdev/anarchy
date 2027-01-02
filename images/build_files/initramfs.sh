#!/bin/bash
# Builds the initramfs, with the boot splash and every image's kernel modules.
source /ctx/common.sh

nvidia_flag=0
if has nvidia; then
  nvidia_flag=1
fi
# shellcheck disable=SC2154 # kernel is set in /ctx/common.sh
/usr/share/reynard/default/helpers/image-finish-layer.sh rebuild-initramfs "$kernel" "$nvidia_flag" "zstd -22 --ultra -T0"
