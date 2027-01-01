#!/bin/bash
# Which services run, and the groups and accounts they need.
source /ctx/common.sh

systemctl set-default graphical.target
systemctl enable greetd.service cardwired.service thermald.service reynard-groups.service reynard-groups.path \
  reynard-virtual-input.path \
  reynard-tpm-unlock-status.service reynard-mask.socket reynard-mask-scan.socket
# Every session runs these. Podman only starts once something asks its socket, as
# act and Podman TUI do. The ones a person chooses (speaker and camera
# tuning, Tailscale receive) are turned on by the commands for them.
systemctl --global enable gcr-ssh-agent.socket podman.socket bt-agent.service peltd.service \
  reynard-recover-internal-monitor.service reynard-sleep-lock.service \
  reynard-fcitx5.service reynard-backstage.service reynard-crash-watch.service \
  reynard-clock-resync.timer voxtype.service \
  reynard-theme-set-splash-scale.service reynard-theme-set-splash-scale.path \
  reynard-browser.socket reynard-flatpak-browsers.path reynard-flatpak-browsers.service

if has dx; then
  # BuildKit is for nerdctl alone, as docker and podman build by themselves.
  systemctl enable containerd.service docker.service docker.socket podman.socket \
    buildkit.socket cockpit.socket
  systemctl --global enable docker.service containerd.service buildkit.service
  systemctl enable incus.socket incus-user.socket reynard-libvirt-labels.service \
    ollama.service
fi
if has nvidia; then
  # The last two describe the card to containers, at every boot and whenever the
  # driver changes.
  systemctl enable nvidia-persistenced.service nvidia-powerd.service \
    nvidia-cdi-refresh.path nvidia-cdi-refresh.service
fi

# Updates are Reynard's to offer, Flathub is there already, and Fedora doesn't
# count this computer. Masked, since a first boot turns on what Fedora's presets
# name. ostree has the root file system mounted as it should be.
systemctl disable bootc-fetch-apply-updates.timer flatpak-add-fedora-repos.service \
  rpm-ostree-countme.timer rpm-ostree-countme.service
systemctl mask bootc-fetch-apply-updates.timer flatpak-add-fedora-repos.service \
  rpm-ostree-countme.timer rpm-ostree-countme.service systemd-remount-fs.service

# Fedora's public zone lets SSH in, which reynard security sshd opens itself, and
# ports published by rootful containers skip the firewall unless it is strict.
sed -i '/<service name="ssh"\/>/d' /usr/lib/firewalld/zones/public.xml
sed -i 's/^StrictForwardPorts=.*/StrictForwardPorts=yes/' /etc/firewalld/firewalld.conf
systemctl preset sshd.service

semodule -i /usr/share/selinux/packages/reynard-{splash-hold,mask}.cil

# Accounts and groups are made here, and again at every boot from the same files
# if they are missing: an update adds none to an /etc/group changed since.
# sysusers only mentions two files that disagree about one.
said=$(systemd-sysusers 2>&1) || { echo "$said" >&2; exit 1; }
if grep -i conflict <<<"$said"; then
  exit 1
fi
sed -i 's|^SHELL=.*|SHELL=/usr/bin/zsh|' /etc/default/useradd
