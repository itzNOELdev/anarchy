# Shared Package Recipe Runner

`packaging/runner/` is the shared recipe runner used by local Reynard builds (`Latest` and `Dev`) and intended to replace the duplicated copy in `reynard-linux/packages`.

## Contents

- `run-recipe.sh` — runs one recipe in a fresh build container for `describe` or `build`. Supports:
  - External recipes (`<RECIPES>/<package>/build.sh`).
  - Pinned Reynard apps (`REYNARD_PINS` + `REYNARD_GIT`).
  - Pre-captured local monorepo snapshots (`REYNARD_SOURCE_DIR`) without requiring a git remote or mutating any checkout.
- `lib.sh` — helper library sourced by every recipe (`REYNARD_LIB=/helpers/lib.sh`).
- `rpm-name.sh` — shared RPM asset filename sanitizer.

## Integration for `reynard-linux/packages`

`reynard-linux/packages` was **not** modified by the Anarchy-side change (separate repository boundary). To switch `reynard-linux/packages` onto this shared runner:

1. Check out `reynard-linux/reynard` at a pinned commit SHA in `.github/workflows/build.yml` (and in `tests/lib-test.sh`).
2. Replace `.github/scripts/{run-recipe.sh,lib.sh,rpm-name.sh}` with thin wrappers that invoke `<reynard-checkout>/packaging/runner/run-recipe.sh` (or source `lib.sh` / `rpm-name.sh` from it), preserving `CONTAINER`, `BUILD_IMAGE`, `RECIPES`, `REYNARD_GIT`, `REYNARD_PINS`, `RELEASE_N`, and `GITHUB_TOKEN`.
3. Update `.github/scripts/sanitize.sh` to source `<reynard-checkout>/packaging/runner/rpm-name.sh`.
4. Keep `resolve.py`, `describe-all.sh`, `closure.sh`, and `repodata.sh` unchanged in `reynard-linux/packages`.

Until that PR lands in `reynard-linux/packages`, keep `REYNARD_HELPERS` and the `describe.tsv` / `source\treynard:...` contract identical in both places.
