# shellcheck shell=bash

# What may stand in for the password in sudo and the desktop's prompts: the
# lines in /etc/pam.d/reynard-sudo and reynard-polkit, which the image's own
# login files include. Those are never changed, so updates to them arrive.
# With no file there, an empty one in /usr/lib/pam.d is read. Needs as_root.

signin_dir=/etc/pam.d
signin_files=(reynard-sudo reynard-polkit)
declare -A signin_read_by=([reynard-sudo]="$signin_dir/sudo" [reynard-polkit]=/usr/lib/pam.d/polkit-1)

# Whether a module, such as pam_u2f.so, is in use in sudo.
signin_has() {
  grep -qs "^[^#]*$1" "$signin_dir/${signin_files[0]}"
}

# signin_put <file> <lines>: whole or not at all, and no file for no lines.
signin_put() {
  local file=$signin_dir/$1

  if [[ -z $2 ]]; then
    as_root rm -f "$file"
    return
  fi
  printf '%s\n' "$2" | as_root tee "$file.new" >/dev/null &&
    as_root chmod 644 "$file.new" &&
    as_root mv -Tf "$file.new" "$file"
}

# signin_without <file> <pattern>: the file's lines but those that match.
signin_without() {
  grep -Evs "$2" "$signin_dir/$1" || true
}

# signin_add <pattern> <lines>: puts the lines first in both files, in place of
# those that match the pattern.
signin_add() {
  local file

  for file in "${signin_files[@]}"; do
    # Changed by somebody so that ours isn't read, or the desktop's own copy.
    [[ $file != reynard-polkit || ! -f $signin_dir/polkit-1 ]] || signin_read_by[$file]=$signin_dir/polkit-1
    if ! grep -Eqs "^auth[[:space:]]+include[[:space:]]+$file$" "${signin_read_by[$file]}"; then
      echo "${signin_read_by[$file]} was changed and doesn't include $file, so nothing can be added to it." >&2
      return 1
    fi
  done
  for file in "${signin_files[@]}"; do
    signin_put "$file" "$(printf '%s\n' "$2"; signin_without "$file" "$1")" || return 1
  done
}

# signin_remove <pattern>: takes the lines that match out of both files.
signin_remove() {
  local file

  for file in "${signin_files[@]}"; do
    grep -Eqs "$1" "$signin_dir/$file" || continue
    signin_put "$file" "$(signin_without "$file" "$1")" || return 1
  done
}
