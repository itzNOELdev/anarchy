#!/bin/bash
# What is left once everything is installed.
source /ctx/common.sh

sed -i 's/^NAME=.*/NAME="Reynard"/; s/^PRETTY_NAME=.*/PRETTY_NAME="Reynard Linux"/' /usr/lib/os-release

# Flathub, for everyone. Flatpak adds it by itself, and leaves it out again for
# somebody who removes it.
install -d /usr/share/flatpak/remotes.d
curl -fsSL --retry 3 https://dl.flathub.org/repo/flathub.flatpakrepo -o /usr/share/flatpak/remotes.d/flathub.flatpakrepo
grep -q '^GPGKey=' /usr/share/flatpak/remotes.d/flathub.flatpakrepo

plymouth-set-default-theme reynard
rm -rf /usr/share/plymouth/themes/{charge,details,spinner,text,tribar}

# Launchers for what is a command, or part of something else.
rm -f /usr/share/applications/{input-remapper-gtk,envy24control,hdajackretask,hwmixvolume,hdspmixer,echomixer,hdspconf,btop,nvim,yazi,nvtop,looking-glass-client}.desktop

# Programs installed in /opt belong to the image: they move under /usr, and
# links in the writable /opt lead there.
mkdir -p /usr/lib/opt
shopt -s nullglob dotglob
for program in /opt/*; do
  name=${program##*/}
  mv "$program" /usr/lib/opt/
  if [[ -d /usr/lib/opt/$name ]]; then
    echo "L+?  \"/var/opt/$name\"  -  -  -  -  /usr/lib/opt/$name" >"/usr/lib/tmpfiles.d/reynard-opt-$name.conf"
  fi
done
shopt -u nullglob dotglob
rm -rf /opt
ln -s /var/opt /opt

# Every package stays at the version the image was tested with.
mapfile -t packages < <(rpm -qa --qf '%{NAME}\n' | sort -u)
# From what is installed: a slow mirror has kept this waiting forever.
dnf5 --disablerepo='*' versionlock add "${packages[@]}"
echo "${#packages[@]} packages"
# Each says at what second it was added.
sed -i '/^comment = /d' /etc/dnf/versionlock.toml

# Java's copy of the certificates says when it was made.
update-ca-trust

# Packages write these in another order every time.
sort -o /etc/sgml/catalog /etc/sgml/catalog
for catalog in /etc/sgml/*.cat; do
  sort -o "$catalog" "$catalog"
done
lfs=$(git config --system --get-regexp '^filter\.lfs\.' | sort)
git config --system --remove-section filter.lfs
while read -r key value; do
  git config --system "$key" "$value"
done <<<"$lfs"

# The repositories packages came from are for building only.
rm -f /etc/yum.repos.d/{reynard-kmods,reynard-pkgs,fedora-multimedia,fedora-cdrtools,fedora-nvidia}.repo \
  /etc/dnf/repos.override.d/99-config_manager.repo
dnf5 clean all
# The build's own dnf history, by the clock.
rm -f /usr/lib/sysimage/libdnf5/transaction_history.sqlite*
