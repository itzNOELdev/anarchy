#!/bin/bash
# What each part of an image needs to work: groups and accounts, services,
# commands, kernel modules, and libraries that load.
set -uo pipefail

failures=0
pass() { echo "ok - $1"; }
fail() { echo "not ok - $1${2:+: $2}"; failures=$((failures + 1)); }

# Runs a script in the image, which prints a line for each thing that is wrong.
check() {
  local name=$1 wrong
  if wrong=$(podman run --pull=never --rm -i --entrypoint /bin/bash "$IMAGE" -s) && [[ -z $wrong ]]; then
    pass "$name"
  else
    fail "$name" "${wrong//$'\n'/; }"
  fi
}

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
IMAGE_NAME=$(podman run --pull=never --rm --entrypoint printenv "$IMAGE" IMAGE_NAME) || exit 1
# The build's own answer to which parts a flavour has.
eval "$(sed -n '/^has() {/,/^}/p' "$here/build_files/common.sh")"

parts=()
for part in nvidia cuda dx vx gx ai; do
  if has "$part"; then parts+=("$part"); fi
done
echo "# $IMAGE_NAME: ${parts[*]:-no parts}"
case "$IMAGE_NAME" in
anarchy | anarchy-nvidia) (( ${#parts[@]} < 2 )) ;;
anarchy-*) (( ${#parts[@]} > 0 )) ;;
*) false ;;
esac && pass "the image is one of Anarchy's flavours" || fail "the image is one of Anarchy's flavours" "$IMAGE_NAME"

units=(greetd.service anarchy-groups.service anarchy-groups.path anarchy-mask.socket
  homebrew-setup.service homebrew-update.timer)
user_units=(voxtype.service gcr-ssh-agent.socket)
commands=(podman gum zsh bootc brew hyprctl quickshell)
groups=(kvm:36 video:39 input:104 render:105 i2c: plugdev:)
modules=(zfs evdi zenergy v4l2loopback sc0710)
libraries=()

if has nvidia; then
  units+=(nvidia-persistenced.service nvidia-powerd.service nvidia-cdi-refresh.path nvidia-cdi-refresh.service)
  commands+=(nvidia-smi)
  modules+=(nvidia nvidia_drm)
fi
if has cuda; then commands+=(nvcc); fi
if has dx; then
  units+=(containerd.service docker.service docker.socket podman.socket buildkit.socket cockpit.socket)
  user_units+=(docker.service containerd.service buildkit.service)
  commands+=(docker nerdctl containerd buildkitd rootlesskit dockerd-rootless.sh containerd-rootless.sh)
  groups+=(docker:)
fi
if has vx; then
  units+=(incus.socket incus-user.socket)
  commands+=(virsh incus)
  groups+=(incus: incus-admin: libvirt: libvirtdbus:)
  modules+=(kvmfr)
fi
if has gx; then
  commands+=(gamemoderun steam)
  groups+=(gamemode:)
  modules+=(xone_dongle hid_xpadneo hid_tmff_new)
fi
if has ai; then
  units+=(ollama.service)
  commands+=(ollama llama-server llama-cli whisper-cli voxtype ramalama uv hf aria2c nvtop clinfo wtype
    ai-info ai-webui ai-cleanup)
  groups+=(ollama:)
  libraries+=(/usr/bin/{ollama,llama-server,whisper-cli} /usr/lib64/ggml/libggml-vulkan.so)
  if has nvidia; then
    libraries+=(/usr/lib64/ggml/libggml-cuda.so /usr/lib/ollama/cuda_v13/libggml-cuda.so
      /usr/lib64/whisper-cpp/ggml/libggml-cuda.so)
  fi
fi

check "its services are on" <<EOF
for unit in ${units[*]}; do systemctl is-enabled --quiet \$unit || echo \$unit; done
for unit in ${user_units[*]}; do systemctl --global is-enabled --quiet \$unit || echo "user \$unit"; done
EOF

check "its commands are installed" <<EOF
for name in ${commands[*]}; do command -v \$name >/dev/null || echo \$name; done
EOF

# A module built for another kernel is never found, and nothing says so.
check "its kernel modules are the image's kernel's" <<EOF
kernel=\$(ls /usr/lib/modules)
[[ \$kernel != *\$'\n'* ]] || echo "more than one kernel: \$kernel"
for name in ${modules[*]}; do modinfo -k "\$kernel" \$name >/dev/null 2>&1 || echo \$name; done
EOF

# Fedora has fixed numbers for some. Each has to be declared for systemd-sysusers
# as well, or a computer whose /etc/group has changed since never gets it.
check "its groups are made, and made again when missing" <<EOF
for group in ${groups[*]}; do
  name=\${group%%:*} number=\${group#*:}
  found=\$(getent group \$name | cut -d: -f3)
  [[ -n \$found && \$found == "\${number:-\$found}" ]] || echo "\$name is \${found:-missing}"
  grep -qE "^[gu]!?[[:space:]]+\$name[[:space:]]" /usr/lib/sysusers.d/*.conf || echo "\$name is not declared"
done
EOF

check "its device rules are valid" <<'EOF'
for rules in /usr/lib/udev/rules.d/*-anarchy-*.rules; do udevadm verify "$rules" >/dev/null 2>&1 || echo "$rules"; done
EOF

# The same setting in two files is one that silently loses.
check "no kernel setting of Anarchy's is overruled by another file" <<'EOF'
cd /usr/lib/sysctl.d
grep -hoE '^-?[a-z][a-z0-9_.*-]+' *anarchy* | sed 's/^-//' | sort -u | while read -r key; do
  last=$(grep -lE "^-?${key//./\\.}[[:space:]]*=" *.conf | sort | tail -n 1)
  [[ $last == *anarchy* ]] || echo "$key in $last"
done
grep -hoE '^-?[a-z][a-z0-9_.*-]+' *anarchy* | sort | uniq -d
EOF

if (( ${#libraries[@]} > 0 )); then
  check "what its models run on finds its libraries" <<EOF
for file in ${libraries[*]}; do
  [[ -e \$file ]] || { echo "\$file is missing"; continue; }
  ldd "\$file" 2>&1 | grep "not found" | sed "s|^|\$file:|"
done
true
EOF
fi

(( failures == 0 ))
