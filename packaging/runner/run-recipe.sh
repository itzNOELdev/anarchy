#!/bin/bash
# =============================================================================
#  run-recipe.sh <describe|build> <package> <outdir>
#
#  Runs one recipe in a fresh build container, the same way to describe and
#  to build: recipes enable repos and install packages, so sharing a
#  container between packages would leak state.
#
#    describe  writes <outdir>/describe.tsv, starting with the sha256 of the
#              recipe's folder
#    build     writes the RPMs to <outdir>; needs RELEASE_N
#
#  A package is one of:
#    1. An external recipe (<RECIPES>/<package>/build.sh)
#    2. A Reynard app inside a pre-captured local snapshot (REYNARD_SOURCE_DIR)
#    3. A Reynard app pinned in REYNARD_PINS, fetched from REYNARD_GIT
#
#  In all Reynard-app modes, the app's folder and any folders named on a
#  `# reynard:folders=` line are placed at /src; the recipe gets SRC,
#  REYNARD_COMMIT and REYNARD_SNAPSHOT, and describe.tsv records the folders'
#  git trees as `source\treynard:<folder>=<tree>,...`.
#
#  Environment overrides:
#    CONTAINER            container runtime (default: docker, or podman if docker missing)
#    CONTAINER_ARGS       extra space-separated arguments inserted before `run`
#                         (for example "--root /var/lib/reynard-build/containers --runroot ...")
#    BUILD_IMAGE          builder image (default: quay.io/fedora/fedora-bootc:latest)
#    RECIPES              folder holding external <package>/build.sh recipes
#    REYNARD_GIT          Reynard git repository URL (for pinned-git mode)
#    REYNARD_PINS         path to packaging/pins (for pinned-git mode)
#    REYNARD_SOURCE_DIR   path to a local monorepo snapshot (for Latest/Dev mode)
#    REYNARD_COMMIT       optional commit override in REYNARD_SOURCE_DIR mode
#    REYNARD_SNAPSHOT     optional snapshot label override in REYNARD_SOURCE_DIR mode
#    RELEASE_N            positive integer release number (required for build)
# =============================================================================
set -euo pipefail

shopt -s inherit_errexit
usage() {
  echo "usage: $0 describe|build <package> <outdir>" >&2
  exit 2
}

