#!/bin/bash
# Sourced by test/bootc-vm after SSH starts. Tests `anarchy update` staging
# image B while the desktop shell stays running, rebooting into B, and rolling
# back to A with user-installed software intact.

image_b=${ANARCHY_VM_UPDATE_IMAGE_B:-}
registry_host=${ANARCHY_VM_UPDATE_REGISTRY_HOST:-}
registry_guest=${ANARCHY_VM_UPDATE_REGISTRY_GUEST:-}
if [[ -z $image_b || -z $registry_host || -z $registry_guest ]]; then
  echo 'skip - update upgrade/rollback requires ANARCHY_VM_UPDATE_IMAGE_B, ANARCHY_VM_UPDATE_REGISTRY_HOST, and ANARCHY_VM_UPDATE_REGISTRY_GUEST'
  return 0
fi

source "$(dirname -- "${BASH_SOURCE[0]}")/desktop.sh"

expect() {
  local description=$1
  shift
  if "$@"; then
    printf 'ok - %s\n' "$description"
  else
    printf 'not ok - %s\n' "$description" >&2
    return 1
  fi
}

reboot_and_wait() {
  local boot_id
  boot_id=$(ssh_vm cat /proc/sys/kernel/random/boot_id)
  root_vm systemctl --no-block reboot || true
  rebooted() {
    local current
    current=$(ssh_vm cat /proc/sys/kernel/random/boot_id 2>/dev/null) && [[ $current != "$boot_id" ]]
  }
  wait_for 300 rebooted
}

assert_status() {
  local id=$1 expected=$2 actual
  actual=$(session_vm anarchy-software status "$id")
  if [[ $actual != "$expected" ]]; then
    printf 'status for %s: expected %s, got %s\n' "$id" "$expected" "$actual" >&2
    return 1
  fi
}

login_as() {
  session_user=$1
  root_vm /usr/share/anarchy/bin/anarchy-system-login "$session_user"
  root_vm systemctl restart greetd
  wait_for 100 greeter_visible
  type_password
  wait_for 100 shell_ready
}

# Permit insecure HTTP for the disposable host registry inside the guest.
root_vm bash -ec '
  printf "[[registry]]\nlocation = \"%s\"\ninsecure = true\n" "$1" >/etc/containers/registries.conf.d/99-anarchy-vm.conf
' bash "$registry_guest"

# 1. Switch guest to track Image A on the local registry and reboot onto it.
tracked_ref="$registry_guest/anarchy:vm-update"
skopeo copy --dest-tls-verify=false "containers-storage:$image" "docker://$registry_host/anarchy:vm-update" >/dev/null
digest_a=$(skopeo inspect --tls-verify=false "docker://$registry_host/anarchy:vm-update" | jq -er .Digest)
[[ -n $digest_a ]]
root_vm bootc switch "$tracked_ref"
reboot_and_wait
expect "guest boots Image A from local registry" root_vm bash -ec '
  [[ $(bootc status --format json | jq -er ".status.booted.image.imageDigest") == "$1" ]]
' bash "$digest_a"

# 2. Install user software as seasoned before updating.
login_as seasoned
session_vm anarchy-software install bun
expect "seasoned has bun installed before upgrade" assert_status bun "installed (mise)"

# 3. Publish Image B to the tracked registry tag.
skopeo copy --dest-tls-verify=false "containers-storage:$image_b" "docker://$registry_host/anarchy:vm-update" >/dev/null
digest_b=$(skopeo inspect --tls-verify=false "docker://$registry_host/anarchy:vm-update" | jq -er .Digest)
[[ -n $digest_b && $digest_b != "$digest_a" ]]

# 4. Run `anarchy update -y` while seasoned's shell keeps running.
expect "anarchy-update-available detects Image B" root_vm /usr/share/anarchy/bin/anarchy-update-available

# Grant temporary NOPASSWD sudo to seasoned for the non-interactive update test,
# then remove it before rebooting.
root_vm bash -ec 'printf "seasoned ALL=(ALL) NOPASSWD: ALL\n" >/etc/sudoers.d/99-vm-update-test && chmod 440 /etc/sudoers.d/99-vm-update-test'
session_vm bash -ec 'cd "$HOME" && ANARCHY_UPDATE_LOGGED=1 /usr/share/anarchy/bin/anarchy-update -y' >"$out/anarchy-update.log" 2>&1 || {
  cat "$out/anarchy-update.log" >&2
  false
}
root_vm rm -f /etc/sudoers.d/99-vm-update-test

expect "summary reports image: updated" grep -Fx '  image: updated' "$out/anarchy-update.log"
expect "anarchy update stages Image B via bootc" root_vm bash -ec '
  [[ $(bootc status --format json | jq -er ".status.staged.image.imageDigest") == "$1" ]]
' bash "$digest_b"
expect "desktop shell stays running while update stages" shell_ready

# 5. Reboot onto Image B and verify Image B + user software intact.
reboot_and_wait
expect "reboot lands on Image B" root_vm bash -ec '
  [[ $(bootc status --format json | jq -er ".status.booted.image.imageDigest") == "$1" ]]
' bash "$digest_b"
login_as seasoned
expect "Image B keeps seasoned user software intact" assert_status bun "installed (mise)"

# 6. Roll back to Image A, reboot, and confirm A + user software intact.
root_vm bootc rollback
reboot_and_wait
expect "bootc rollback returns to Image A" root_vm bash -ec '
  [[ $(bootc status --format json | jq -er ".status.booted.image.imageDigest") == "$1" ]]
' bash "$digest_a"
login_as seasoned
expect "rollback keeps seasoned user software intact" assert_status bun "installed (mise)"
