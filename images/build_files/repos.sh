#!/bin/bash
# Where packages come from. Only Fedora's own repositories are left in the
# image: finish.sh takes the others out again.
source /ctx/common.sh

echo "install_weak_deps=False" >>/etc/dnf/dnf.conf
dnf5 install -y dnf5-plugins
rm -f /usr/share/dnf5/repos.d/fedora-{updates-testing,updates-archive,cisco-openh264}.repo

# The lowest number wins: Reynard's builds, then negativo17's, then Fedora's (99).
while read -r repo priority url; do
  dnf5 config-manager addrepo --from-repofile="$url/$repo.repo"
  dnf5 config-manager setopt "$repo.enabled=1" "$repo.priority=$priority"
done <<'REPOS'
reynard-kmods 50 https://reynard-linux.github.io/repo
reynard-pkgs 60 https://reynard-linux.github.io/repo
fedora-multimedia 80 https://negativo17.org/repos
fedora-cdrtools 90 https://negativo17.org/repos
REPOS
# Used by name (--enablerepo), for NVIDIA's packages alone.
dnf5 config-manager addrepo --from-repofile=https://negativo17.org/repos/fedora-nvidia.repo
dnf5 config-manager setopt fedora-nvidia.enabled=0 fedora-nvidia.priority=70
# Optional build-only local RPM repo for Latest/Dev rebuilt apps (priority 1 beats all published repos).
if [[ -d /local-rpms ]] && compgen -G '/local-rpms/*.rpm' >/dev/null; then
  [[ -f /local-rpms/repodata/repomd.xml ]] || {
    echo "Error: /local-rpms has RPMs without repodata/repomd.xml" >&2
    exit 1
  }
  cat >/etc/yum.repos.d/reynard-local.repo <<'LOCALREPO'
[reynard-local]
name=Reynard local build RPMs
baseurl=file:///local-rpms
enabled=1
gpgcheck=0
priority=1
LOCALREPO
fi
dnf5 -y makecache --refresh
