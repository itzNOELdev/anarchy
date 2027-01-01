# Whether this person may administer the computer. Read from their account, as
# sudo does, and not from this session's groups.
is_admin() {
  (( EUID == 0 )) || [[ " $(id -nG -- "$(id -un)") " == *" ${REYNARD_ADMIN_GROUP:-wheel} "* ]]
}

as_root() {
  if (( EUID == 0 )); then
    "$@"
  else
    sudo "$@"
  fi
}
