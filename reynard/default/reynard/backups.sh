# Keep only the newest backup of a file.

# <file> is the config, <backup> the copy of it just made. Only names Reynard
# writes, .bak.<seconds or nanoseconds>, are deleted, never a person's own.
reynard_keep_backup() {
  local file=$1 backup=$2 old

  for old in "$file".bak.*; do
    [[ $old != "$backup" && ${old#"$file".bak.} =~ ^[0-9]{10,}$ ]] || continue
    if [[ -f $old || -L $old ]]; then
      rm -f -- "$old"
    fi
  done
}
