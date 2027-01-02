#!/bin/bash
# Tests packaging/runner/run-recipe.sh across external, pinned-git, and
# local-snapshot (REYNARD_SOURCE_DIR) modes.
set -euo pipefail

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
RUNNER="$HERE/run-recipe.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
ok() { echo "ok - $1"; }
not_ok() {
  echo "not ok - $1"
  failures=$((failures + 1))
}

# Lightweight container stub that executes the mounted recipe script directly,
# proving runner mounts, env vars, describe.tsv enrichment, and build output.
cat >"$WORK/fake-container" <<'EOF'
#!/bin/bash
set -euo pipefail
declare -A mounts=()
declare -A envs=()
shift # run
while (( $# > 0 )); do
  case "$1" in
    --rm) shift ;;
    -e)
      kv=$2
      if [[ $kv == *=* ]]; then envs[${kv%%=*}]=${kv#*=}; fi
      shift 2
      ;;
    -v)
      spec=$2
      host=${spec%%:*}
      rest=${spec#*:}
      cont=${rest%%:*}
      mounts[$cont]=$host
      shift 2
      ;;
    *)
      break
      ;;
  esac
done
image=$1
shift
# next args: bash <entry> <mode>
entry=$2
mode=$3
# Map container paths back to host mounts.
map_path() {
  local p=$1
  for c in "${!mounts[@]}"; do
    if [[ $p == "$c" || $p == "$c/"* ]]; then
      printf '%s%s\n' "${mounts[$c]}" "${p#"$c"}"
      return 0
    fi
  done
  printf '%s\n' "$p"
}
export REYNARD_LIB="$(map_path "${envs[REYNARD_LIB]}")"
export DESCRIBE_OUT="$(map_path "${envs[DESCRIBE_OUT]}")"
[[ -z ${envs[SRC]:-} ]] || export SRC="$(map_path "${envs[SRC]}")"
[[ -z ${envs[REYNARD_COMMIT]:-} ]] || export REYNARD_COMMIT="${envs[REYNARD_COMMIT]}"
[[ -z ${envs[REYNARD_SNAPSHOT]:-} ]] || export REYNARD_SNAPSHOT="${envs[REYNARD_SNAPSHOT]}"
[[ -z ${envs[RELEASE_N]:-} ]] || export RELEASE_N="${envs[RELEASE_N]}"
export OUTPUT_DIR="$(map_path /output)"
bash "$(map_path "$entry")" "$mode"
EOF
chmod +x "$WORK/fake-container"

# 1. External recipe describe + build.
mkdir -p "$WORK/recipes/hello"
cat >"$WORK/recipes/hello/build.sh" <<'EOF'
#!/bin/bash
set -euo pipefail
if [[ $1 == "describe" ]]; then
  printf 'rpm\thello\t1.0\tnoarch\tfixture\n' >>"$DESCRIBE_OUT"
else
  printf 'fake-rpm-%s\n' "$RELEASE_N" >"$OUTPUT_DIR/hello-1.0-${RELEASE_N}.mink.noarch.rpm"
fi
EOF
CONTAINER="$WORK/fake-container" RECIPES="$WORK/recipes" "$RUNNER" describe hello "$WORK/ext-desc"
if grep -qP '^recipe\t[0-9a-f]{64}$' "$WORK/ext-desc/describe.tsv" &&
  grep -qxP 'rpm\thello\t1\.0\tnoarch\tfixture' "$WORK/ext-desc/describe.tsv"; then
  ok "external recipe describe records recipe hash and rpm row"
else
  not_ok "external recipe describe records recipe hash and rpm row"
fi

if RELEASE_N=4 CONTAINER="$WORK/fake-container" RECIPES="$WORK/recipes" "$RUNNER" build hello "$WORK/ext-build" &&
  [[ -f $WORK/ext-build/hello-1.0-4.mink.noarch.rpm ]]; then
  ok "external recipe build writes output with RELEASE_N"
else
  not_ok "external recipe build writes output with RELEASE_N"
fi

if CONTAINER="$WORK/fake-container" RECIPES="$WORK/recipes" "$RUNNER" build hello "$WORK/ext-bad" 2>"$WORK/bad.err"; then
  not_ok "build without RELEASE_N is refused"
else
  ok "build without RELEASE_N is refused"
fi

