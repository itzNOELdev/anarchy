# Whether this person may administer the computer. Read from their account, as
# sudo does, and not from this session's groups.
is_admin() {
  (( EUID == 0 )) || [[ " $(/usr/bin/id -nG -- "$(/usr/bin/id -un)") " == *" ${REYNARD_ADMIN_GROUP:-wheel} "* ]]
}

# Runs one command as root. Somebody who isn't an administrator can have one type
# their password, which sudo would refuse. Each command asks again then, so use
# admins_only for what takes several.
as_root() {
  if (( EUID == 0 )); then
    "$@"
  elif is_admin; then
    sudo "$@"
  else
    pkexec "$@"
  fi
}

admins_only() {
  if ! is_admin; then
    reynard-i18n admin.only >&2
    exit 1
  fi
}
