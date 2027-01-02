#!/bin/bash
# What each part of an edition needs to work: groups and accounts, services,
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
# The build's own answer to which parts an edition has.
eval "$(sed -n '/^has() {/,/^}/p' "$here/build_files/common.sh")"

case "$IMAGE_NAME" in
reynard-[sgd]x | reynard-[sgd]x-nvidia) pass "the image is one of Reynard's editions ($IMAGE_NAME)" ;;
*) fail "the image is one of Reynard's editions" "$IMAGE_NAME" ;;
esac

units=(greetd.service reynard-groups.service reynard-groups.path reynard-virtual-input.path reynard-mask.socket
  homebrew-setup.service homebrew-update.timer)
user_units=(voxtype.service gcr-ssh-agent.socket podman.socket)
commands=(podman gum zsh bootc brew hyprctl quickshell voxtype gamemoderun aria2c nvtop
  g++ cmake doxygen patch diffstat svn sshfs ifuse encfs alsactl)
groups=(kvm:36 video:39 input:104 render:105 i2c: plugdev: gamemode:)
modules=(zfs evdi zenergy v4l2loopback sc0710 xone_dongle hid_xpadneo hid_tmff_new)
libraries=()

if has nvidia; then
  units+=(nvidia-persistenced.service nvidia-powerd.service nvidia-cdi-refresh.path nvidia-cdi-refresh.service)
  commands+=(nvidia-smi)
  modules+=(nvidia nvidia_drm)
fi
if has gx; then
  commands+=(steam wine gamescope mangohud)
fi
if has dx; then
  units+=(containerd.service docker.service docker.socket podman.socket buildkit.socket cockpit.socket
    incus.socket incus-user.socket ollama.service)
  user_units+=(docker.service containerd.service buildkit.service)
  commands+=(docker nerdctl containerd buildkitd rootlesskit dockerd-rootless.sh containerd-rootless.sh
    buildah waydroid virsh incus virt-manager qemu-system-x86_64 qemu-system-aarch64 qemu-system-ppc64 qemu-system-sparc
    musl-gcc delta difft gitleaks git-annex
    ollama llama-server llama-cli whisper-cli ramalama)
  groups+=(docker: incus: incus-admin: libvirt: libvirtdbus: ollama:)
  modules+=(kvmfr)
  libraries+=(/usr/bin/{ollama,llama-server,whisper-cli} /usr/lib64/ggml/libggml-vulkan.so)
  if has nvidia; then
    commands+=(nvcc)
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

# usermod says it worked and does nothing for a group only /usr/lib/group has.
check "people can join and leave Fedora's own groups" <<'EOF'
/usr/libexec/reynard/copy-system-groups >/dev/null
useradd -M reynard-group-test 2>/dev/null
for group in dialout lp video; do
  usermod -aG $group reynard-group-test
  [[ " $(id -nG reynard-group-test) " == *" $group "* ]] || echo "$group can't be joined"
  gpasswd -d reynard-group-test $group >/dev/null 2>&1
  [[ " $(id -nG reynard-group-test) " != *" $group "* ]] || echo "$group can't be left"
done
EOF