# 2. Pinned git Reynard app with # reynard:folders=extra.
repo="$WORK/reynard"
git init -q -b main "$repo"
git -C "$repo" config uploadpack.allowFilter true
git -C "$repo" config uploadpack.allowAnySHA1InWant true
mkdir -p "$repo/app/packaging" "$repo/extra" "$repo/other"
echo 2.5 >"$repo/app/VERSION"
echo extra >"$repo/extra/file"
echo other >"$repo/other/file"
cat >"$repo/app/packaging/build.sh" <<'EOF'
#!/bin/bash
# reynard:folders=extra
set -euo pipefail
[[ -f $SRC/../extra/file && ! -e $SRC/../other ]] || { echo "wrong folders" >&2; exit 1; }
printf 'rpm\tapp\t%s\tnoarch\t%s\n' "$(<"$SRC/VERSION")" "$REYNARD_SNAPSHOT" >>"$DESCRIBE_OUT"
EOF
git -C "$repo" add -A
git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -qm app
snapshot=$(TZ=UTC git -C "$repo" log -1 --abbrev=7 --date=format-local:%Y%m%d --format='%cdgit%h')
echo more >"$repo/other/file"
git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -qam other
commit=$(git -C "$repo" rev-parse HEAD)
app_tree=$(git -C "$repo" rev-parse HEAD:app)
extra_tree=$(git -C "$repo" rev-parse HEAD:extra)
printf 'app %s\n' "$commit" >"$WORK/pins"

CONTAINER="$WORK/fake-container" RECIPES="$WORK/empty-recipes" \
  REYNARD_GIT="file://$repo" REYNARD_PINS="$WORK/pins" \
  "$RUNNER" describe app "$WORK/git-desc"
if grep -qxF "source	reynard:app=$app_tree,extra=$extra_tree" "$WORK/git-desc/describe.tsv" &&
  grep -qxF "rpm	app	2.5	noarch	$snapshot" "$WORK/git-desc/describe.tsv"; then
  ok "pinned-git mode matches folder tree hashes and snapshot"
else
  not_ok "pinned-git mode matches folder tree hashes and snapshot"
  cat "$WORK/git-desc/describe.tsv" >&2
fi

# 3. Local snapshot mode (REYNARD_SOURCE_DIR) — dirty change reflected, zero mutation.
snap="$WORK/snapshot"
mkdir -p "$snap/app/packaging" "$snap/extra" "$snap/other"
echo 2.5-dirty >"$snap/app/VERSION"
echo extra >"$snap/extra/file"
echo other >"$snap/other/file"
cp "$repo/app/packaging/build.sh" "$snap/app/packaging/build.sh"
expected_snap_app=$(python3 -I - "$snap/app" <<'PY'
import os, subprocess, sys, tempfile
with tempfile.TemporaryDirectory() as td:
    gd = os.path.join(td, "g")
    base_env = {"PATH": os.environ["PATH"], "LC_ALL": "C"}
    subprocess.run(["git", "init", "-q", "--bare", gd], check=True, env=base_env)
    env = {**base_env, "GIT_DIR": gd, "GIT_INDEX_FILE": os.path.join(td, "i"), "GIT_WORK_TREE": sys.argv[1]}
    subprocess.run(["git", "add", "-A", "--force"], check=True, env=env)
    print(subprocess.check_output(["git", "write-tree"], text=True, env=env).strip())
PY
)
before_list=$(cd "$snap" && find . | LC_ALL=C sort)
CONTAINER="$WORK/fake-container" RECIPES="$WORK/empty-recipes" \
  REYNARD_SOURCE_DIR="$snap" REYNARD_COMMIT="deadbeef" REYNARD_SNAPSHOT="20270102local1" \
  "$RUNNER" describe app "$WORK/snap-desc"
after_list=$(cd "$snap" && find . | LC_ALL=C sort)
if [[ $before_list == "$after_list" ]] &&
  grep -qxF "source	reynard:app=$expected_snap_app,extra=$extra_tree" "$WORK/snap-desc/describe.tsv" &&
  grep -qxF "rpm	app	2.5-dirty	noarch	20270102local1" "$WORK/snap-desc/describe.tsv"; then
  ok "local snapshot mode computes dirty tree hash without mutating snapshot"
else
  not_ok "local snapshot mode computes dirty tree hash without mutating snapshot"
  cat "$WORK/snap-desc/describe.tsv" >&2
fi

# 4. Path traversal in reynard:folders is refused.
cat >"$snap/app/packaging/build.sh" <<'EOF'
#!/bin/bash
# reynard:folders=../other
set -euo pipefail
EOF
if CONTAINER="$WORK/fake-container" RECIPES="$WORK/empty-recipes" \
  REYNARD_SOURCE_DIR="$snap" "$RUNNER" describe app "$WORK/bad-folder" 2>"$WORK/folder.err"; then
  not_ok "path traversal in reynard:folders is refused"
else
  ok "path traversal in reynard:folders is refused"
fi

# 5. Symlinked folder in REYNARD_SOURCE_DIR is refused.
rm -rf "$snap/extra"
ln -s "$snap/other" "$snap/extra"
cp "$repo/app/packaging/build.sh" "$snap/app/packaging/build.sh"
if CONTAINER="$WORK/fake-container" RECIPES="$WORK/empty-recipes" \
  REYNARD_SOURCE_DIR="$snap" "$RUNNER" describe app "$WORK/sym-folder" 2>"$WORK/sym.err"; then
  not_ok "symlinked folder in REYNARD_SOURCE_DIR is refused"
else
  ok "symlinked folder in REYNARD_SOURCE_DIR is refused"
fi

exit $((failures > 0))
