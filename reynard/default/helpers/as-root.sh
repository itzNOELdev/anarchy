# Whether this person, or the one named, may administer the computer. Read from
# their account, as sudo does, and not from this session's groups.
is_admin() {
  if (( $# == 0 && EUID == 0 )); then
    return 0
  fi
  [[ " $(/usr/bin/id -nG -- "${1:-$(/usr/bin/id -un)}" 2>/dev/null) " == *" ${REYNARD_ADMIN_GROUP:-wheel} "* ]]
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

# What administrators let the others do, kept by reynard-user in one file. polkit
# is what enforces it (default/polkit/49-reynard.rules); this is for saying so
# before anything else is asked.
PERMISSIONS=(update firmware power apps system devices edition tpm)
PERMISSIONS_FILE=/etc/reynard/permissions.json
if (( EUID != 0 )); then
  PERMISSIONS_FILE=${REYNARD_PERMISSIONS_FILE:-$PERMISSIONS_FILE}
fi

# The file with nothing in it but what it should have.
# shellcheck disable=SC2016 # jq's own variables
read_permissions() {
  local known
  known=$(printf '%s\n' "${PERMISSIONS[@]}" | jq -Rnc '[inputs]')
  jq -c --argjson known "$known" '
    def choices: if type == "object" then
        with_entries(select((.key | IN($known[])) and (.value | IN("allow", "ask", "deny")) and (.key != "tpm" or .value != "ask")))
      else {} end;
    {default: (.default | choices), users: ((.users | objects) // {} | map_values(choices) | with_entries(select(.value != {})))}
  ' "$PERMISSIONS_FILE" 2>/dev/null || echo '{"default":{},"users":{}}'
}

# What a person gets, allow, ask or deny: their own setting, or else everyone's,
# which an empty name asks for.
permission_of() {
  if [[ -n $1 ]] && is_admin "$1"; then
    echo allow
  else
    read_permissions | jq -r --arg user "$1" --arg key "$2" \
      '.users[$user][$key] // .default[$key] // (if $key == "tpm" then "deny" else "ask" end)'
  fi
}

# Whether this person may do something without an administrator.
may() {
  (( EUID == 0 )) || [[ $(permission_of "$(/usr/bin/id -un)" "$1") == "allow" ]]
}

# Stops somebody who may not do something even with an administrator beside them.
needs_permission() {
  if (( EUID != 0 )) && [[ $(permission_of "$(/usr/bin/id -un)" "$1") == "deny" ]]; then
    reynard-i18n admin.denied >&2
    exit 1
  fi
}