# PAM refuses everyone when a file that a login file includes is missing.
check "sudo, prompts and the login read what may stand in for the password" <<'EOF'
for login in /etc/pam.d/sudo:sudo /usr/lib/pam.d/polkit-1:polkit /etc/pam.d/greetd:login; do
  for kind in auth account; do
    grep -Eqs "^$kind[[:space:]]+include[[:space:]]+reynard-${login#*:}$" ${login%:*} || echo "${login%:*} doesn't, for $kind"
  done
  [[ -f /usr/lib/pam.d/reynard-${login#*:} ]] || echo "/usr/lib/pam.d/reynard-${login#*:} is missing"
  [[ ! -e /etc/pam.d/reynard-${login#*:} ]] || echo "/etc/pam.d/reynard-${login#*:} is there already"
done
EOF

check "the helpers its services call are there" <<'EOF'
cat /usr/lib/systemd/{system,user}/*.service | grep -hoP '^Exec\w+=[-@:+!|]*\K/usr/(libexec|share/reynard)/\S+' |
  sort -u | while read -r helper; do [[ -x $helper ]] || echo "$helper"; done
EOF

# Without the rule any image by that name would be installed, and a rule with a
# mistake in it refuses every pull.
expected_key=$(<"$here/../cosign.pub")
check "only images signed with the release's key are accepted" <<EOF
[[ ! -e /etc/containers/policy.json ]] || echo "/etc/containers/policy.json overrides vendor policy"
installed_key=\$(</usr/share/pki/containers/reynard.pub)
[[ \$installed_key == "$expected_key" ]] || echo "another key than cosign.pub"
jq -e '
  (.default | length) == 1 and .default[0].type == "insecureAcceptAnything" and
  (.transports["docker-daemon"][""] | length) == 1 and
  (.transports.docker["registry.access.redhat.com"] | length) == 1 and
  (.transports.docker["registry.redhat.io"] | length) == 1 and
  (.transports.docker["ghcr.io/reynard-linux"] | length) == 1 and
  .transports.docker["ghcr.io/reynard-linux"][0].type == "sigstoreSigned" and
  .transports.docker["ghcr.io/reynard-linux"][0].keyPath == "/usr/share/pki/containers/reynard.pub" and
  .transports.docker["ghcr.io/reynard-linux"][0].signedIdentity.type == "matchRepository"
' /usr/share/containers/policy.json >/dev/null || echo "unexpected policy.json contents"
grep -Eq 'use-sigstore-attachments:[[:space:]]*true' /usr/share/containers/registries.d/reynard.yaml ||
  echo "missing use-sigstore-attachments in reynard.yaml"
podman image trust show 2>&1 | grep -Eq "ghcr.io/reynard-linux +sigstoreSigned" || podman image trust show 2>&1
EOF

# A keyboard made by software types for whoever is at the screen, and for the system.
check "a program somebody left running can't type into the next person's desktop" <<'EOF'
python3 -I - <<'PYTHON'
import runpy
may_type = runpy.run_path("/usr/libexec/reynard/virtual-input")["may_type"]
both = {1000, 1001}
for holders, at_screen, signed_in, expected in (
    ({1000}, 1000, both, True), ({1001}, 1000, both, False), (both, 1000, both, False),
    ({0}, 1000, both, True), ({0, 1001}, 1000, both, False), ({1000}, 966, {1000}, False),
    ({1000}, None, {1000}, False), (set(), 1000, both, False), (set(), 1000, {1000}, True)):
    if may_type(holders, at_screen, signed_in) != expected:
        print(f"held by {holders} while {at_screen} of {signed_in} is at the screen: not {expected}")
PYTHON
EOF

check "its device rules are valid" <<'EOF'
for rules in /usr/lib/udev/rules.d/*-reynard-*.rules; do udevadm verify "$rules" >/dev/null 2>&1 || echo "$rules"; done
EOF

# The same setting in two files is one that silently loses.
check "no kernel setting of Reynard's is overruled by another file" <<'EOF'
cd /usr/lib/sysctl.d
grep -hoE '^-?[a-z][a-z0-9_.*-]+' *reynard* | sed 's/^-//' | sort -u | while read -r key; do
  last=$(grep -lE "^-?${key//./\\.}[[:space:]]*=" *.conf | sort | tail -n 1)
  [[ $last == *reynard* ]] || echo "$key in $last"
done
grep -hoE '^-?[a-z][a-z0-9_.*-]+' *reynard* | sort | uniq -d
EOF

# Asked for together, dnf takes a 32-bit package as enough for both.
check "nothing is there in 32-bit only" <<'EOF'
rpm -qa --qf '%{ARCH} %{NAME}\n' | awk '$1 == "i686" { small[$2] } $1 == "x86_64" { big[$2] } END { for (name in small) if (!(name in big)) print name }'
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
