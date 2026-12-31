#!/bin/bash
# Generate $DEST/image-software.json: software catalog id -> RPM names that
# satisfy the entry in this image. Runs at image build time from
# install-desktop.sh, after packages.sh has installed the RPMs, so the RPM
# database and the shipped desktop files are the complete truth for this
# edition. anarchy-software reads the manifest at runtime and confirms each
# listed name with rpm -q. Also runnable standalone on a live system.
#
# Matching signals, strongest first: a desktop file in /usr/share/applications
# whose id is the entry's flatpak ref, or whose Exec binary is one of the
# entry's candidate names (owner resolved with rpm -qf, never by guessing);
# an RPM literally named like the id/ref; then the alias table for apps whose
# RPM name diverges from every catalog field. Deliberately no provides-basename
# matching: /usr/bin/zed belongs to zfs, not the Zed editor.
#
# Overrides for tests: IMAGE_SOFTWARE_CATALOG, IMAGE_SOFTWARE_DEST,
# IMAGE_SOFTWARE_DESKTOP_DIR.

set -euo pipefail

DEST=${IMAGE_SOFTWARE_DEST:-/usr/share/anarchy}
catalog=${IMAGE_SOFTWARE_CATALOG:-$DEST/default/anarchy/software.json}
desktop_dir=${IMAGE_SOFTWARE_DESKTOP_DIR:-/usr/share/applications}
out="$DEST/image-software.json"

# Catalog id -> RPM names that are the same app under a divergent name.
declare -A aliases=(
  [brave-origin]="brave-origin-bin"
  [zed]="zed zed-editor"
  [git-tools]="git-delta"
)

# Catalog ids never matched by name, however alike: the shipped RPM is a
# different program from the catalog's. ruby ships as try's dependency, not
# the Rails stack the entry installs; herdr ships as the terminal CLI, not
# the Herdr Desktop app the entry installs.
declare -A skipped=(
  [ruby]=1
  [herdr]=1
)

declare -A rpm_names=()
while IFS= read -r name; do
  [[ -n $name ]] && rpm_names[$name]=1
done < <(rpm -qa --queryformat '%{NAME}\n')

# Desktop signals: desktop id -> owning RPM, Exec basename -> owning RPM.
declare -A desktop_owner=()
declare -A exec_owner=()
for file in "$desktop_dir"/*.desktop; do
  [[ -f $file ]] || continue
  owner=$(rpm -qf --queryformat '%{NAME}' "$file" 2>/dev/null) || continue
  [[ -n $owner ]] || continue
  desktop_owner[${file##*/}]=$owner
  exec_token=$(awk '
    /^Exec=/ {
      for (i = 2; i <= NF; i++) {
        if ($i !~ /=/) { print $i; exit }
      }
    }' "$file" | head -n 1)
  [[ -n $exec_token ]] || continue
  exec_base=${exec_token##*/}
  [[ -n ${exec_owner[$exec_base]:-} ]] || exec_owner[$exec_base]=$owner
done

matched_file=$(mktemp)
trap 'rm -f "$matched_file"' EXIT

while IFS=$'\x1f' read -r id ref; do
  [[ -n ${skipped[$id]:-} ]] && continue
  declare -A found=()
  # An entry made of several tools matches by its id alone: a runtime another
  # package pulled in, such as erlang, doesn't make Elixir installed.
  # Candidate names from the catalog fields: the id, the ref, the ref with a
  # mise "@version" stripped, and that stripped ref's last dotted component
  # (the Flatpak app's short name, e.g. code in com.visualstudio.code).
  stripped=${ref%%@*}
  candidates=("$id" "$ref" "$stripped" "${stripped##*.}")
  for candidate in "${candidates[@]}"; do
    [[ -n ${rpm_names[$candidate]:-} ]] && found[$candidate]=1
    if [[ -n ${desktop_owner[$candidate.desktop]:-} ]]; then
      found[${desktop_owner[$candidate.desktop]}]=1
    fi
    if [[ -n ${exec_owner[$candidate]:-} ]]; then
      found[${exec_owner[$candidate]}]=1
    fi
  done
  for alias in ${aliases[$id]:-}; do
    [[ -n ${rpm_names[$alias]:-} ]] && found[$alias]=1
  done
  (( ${#found[@]} > 0 )) || continue
  pkgs=$(printf '%s\n' "${!found[@]}" | sort | jq -R . | jq -sc .)
  jq -n --arg id "$id" --argjson pkgs "$pkgs" '{($id): $pkgs}' >>"$matched_file"
done < <(jq -r '.[] | .id as $id | [$id, (.ref // $id | if type == "array" then $id else . end)] | join("\u001f")' "$catalog")

mkdir -p "$DEST"
if [[ -s $matched_file ]]; then
  jq -s 'add' "$matched_file" | jq -S . >"$out"
else
  printf '{}\n' >"$out"
fi
