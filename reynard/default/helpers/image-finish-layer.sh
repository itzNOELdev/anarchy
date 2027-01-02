#!/bin/bash
# Shared repeatable finishing helpers used by both images/build_files/finish.sh
# and local Reynard image builds (Phase 5.6).
set -euo pipefail

snapshot_boot_inputs() {
  local kernel="$1"
  {
    find "/usr/lib/modules/$kernel" -maxdepth 3 -type f ! -name initramfs.img 2>/dev/null || true
    find /etc/dracut.conf.d /usr/lib/dracut /usr/lib/reynard-splash -type f 2>/dev/null || true
  } | sort -u | xargs -r sha256sum 2>/dev/null | sha256sum | awk '{ print $1 }'
}

prepare_opt() {
  # On a finished bootc image /opt is a symlink to /var/opt. Temporarily expose
  # an image-local /opt directory so packages installing into /opt land inside
  # the image layer rather than being lost on reboot.
  mkdir -p /usr/lib/reynard-build
  if [[ -L /opt ]]; then
    readlink /opt >/usr/lib/reynard-build/opt-link-target
    rm /opt
    mkdir -m 0755 /opt
  elif [[ ! -d /opt ]]; then
    mkdir -m 0755 /opt
  fi
  # Record existing /usr/lib/opt entries so we can detect new ones cleanly.
  find /usr/lib/opt -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | sort -u >/usr/lib/reynard-build/opt-before || true
}

finalize_opt_and_var() {
  mkdir -p /usr/lib/opt /usr/lib/tmpfiles.d
  shopt -s nullglob dotglob
  for program in /opt/*; do
    name=${program##*/}
    if [[ -e /usr/lib/opt/$name ]]; then
      echo "Error: package installed conflicting entry /opt/$name (already exists in /usr/lib/opt/$name)." >&2
      exit 1
    fi
    mv "$program" /usr/lib/opt/
    if [[ -d /usr/lib/opt/$name ]]; then
      printf 'L+?  "/var/opt/%s"  -  -  -  -  /usr/lib/opt/%s\n' "$name" "$name" >"/usr/lib/tmpfiles.d/reynard-opt-$name.conf"
    fi
  done
  shopt -u nullglob dotglob

  rm -rf /opt
  local target="/var/opt"
  if [[ -f /usr/lib/reynard-build/opt-link-target ]]; then
    target=$(</usr/lib/reynard-build/opt-link-target)
    rm -f /usr/lib/reynard-build/opt-link-target
  fi
  ln -s "$target" /opt
  rm -f /usr/lib/reynard-build/opt-before

  # Refuse unsupported non-directory persistent files left directly in /var by
  # newly added packages rather than silently losing them on reboot.
  local bad_var=()
  if [[ -f /usr/lib/reynard-build/var-before ]]; then
    while IFS= read -r entry; do
      [[ -z $entry ]] && continue
      bad_var+=("$entry")
    done < <(comm -13 /usr/lib/reynard-build/var-before <(find /var -mindepth 2 -type f \
      ! -path '/var/cache/*' ! -path '/var/log/*' ! -path '/var/tmp/*' ! -path '/var/lib/dnf*' ! -path '/var/lib/rpm*' 2>/dev/null | sort -u))
    rm -f /usr/lib/reynard-build/var-before
  fi
  if (( ${#bad_var[@]} > 0 )); then
    printf 'Error: package(s) created persistent files under /var that would be lost across image updates:\n' >&2
    printf '  %s\n' "${bad_var[@]}" >&2
    exit 1
  fi

  # Regenerate tmpfiles entries for package-owned /var directories.
  mapfile -t made < <(awk '$1 ~ /^[dDvqQCL]/ { print $2 }' /usr/lib/tmpfiles.d/*.conf 2>/dev/null || true)
  rpm -qa --qf '[%{FILEMODES:perms}|%{FILEMODES:octal}|%{FILEUSERNAME}|%{FILEGROUPNAME}|%{FILENAMES}\n]' |
    sort -t'|' -k5 -u |
    while IFS='|' read -r kind mode user group path; do
      if [[ $kind != d* || $mode == *0000 || $path != /var/?*/* || $path == *[[:space:]%]* ||
        $path == /var/run/* || $path == /var/lib/@(selinux|rpm-state|rpm|private|systemd)?(/*) ]]; then
        continue
      fi
      if printf '%s\n' "${made[@]%/}" | grep -Fxq -- "$path"; then
        continue
      fi
      echo "d $path ${mode: -4} $user $group -"
    done >/usr/lib/tmpfiles.d/reynard-packages-var.conf
}

snapshot_var_before() {
  mkdir -p /usr/lib/reynard-build
  find /var -mindepth 2 -type f \
    ! -path '/var/cache/*' ! -path '/var/log/*' ! -path '/var/tmp/*' ! -path '/var/lib/dnf*' ! -path '/var/lib/rpm*' 2>/dev/null |
    sort -u >/usr/lib/reynard-build/var-before || true
}

rebuild_initramfs() {
  local kernel="$1"
  local nvidia="${2:-0}"
  local compress="${3:-zstd -3 -T0}"
  depmod -a "$kernel"
  local dracut=/usr/libexec/rpm-ostree/wrapped/dracut
  [[ -x $dracut ]] || dracut=/usr/bin/dracut

  local quiet=/etc/dracut.conf.d/zzz-quiet-build.conf
  cat >"$quiet" <<'EOF'
stdloglvl=4
sysloglvl=0
kmsgloglvl=0
fileloglvl=0
EOF
  truncate -s 4 /etc/hostid
  local omit=(--omit plymouth)
  if [[ $nvidia == "1" ]]; then
    omit+=(--omit-drivers "nouveau nova_core nova_drm")
  fi
  local initramfs="/usr/lib/modules/$kernel/initramfs.img"
  "$dracut" --force --strip --aggressive-strip --reproducible \
    --nolvmconf --nomdadmconf \
    --no-hostonly --no-hostonly-i18n --no-hostonly-cmdline --no-hostonly-default-device \
    "${omit[@]}" --add 'ostree reynard-splash' --filesystems overlay \
    --compress "$compress" --kver "$kernel" "$initramfs"
  chmod 0600 "$initramfs"
  rm -f "$quiet" /etc/hostid
}

case "${1:-}" in
  prepare-opt) prepare_opt ;;
  snapshot-var) snapshot_var_before ;;
  snapshot-boot) snapshot_boot_inputs "${2:?kernel required}" ;;
  finalize-opt-and-var) finalize_opt_and_var ;;
  rebuild-initramfs) rebuild_initramfs "${2:?kernel required}" "${3:-0}" "${4:-zstd -3 -T0}" ;;
  *)
    echo "Usage: image-finish-layer.sh <prepare-opt|snapshot-var|snapshot-boot <kver>|finalize-opt-and-var|rebuild-initramfs <kver> [nvidia] [compress]>" >&2
    exit 2
    ;;
esac
