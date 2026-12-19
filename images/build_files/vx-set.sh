#!/bin/bash
# The RPMs the Anarchy desktop runs on, beyond what Mink already carries
# (docs/porting/inventory.md). One dnf5 transaction.
set -ouex pipefail

# Default apps from ferret-pkgs, vendor repos and Fedora: imv shows images,
# mpv plays video and audio, Papers reads PDFs.
APPS=(virt-manager)


dnf5 install -y --setopt=install_weak_deps=False --setopt=keepcache=True \
     "${APPS[@]}"

rm -rf /usr/share/applications/nvtop.desktop