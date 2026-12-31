# The LUKS partition that holds the system, or nothing when it is not encrypted.
# Fails when it cannot tell, including a crypt layer whose LUKS partition lsblk
# cannot name. On bootc / is a composefs overlay with no drive of its own: the
# drive is the one behind /sysroot.
system_luks_device() {
  local source ancestry device
  source=$(findmnt -no SOURCE --target /sysroot) && [[ -n $source ]] || return 1
  ancestry=$(lsblk -nsrpo NAME,TYPE,FSTYPE "${source%%[*}") || return 1
  device=$(awk '$3 == "crypto_LUKS" { print $1; exit }' <<<"$ancestry")
  if [[ -n $device ]]; then
    readlink -f "$device"
  elif awk '$2 == "crypt" { found = 1 } END { exit !found }' <<<"$ancestry"; then
    return 1
  fi
}
