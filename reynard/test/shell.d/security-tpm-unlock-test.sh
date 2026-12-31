#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# reynard-security-tpm-unlock against a fake drive: its LUKS2 header is a JSON
# file, "secret" opens it, and systemd-cryptenroll notes what it was asked. A
# real TPM, and the boots that follow, need a virtual machine.

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/state/reynard"

cat >"$tmp/bin/findmnt" <<'SH'
#!/bin/bash
echo '/dev/mapper/root[/root]'
SH
cat >"$tmp/bin/lsblk" <<'SH'
#!/bin/bash
cat "$TEST_TMP/ancestry"
SH
cat >"$tmp/bin/sudo" <<'SH'
#!/bin/bash
exec "$@"
SH
cat >"$tmp/bin/cryptsetup" <<'SH'
#!/bin/bash
case $1 in
  luksDump) cat "$TEST_TMP/header" ;;
  open) [[ $(cat) == "secret" ]] ;;
esac
SH
cat >"$tmp/bin/systemd-cryptenroll" <<'SH'
#!/bin/bash
echo "$* pin=${NEWPIN:-} password=$([[ $1 == --unlock-key-file=* ]] && cat)" >>"$TEST_TMP/enrolled"
SH
# Answers from the lines of a file: yes or no, or a field's text.
cat >"$tmp/bin/gum" <<'SH'
#!/bin/bash
answer=$(head -n 1 "$TEST_TMP/answers")
sed -i 1d "$TEST_TMP/answers"
if [[ $1 == "confirm" ]]; then [[ $answer == "yes" ]]; else printf '%s\n' "$answer"; fi
SH
chmod +x "$tmp"/bin/*

tpm_unlock() {
  TEST_TMP=$tmp PATH="$tmp/bin:$ROOT/bin:$PATH" REYNARD_PATH=$ROOT XDG_STATE_HOME=$tmp/state \
    REYNARD_TPMRM_CLASS_PATH=$tmp/tpm REYNARD_DEV_PATH=$tmp/none REYNARD_TPM_UNLOCK_STATUS=$tmp/run/tpm-unlock \
    "$ROOT/bin/reynard-security-tpm-unlock" "$@"
}
header() { printf '{"tokens":{%s}}' "$1" >"$tmp/header"; }
answers() { printf '%s\n' "$@" >"$tmp/answers"; : >"$tmp/enrolled"; }
assert_status() {
  local got
  got=$(tpm_unlock --status)
  [[ $got == "$2" ]] || fail "$1" "$got"
  pass "$1"
}

plain='"0":{"type":"systemd-tpm2","tpm2-pin":false}' pinned='"1":{"type":"systemd-tpm2","tpm2-pin":true}'

printf '/dev/mapper/root part btrfs\n/dev/fake disk \n' >"$tmp/ancestry"
assert_status "a drive that isn't encrypted has nothing to unlock" unencrypted
printf '/dev/mapper/root crypt btrfs\n/dev/fake1 part crypto_LUKS\n/dev/fake disk \n' >"$tmp/ancestry"
assert_status "an encrypted drive with no TPM says so" no-tpm
mkdir -p "$tmp/tpm/tpmrm0"
assert_status "a status nobody recorded is unknown" unknown

for case in "off:" "off:\"0\":{\"type\":\"systemd-recovery\"}" "on:$plain" "pin:$pinned" "on:$plain,$pinned"; do
  header "${case#*:}"
  tpm_unlock --record
  assert_status "the header's keys read as ${case%%:*}" "${case%%:*}"
done

header ""
answers no wrong
if tpm_unlock >"$tmp/out" 2>&1; then fail "a wrong drive password is refused" "$(cat "$tmp/out")"; fi
[[ ! -s $tmp/enrolled ]] || fail "a wrong drive password changes nothing" "$(cat "$tmp/enrolled")"
pass "a wrong drive password changes nothing"

answers yes 'p i"n' 'p i"n' secret no
tpm_unlock >"$tmp/out" 2>&1 || fail "a PIN sets up the TPM" "$(cat "$tmp/out")"
grep -Fxq -- "--unlock-key-file=/dev/stdin --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes /dev/fake1 pin=p i\"n password=secret" "$tmp/enrolled" ||
  fail "the PIN and the password reach systemd-cryptenroll whole" "$(cat "$tmp/enrolled")"
pass "the PIN and the password reach systemd-cryptenroll whole"

header "$plain"
answers wrong yes
if tpm_unlock --disable >"$tmp/out" 2>&1 || [[ -s $tmp/enrolled ]]; then
  fail "the TPM's key stays while the drive's password isn't known" "$(cat "$tmp/out" "$tmp/enrolled")"
fi
pass "the TPM's key stays while the drive's password isn't known"

touch "$tmp/state/reynard/drive-password.state"
answers no secret no
if tpm_unlock >"$tmp/out" 2>&1 || [[ -s $tmp/enrolled ]]; then
  fail "an unfinished password change comes first" "$(cat "$tmp/out" "$tmp/enrolled")"
fi
pass "an unfinished password change comes first"