(($# == 3)) || usage
mode=$1 package=$2 out=$3
[[ $mode == "describe" || $mode == "build" ]] || usage

scripts=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
recipes=${RECIPES:-$(cd "$scripts/../.." && pwd)}
if [[ -n ${CONTAINER:-} ]]; then
  container=$CONTAINER
elif command -v docker >/dev/null 2>&1; then
  container=docker
else
  container=podman
fi
image=${BUILD_IMAGE:-quay.io/fedora/fedora-bootc:latest}
reynard_git=${REYNARD_GIT:-https://github.com/reynard-linux/reynard.git}

container_args=()
if [[ -n ${CONTAINER_ARGS:-} ]]; then
  read -r -a container_args <<<"$CONTAINER_ARGS"
fi

work=$(mktemp -d)
# A container build may leave root-owned files in the checkout; clean best-effort.
trap 'rm -rf "$work" 2>/dev/null || true' EXIT

# Compute the exact git tree hash of a directory without touching any repo's .git.
folder_git_tree() {
  local dir=$1
  local name idx_dir
  name=$(basename -- "$dir")
  idx_dir="$work/git-tree-${name}-$$"
  mkdir -p "$idx_dir/objects"
  python3 -I - "$dir" "$idx_dir" <<'PY'
import os, subprocess, sys
from pathlib import Path

root = Path(sys.argv[1])
idx_dir = Path(sys.argv[2])
git_dir = idx_dir / "git"
git_dir.mkdir(parents=True, exist_ok=True)
base_env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LC_ALL": "C"}
subprocess.run(["git", "init", "-q", "--bare", str(git_dir)], check=True, env=base_env)
env = {
    **base_env,
    "GIT_DIR": str(git_dir),
    "GIT_INDEX_FILE": str(idx_dir / "index"),
    "GIT_WORK_TREE": str(root),
}
subprocess.run(["git", "add", "-A", "--force"], check=True, env=env)
tree = subprocess.check_output(["git", "write-tree"], text=True, env=env).strip()
print(tree)
PY
}

env=(-e GITHUB_TOKEN -e RELEASE_N -e REYNARD_LIB=/helpers/lib.sh -e DESCRIBE_OUT=/describe/describe.tsv)
# Stage helpers into a private per-run directory so :Z never relabels /usr.
helpers_dir="$work/helpers"
mkdir -p "$helpers_dir"
cp -a "$scripts/lib.sh" "$scripts/rpm-name.sh" "$helpers_dir/"

if [[ -f $recipes/$package/build.sh ]]; then
  repo_stage="$work/repo/$package"
  mkdir -p "$repo_stage"
  cp -a "$recipes/$package/." "$repo_stage/"
  recipe_dir="$repo_stage"
  mounts=(-v "$work/repo:/repo:ro,Z")
  entry="/repo/$package/build.sh"
  source_line=""
elif [[ -n ${REYNARD_SOURCE_DIR:-} ]]; then
  [[ -d $REYNARD_SOURCE_DIR/$package/packaging ]] || {
    echo "no recipe at $REYNARD_SOURCE_DIR/$package/packaging/build.sh" >&2
    exit 1
  }
  [[ -f $REYNARD_SOURCE_DIR/$package/packaging/build.sh ]] || {
    echo "$package/packaging/build.sh is missing in $REYNARD_SOURCE_DIR" >&2
    exit 1
  }
  folders=("$package")
  extra=$(sed -n 's/^# reynard:folders=//p' "$REYNARD_SOURCE_DIR/$package/packaging/build.sh" | head -1)
  if [[ -n $extra ]]; then
    IFS=, read -ra more <<<"$extra"
    for f in "${more[@]}"; do
      [[ $f =~ ^[a-zA-Z0-9._-]+$ && $f != "." && $f != ".." ]] || {
        echo "invalid folder name in reynard:folders: $f" >&2
        exit 1
      }
      folders+=("$f")
    done
  fi
  src="$work/src"
  mkdir -p "$src"
  trees=()
  for folder in "${folders[@]}"; do
    [[ -d $REYNARD_SOURCE_DIR/$folder && ! -L $REYNARD_SOURCE_DIR/$folder ]] || {
      echo "required folder $folder is missing or symlinked in $REYNARD_SOURCE_DIR" >&2
      exit 1
    }
    cp -a -- "$REYNARD_SOURCE_DIR/$folder" "$src/$folder"
    trees+=("$folder=$(folder_git_tree "$src/$folder")")
  done
  recipe_dir="$src/$package/packaging"
  source_line="reynard:$(IFS=,; echo "${trees[*]}")"
  commit=${REYNARD_COMMIT:-local}
  if [[ -n ${REYNARD_SNAPSHOT:-} ]]; then
    snapshot=$REYNARD_SNAPSHOT
  else
    first_tree=${trees[0]#*=}
    snapshot="$(TZ=UTC date +%Y%m%d)local${first_tree:0:7}"
  fi
  # Fresh per run, so the recipe may build inside it.
  mounts=(-v "$src:/src:Z")
  env+=(-e "SRC=/src/$package" -e "REYNARD_COMMIT=$commit" -e "REYNARD_SNAPSHOT=$snapshot")
  entry="/src/$package/packaging/build.sh"
else
  commit=$(awk -v key="$package" '$1 == key { print $2 }' "${REYNARD_PINS:-/dev/null}")
  [[ $commit =~ ^[0-9a-f]{40}$ ]] || {
    echo "no recipe at $recipes/$package/build.sh and no pin for $package" >&2
    exit 1
  }
  src="$work/reynard"
  git init -q "$src"
  git -C "$src" remote add origin "$reynard_git"
  git -C "$src" sparse-checkout set "$package"
  # The history without file contents, for the last commit that changed
  # the app's folders.
  git -C "$src" fetch -q --filter=blob:none origin "$commit"
  git -C "$src" checkout -q FETCH_HEAD
  recipe_dir="$src/$package/packaging"
  [[ -f $recipe_dir/build.sh ]] || {
    echo "$package/packaging/build.sh is missing at $commit" >&2
    exit 1
  }
  folders=("$package")
  extra=$(sed -n 's/^# reynard:folders=//p' "$recipe_dir/build.sh" | head -1)
  if [[ -n $extra ]]; then
    IFS=, read -ra more <<<"$extra"
    folders+=("${more[@]}")
    git -C "$src" sparse-checkout set "${folders[@]}"
  fi
  trees=()
  for folder in "${folders[@]}"; do
    trees+=("$folder=$(git -C "$src" rev-parse "HEAD:$folder")")
  done
  source_line="reynard:$(IFS=,; echo "${trees[*]}")"
  snapshot=$(TZ=UTC git -C "$src" log -1 --abbrev=7 --date=format-local:%Y%m%d --format='%cdgit%h' \
    HEAD -- "${folders[@]}")
  # Fresh per run, so the recipe may build inside it.
  mounts=(-v "$src:/src:Z")
  env+=(-e "SRC=/src/$package" -e "REYNARD_COMMIT=$commit" -e "REYNARD_SNAPSHOT=$snapshot")
  entry="/src/$package/packaging/build.sh"
fi

mkdir -p "$out"
out=$(cd "$out" && pwd)
if [[ $mode == "describe" ]]; then
  rm -f "$out/describe.tsv"
  mounts+=(-v "$out:/describe:Z")
else
  [[ ${RELEASE_N:-} =~ ^[0-9]+$ ]] || {
    echo "build needs RELEASE_N" >&2
    exit 1
  }
  mounts+=(-v "$out:/output:Z")
fi

"$container" "${container_args[@]}" run --rm "${env[@]}" -v "$helpers_dir:/helpers:ro,Z" "${mounts[@]}" \
  "$image" bash "$entry" "$mode"

if [[ $mode == "describe" ]]; then
  # The whole recipe folder: helper files beside build.sh are part of it.
  recipe_hash=$(cd "$recipe_dir" && find . -type f -print0 | LC_ALL=C sort -z |
    xargs -0 sha256sum | sha256sum | cut -d' ' -f1)
  [[ -s $out/describe.tsv ]] || {
    echo "$package described nothing" >&2
    exit 1
  }
  {
    printf 'recipe\t%s\n' "$recipe_hash"
    if [[ -n $source_line ]]; then
      printf 'source\t%s\n' "$source_line"
    fi
    cat "$out/describe.tsv"
  } >"$out/describe.tsv.new"
  mv "$out/describe.tsv.new" "$out/describe.tsv"
fi
