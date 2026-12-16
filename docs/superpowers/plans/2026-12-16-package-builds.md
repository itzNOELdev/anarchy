# Package Builds That Keep Themselves Current Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `ferret-linux/packages` rebuilds exactly what went stale (upstream version or bytes, a linked library, the recipe, an Anarchy app's code) at a release that only counts up, publishes only what installs, and builds Anarchy's apps from pins and recipes that live in the anarchy repo.

**Architecture:** Every recipe runs in two modes, `describe` (what it would build and from what) and `build`. A Python resolver fingerprints each description, diffs it against a `manifest.json` published with the repodata, and plans the build set with a release number per package. Publishing renames assets by content hash, gates them with `dnf repoclosure`, and commits repodata and manifest together. Anarchy's apps are listed in `packaging/pins` in the anarchy repo, with each recipe at `<folder>/packaging/build.sh`, read at the pin.

**Tech Stack:** bash 5 (anarchy `AGENTS.md` style), Python 3 standard library only (resolver and its `unittest` tests), GitHub Actions, docker/podman with `quay.io/fedora/fedora-bootc:latest`, dnf5, createrepo_c, gh.

**Spec:** `docs/superpowers/specs/2026-12-16-package-builds-design.md`

## Global Constraints

- Release for built packages: `<N>.<info>.mink`, or `<N>.mink` when info is empty; N starts at 1 for a new upstream version and goes up by one on every rebuild at the same version.
- On migration, N starts one above the leading number of each package's currently published release.
- Republished packages keep upstream's file name and are re-fetched when the upstream `pkgid` differs from the one recorded.
- Fingerprint = sha256 over: the recipe file, the helper library version, the source identity, `name-version` (not release) of each linked library. Never compilers or tools.
- Asset names: `<nvr>.<sha8>.rpm`; prune assets the current manifest doesn't reference and that are older than one day.
- `manifest.json` is committed to the Pages repo in the same commit as the repodata. A missing manifest means "everything changed".
- Builds run in `quay.io/fedora/fedora-bootc:latest`, one fresh container per package.
- `packaging/pins` line format: `<app> <40-hex commit>`; `#` starts a comment.
- Tokens: `PACKAGES_DISPATCH_TOKEN` (anarchy → packages), `ANARCHY_DISPATCH_TOKEN` (packages → anarchy `builder.yml`); a missing token skips its step with a notice.
- The existing `force_packages` dispatch input stays.
- Commit on main in both repos, one task per commit, never amend/rebase/force-push; messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. In anarchy, commit with explicit paths (`git commit -- <paths>`): the index carries unrelated staged work.
- Never source or execute a downloaded PKGBUILD or script.

## Decisions made here (the spec's "left to the builder")

- **Describe format:** tab-separated lines in `describe.tsv`:
  - `rpm <name> <version> <arch> <info>` (a built RPM; info may be empty)
  - `republish <filename> <pkgid>` (an RPM taken from elsewhere under its own name)
  - `source <identity>` (`git:<url>@<sha>`, `tarball:<url>@sha256:<hex>`, `npm:<pkg>@<version>`, `anarchy:<folder>=<tree>[,<folder>=<tree>]`)
  - `link <name> <version>`
  - `recipe <sha256>` (added by the runner), `helpers <int>` and `dist <.fcNN>` (added by `describe_done`)
- **Helper library:** `packages/.github/scripts/lib.sh`, `FERRET_HELPERS=1`. A recipe runs as `bash build.sh describe|build` and starts with `source "${FERRET_LIB:?}"`.
- **Anarchy pins are keyed by folder** (`nvim`, not `anarchy-nvim`): the folder is where the recipe is; RPM names come from the recipe. A pins key equal to a packages-repo recipe directory is an error.
- **Anarchy source identity is the folder's git tree hash at the pin**, not the commit: `packaging/pin --all` then rebuilds only apps whose code changed. The commit still reaches the release as info (`20261216git31e0a30`).
- **Extra folders:** a recipe header line `# anarchy:folders=dook`.
- **Manifest shape:** `{"version": 1, "packages": {<key>: Entry}}`, Entry = `{"fingerprint", "n", "recipe", "helpers", "source": [..], "links": {name: version}, "rpms": [[name, version, arch, info]], "republish": {filename: pkgid}, "assets": {expected_name: asset_name}, "reasons": [..], "closure_ok": bool}`; path `repo/pkgs/x86_64/manifest.json` in `ferret-linux/ferret-linux.github.io`. It is read through `gh api` (raw), never the Pages or raw CDN, which cache.
- **N floor:** N is also raised above any published asset's leading release for the same name-version, so a stale manifest can never reuse an NVR.
- **Fingerprint covers the whole recipe output**, republished lines included: a recipe that mixes both rebuilds its built RPMs at N+1 when only a republished sibling changed. That's harmless, and keeps one N per recipe.
- **The share picker's version floor is dropped:** the `lure` fork pins it by commit (step 3) before a floor would matter.
- **playwright-cli's version comes from npm's `latest` dist-tag:** it is installed from npm, so npm is upstream.
- **Closure guard:** "no longer installs" triggers a rebuild only for a package whose entry has `closure_ok: true`. That way a dependency the check can't see (a repo the image has and the check lacks) never causes a rebuild loop. At publish, a new build that fails closure is reverted only when its previous entry passed.
- **`packaging/check` tests ancestry against `HEAD`,** not `main`, so it works on pull requests too.
- **publish and update-repo become one job,** so the gate, the repodata and the manifest share files.

## Review Focus

1. A run starting before the previous run's manifest is visible (stale manifest): N must still exceed every published release of that name-version. The test is in Task 1.
2. Upstream's latest version going backwards (a yanked release): hold the published package and report it; never publish a lower EVR. The test is in Task 1.
3. One package's build failing: every other package still publishes, and the failed one keeps its previous entry and assets. The test is in Task 2.
4. A closure failure caused by a repo the check lacks: at most it reports, never a rebuild every run, and a new build is not blocked when the old one failed the same way. The tests are in Task 11.
5. Characters GitHub rewrites in asset names (`~`, `^`, an epoch `:`): the manifest's asset names must equal what GitHub serves. The test is in Task 2.

---

## Step 1: helpers, contract and manifest (packages repo, `~/Projects/packages`)

### Task 1: Resolver planning

**Files:**
- Create: `.github/scripts/resolve.py`
- Test: `.github/scripts/test_resolve.py`

**Interfaces:**
- Produces:
  - `rpmvercmp(a: str, b: str) -> int` (rpm's segment comparison, including `~` and `^`);
  - `parse_describe(text: str) -> Describe` (dataclass with `rpms: list[tuple[str,str,str,str]]`, `republish: dict[str,str]`, `source: list[str]`, `links: dict[str,str]`, `recipe: str`, `helpers: int`, `dist: str`);
  - `fingerprint(d: Describe) -> str` (sha256 hex of canonical JSON of every field except `dist`, with lists sorted);
  - `release(n: int, info: str) -> str`;
  - `expected_names(d: Describe, n: int) -> list[str]` (built names sanitized like `rpm-name.sh`, plus republish filenames);
  - `plan(manifest: dict|None, describes: dict[str, Describe], published: list[str], forced: set[str], broken: set[str]) -> dict`.
  - CLI: `resolve.py plan --manifest FILE --published FILE --describe-dir DIR [--force FILE] [--broken FILE] --out plan.json --matrix matrix.json`, where a missing `--manifest` file means no manifest.
- The plan entry per key is `{"action": "build"|"keep"|"hold", "reasons": [str], "n": int, "expected": [str], "entry": Entry}`. The matrix is `{"include": [{"package": key, "release_n": n, "expected": [...]}]}`.

- [ ] **Step 1: Write the failing tests** in `test_resolve.py` (`unittest`), named and asserting:
  - `test_rpmvercmp`: `rpmvercmp("6.12.1","6.11.2") == 1`, `("1.0~rc1","1.0") == -1`, `("1.0^git1","1.0") == 1`, `("0.2.4","0.2.4") == 0`.
  - `test_release`: `release(3,"") == "3.mink"`, `release(1,"20261216git31e0a30") == "1.20261216git31e0a30.mink"`.
  - `test_new_package_builds_at_1`: no manifest, no published assets, so action `build`, `n == 1`, reasons `["new package"]`.
  - `test_unchanged_keeps`: manifest entry with the same fingerprint, so action `keep` and `expected` equals the entry's asset keys.
  - `test_library_moved`: `links` `qt6-qtbase-devel` 6.11.2 → 6.12.1 at the same version gives `n == prev+1` and reason `"library moved: qt6-qtbase-devel 6.11.2 → 6.12.1"`.
  - `test_new_version_resets_n`: version 0.2.4 → 0.2.5 gives `n == 1` and reason `"new upstream version: qtengine 0.2.4 → 0.2.5"`.
  - `test_upstream_bytes_changed`: republish pkgid differs, so `build` with reason `"upstream bytes changed: <filename>"`.
  - `test_recipe_changed`, `test_source_changed` (an `anarchy:` source gives reason `"pin moved"`), `test_forced` (reason `"forced"`).
  - `test_migration_n_from_published`: no manifest, published `qtengine-0.2.4-2.mink.fc45.x86_64.rpm`, so `n == 3`.
  - `test_stale_manifest_floor`: manifest n=3, published also has `qtengine-0.2.4-4.mink.fc45.x86_64.1a2b3c4d.rpm`, fingerprint changed, so `n == 5`.
  - `test_floor_ignores_longer_names`: published `qtengine-qt5-0.2.4-9.mink…` does not raise qtengine's n.
  - `test_version_backwards_holds`: manifest version 1.10.1, describe 1.10.0, so action `hold`, reason `"upstream version went backwards: try 1.10.1 → 1.10.0"`, and the entry is the previous one.
  - `test_expected_names_sanitized`: an epoch `1:` and a `^` in a version come out as rpm-name.sh does.

- [ ] **Step 2: Run them to see them fail**
  - Run: `/usr/bin/python3 -m unittest discover -s .github/scripts -p 'test_*.py'`
  - Expected: ImportError / failures for every test.
- [ ] **Step 3: Implement `resolve.py`** to the interfaces above.
  - `reasons` lists every differing component; `n` follows the global rule and then the floor (regex `^<re.escape(name)>-<re.escape(version)>-(\d+)\.`).
  - A recipe with no built RPMs has `n == 0`.
- [ ] **Step 4: Run the tests.** Expected: all pass.
- [ ] **Step 5: Commit** `resolve.py` and `test_resolve.py`: "Add a resolver that plans builds from fingerprints".

### Task 2: Resolver finalize and asset names

**Files:**
- Modify: `.github/scripts/resolve.py`
- Modify: `.github/scripts/test_resolve.py`

**Interfaces:**
- Consumes: the plan JSON from Task 1.
- Produces:
  - `asset_name(expected: str, sha256_hex: str) -> str`: `expected` without `.rpm`, `~` → `.`, plus `.<sha[:8]>.rpm`.
  - `finalize(plan: dict, rpms: dict[str, str]) -> tuple[dict, list[str]]`: takes the signed files in the output dir, as expected name → sha256, and returns the manifest and the failed keys.
  - `prune_list(manifest: dict, assets: list[dict], now: datetime) -> list[str]`, where the assets are `{"name", "created_at"}`.
  - CLI:
    - `resolve.py finalize --plan F --rpms DIR --out manifest.json`: renames the files in DIR to their asset names, prints failed keys to stderr, exits 0;
    - `resolve.py assets --manifest F`: prints every asset name;
    - `resolve.py prune --manifest F --assets-json F`: prints names to delete.

- [ ] **Step 1: Write the failing tests:**
  - `test_asset_name`: `asset_name("foo-1.0~rc1-1.mink.fc45.x86_64.rpm","1a2b3c4d99") == "foo-1.0.rc1-1.mink.fc45.x86_64.1a2b3c4d.rpm"`.
  - `test_finalize_build`: a built package's entry gets the plan fingerprint, n and `assets` mapping.
  - `test_finalize_failed_build_keeps_previous`: a planned build with no files gives the previous entry unchanged, and the key is in failed.
  - `test_finalize_new_package_failed_dropped`: a new package that failed is absent.
  - `test_finalize_keep_and_hold_copy_previous`: keep and hold entries are copied unchanged.
  - `test_prune_list`: an unreferenced asset 2 days old is pruned; one unreferenced and 2 hours old is kept; a referenced one is kept.
- [ ] **Step 2: Run them to see them fail.** Run: as in Task 1. Expected: the new tests fail.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run them.** Expected: all pass.
- [ ] **Step 5: Commit**: "Let the resolver write the manifest and name assets by content".

### Task 3: Recipe helper library and runner

**Files:**
- Create: `.github/scripts/lib.sh`, `.github/scripts/run-recipe.sh`, `.github/scripts/describe-all.sh`
- Create: `.github/scripts/tests/lib-test.sh`, `.github/scripts/tests/fixtures/hello/build.sh`, `.github/scripts/tests/fixtures/hello/hello.sh`
- Keep: `rpm-name.sh`, `sanitize.sh`

**Interfaces:**
- `lib.sh`, sourced by a recipe; `$1` of the recipe is the mode, and any other mode dies. It provides:
  - `FERRET_HELPERS=1`, `MODE`, `NVR_DIST`, `NVR_ARCH`, and `info`/`ok`/`die`;
  - `describe_rpm name version arch [info]`, `describe_source id`, `describe_republish file pkgid` (no-ops in build);
  - `build_deps spec...`:
    - describe: `link` lines for each spec whose first word ends in `-devel` or `-static`, version from `dnf repoquery --latest-limit=1 --qf '%{name}\t%{version}'`;
    - build: `dnf install -y -q --setopt=install_weak_deps=False` of all specs.
  - `republish_dnf pkg...`:
    - describe: `republish` lines for the x86_64/noarch binary RPMs `dnf download --url` resolves, with pkgids read from the enabled repos' cached `primary.xml` (python3 in the container);
    - build: `dnf download` into `/output`, then names sanitized.
  - `fetch_tarball url dest`: downloads in both modes and `describe_source tarball:<url>@sha256:<hex>`;
  - `gh_latest_release owner/repo`: prints the latest release tag minus a leading `v`, using `GITHUB_TOKEN` when set;
  - `npm_latest pkg`: npm registry `dist-tags.latest`;
  - `mink_release [info]`: needs `RELEASE_N` in build mode and dies in describe mode;
  - `spec_files stage`: prints `%dir` lines for directories no installed package owns, then every file and link;
  - `describe_done`: describe mode writes `helpers`/`dist` lines and exits 0.
- `run-recipe.sh <describe|build> <key> <outdir>`:
  - runs `/repo/<key>/build.sh <mode>` in a fresh `${CONTAINER:-docker}` container of `${BUILD_IMAGE:-quay.io/fedora/fedora-bootc:latest}`;
  - mounts the repo at `/repo:ro`, `.github/scripts` at `/helpers:ro` and `<outdir>` at `/output` (build) or `/describe` (describe);
  - env: `FERRET_LIB=/helpers/lib.sh`, `DESCRIBE_OUT=/describe/describe.tsv`, `RELEASE_N`, `GITHUB_TOKEN`;
  - in describe mode, prepends `recipe <sha256 of the recipe file>`.
- `describe-all.sh <outdir> [key...]`: writes `<outdir>/<key>.tsv` for each recipe and exits non-zero if any describe fails or is empty.

- [ ] **Step 1: Write the failing test** `tests/lib-test.sh`. The fixture `hello` uses `build_deps rpm-build zlib-devel`, `describe_source git:fixture@0000000`, `describe_rpm hello 1.0 noarch fixture`, `describe_done`, and packages `hello.sh` into `/usr/bin/hello` with `spec_files`. Assertions:
  - `describe` output has `recipe <64hex>`, `rpm\thello\t1.0\tnoarch\tfixture`, `link\tzlib-devel\t<non-empty>`, `helpers\t1` and `dist\t.fc`;
  - `RELEASE_N=3` build produces exactly `hello-1.0-3.fixture.mink.fc*.noarch.rpm`;
  - a second fixture recipe running `republish_dnf tzdata` describes `republish\ttzdata-*.noarch.rpm\t<64hex>`;
  - `bash build.sh bogus` exits non-zero.
- [ ] **Step 2: Run it to see it fail.**
  - Run: `CONTAINER=podman bash .github/scripts/tests/lib-test.sh > /tmp/claude-1000/s/659174768497/scratchpad/lib-test.log 2>&1`
  - Expected: fails (run-recipe.sh missing).
- [ ] **Step 3: Implement** the three scripts, with `lib.sh`'s header documenting the contract (it is the interface the anarchy repo's recipes use).
- [ ] **Step 4: Run it.** Expected: all `ok`.
- [ ] **Step 5: Commit** the scripts and tests: "Add the describe/build recipe library and runner".

### Task 4: Switch every recipe and the workflow to fingerprints

**Files:**
- Modify: all 39 `*/build.sh`, `.github/workflows/build.yml`
- Delete: `.github/scripts/nvr.sh`, `.github/scripts/probe.sh`

**Interfaces:**
- Consumes: Tasks 1–3.
- Each recipe:
  - `source "${FERRET_LIB:?}"`, with its own `info`/`ok`/`die` dropped;
  - `emit_nvr n v R a` → `describe_rpm n v a [info]`, with `Release: $(mink_release [info])` in its spec;
  - its dnf build-dependency install → `build_deps` placed before `describe_done`;
  - `emit_dnf_urls` → `republish_dnf`; helium-drm's raw name → `describe_republish "helium-drm-…" <helium-bin pkgid>`;
  - the source download → `fetch_tarball` or `describe_source git:…@<sha>`;
  - `RELEASE=` lines go.
  - Anarchy-app recipes keep `fetch_anarchy` and add `describe_source anarchy:<folder>=<tree>` (tree from `git -C … rev-parse HEAD:<folder>`) until Task 10 removes them. `anarchy-src.sh` stays for now.
- `build.yml`:
  - **resolve:** fetches `manifest.json` with `gh api -H 'Accept: application/vnd.github.raw' repos/ferret-linux/ferret-linux.github.io/contents/repo/pkgs/x86_64/manifest.json` (404 means none), plus the published asset names; then `describe-all.sh`, then `resolve.py plan`. It uploads `plan.json` as artifact `plan` and outputs `matrix`/`any`.
  - **build:** `RELEASE_N=${{ matrix.release_n }} run-recipe.sh build <pkg> output/<pkg>`, then sanitize, then the exact-set check against `matrix.expected`.
  - **publish:** `if: always() && needs.resolve.result == 'success' && needs.resolve.outputs.any == 'true'`; sign; `resolve.py finalize`, with asset names still equal to the expected names until Task 5 (pass `--no-content-names`); upload only names not yet published; prune the published names the manifest doesn't reference.
  - **update-repo:** unchanged, plus `manifest.json` written into `website/repo/pkgs/x86_64/` and committed with the repodata. It fails the run at the end if finalize reported failed keys.

- [ ] **Step 1: Describe every recipe locally**
  - Run: `CONTAINER=podman bash .github/scripts/describe-all.sh /tmp/claude-1000/s/659174768497/scratchpad/describe > /tmp/claude-1000/s/659174768497/scratchpad/describe.log 2>&1`
  - Expected: 39 non-empty `.tsv` files.
- [ ] **Step 2: Plan against the live repo with no manifest**
  - Run `resolve.py plan` with the release's asset names.
  - Expected: every key `build`, and each built package's `n` one above its published release (qtengine `n == 3`).
- [ ] **Step 3: Build three representative recipes locally**
  - Run: `RELEASE_N=3 run-recipe.sh build qtengine …`, then `docker-ce`, then `den`.
  - Expected: each output set equals its plan's `expected`.
- [ ] **Step 4: Commit** recipes, workflow and deletions: "Rebuild packages when what they are built from changes".
- [ ] **Step 5: Push, and read the run's real conclusion** with `gh run view <id> -R ferret-linux/packages --json conclusion,jobs`.
  - Expected: success, `manifest.json` in the Pages repo, and an anarchy image build installing from it.

### Task 5: Content-named assets and manifest-driven repodata

**Files:**
- Modify: `.github/workflows/build.yml`, `.github/scripts/resolve.py` (drop `--no-content-names`)

- [ ] **Step 1: Change publish:**
  - finalize renames the signed files to `asset_name`;
  - the upload never uses `--clobber`;
  - merge update-repo into publish;
  - download only `resolve.py assets` from the release into the createrepo dir, and build repodata from those;
  - commit repodata and manifest together, then prune with `resolve.py prune` over `gh api repos/{repo}/releases/{id}/assets --paginate`.
  - Remove the workflow comment about the same-name re-upload race, which no longer exists.
- [ ] **Step 2: Verify the published set**
  - Run the workflow with `force_packages=try`.
  - Expected: `try`'s new asset ends in `.<8 hex>.rpm`, repodata `location href` names it, and `dnf install try` works in a `fedora-bootc` container with `ferret-pkgs.repo`.
- [ ] **Step 3: Commit**: "Name package assets by content and build repodata from the manifest".

## Step 2: dynamic versions

### Task 6: Five versions from upstream

**Files:**
- Modify: `disktree/build.sh`, `herdr/build.sh`, `try/build.sh`, `qtengine/build.sh` (`VERSION=$(gh_latest_release <owner/repo>)`), `playwright-cli/build.sh` (`VERSION=$(npm_latest @playwright/cli)`)

- [ ] **Step 1: Describe the five**
  - Run: `describe-all.sh <dir> disktree herdr try qtengine playwright-cli`.
  - Expected: each `rpm` line's version is upstream's latest, checked by hand against the release page or `npm view`.
- [ ] **Step 2: Commit**: "Take five packages' versions from upstream". Push, and read the run's conclusion.

## Step 3: Anarchy side (anarchy repo, `~/Projects/anarchy`)

### Task 7: Import the screen-share picker as `lure`

**Files:**
- Create: `lure/` (upstream `WhySoBad/hyprland-preview-share-picker` at `main`, without `.git`)
- Modify: `AGENTS.md` (table row: `lure/` | The screen-share picker (Rust), soft fork of `WhySoBad/hyprland-preview-share-picker`)

- [ ] **Step 1: Create the mirror** `itzNOELdev/hyprland-preview-share-picker-fork` the way the other mirrors were made (check `gh repo view itzNOELdev/folio-fork --json isFork,parent`), and push upstream `main` to it untouched.
- [ ] **Step 2: Copy the tree in**
  - Copy upstream `main`'s tree into `lure/`.
  - Check that `git log -1` of the mirror is newer than `90ee200` and contains upstream #33 and #35.
- [ ] **Step 3: Commit**: "Import hyprland-preview-share-picker <version> as lure" (style of `c18b7d1e3`).

### Task 8: Move the twelve recipes into the apps' folders

**Files:**
- Create: `<folder>/packaging/build.sh` for albino, burrow (`# anarchy:folders=dook`), collar, den, kit, nvim, pelt, rouse, snare, stash, warren and lure.
  - Each comes from the packages recipe, with these changes:
    - `fetch_anarchy` and the pin removed;
    - the source taken from `$SRC`, which the runner sets to `/src/<folder>`;
    - `describe_source` left to the runner;
    - the snapshot taken from `$ANARCHY_SNAPSHOT`.
  - collar's comes from `wm-hyprland`'s collar half: it enables the COPR, uses `build_deps "hyprland-devel = $HYPRLAND_EVR" …` and info `hypr<VR>.$ANARCHY_SNAPSHOT`.
  - lure's comes from `hyprland-preview-share-picker/build.sh`, with the version read from `lure/Cargo.toml`. The RPM name stays `hyprland-preview-share-picker`.

- [ ] **Step 1: Check each recipe in the image's build container**
  - Run each with `bash -n`.
  - Run a describe of den through a local runner invocation (Task 10's interface, run by hand: checkout at `/src`, `SRC=/src/den`).
  - Expected: the den describe prints `rpm den <version> x86_64 <snapshot>`.
- [ ] **Step 2: Commit** the twelve files: "Keep each app's package recipe beside its code".

### Task 9: Pins, the pin command, the check and the dispatch

**Files:**
- Create:
  - `packaging/pins`: header comment plus one line per Task 8 folder, at the commit of Task 8;
  - `packaging/pin`;
  - `packaging/check`;
  - `packaging/test`;
  - `.github/workflows/packaging.yml`.
- Modify: `AGENTS.md` (`packaging/` row, and a "Shipping an app" paragraph: change the app, `packaging/pin <app>`, commit, push).

**Interfaces:**
- `packaging/pin <folder>... | --all`: writes HEAD's sha into `pins`, keeping the comments and the lines sorted.
  - It refuses a folder with uncommitted changes (`git status --porcelain -- <folder>`) or without `<folder>/packaging/build.sh`.
  - `--all` means every folder that has one.
- `packaging/check`, from the repo root, fails with a message naming the line when:
  - a line doesn't match `^[a-z0-9-]+ [0-9a-f]{40}$`;
  - a key is duplicated;
  - a commit isn't an ancestor of `HEAD`;
  - `<sha>:<folder>/packaging/build.sh` is missing;
  - a folder at HEAD has a recipe but no pin.
- `packaging.yml`:
  - on push and pull_request: checkout with `fetch-depth: 0`, then `packaging/test` and `packaging/check`;
  - on push to `main` that changed `packaging/pins`: `gh workflow run build.yml -R ferret-linux/packages` with `GH_TOKEN: ${{ secrets.PACKAGES_DISPATCH_TOKEN }}`, or `::notice::` when the secret is empty.

- [ ] **Step 1: Write the failing test** `packaging/test`. It builds a throwaway git repo with two app folders and checks:
  - `pin a` writes HEAD for `a` only;
  - `pin a` with a dirty `a/` fails and leaves `pins` unchanged;
  - `check` fails on a malformed line, on a sha from an unrelated branch, on a pinned commit lacking the recipe, and on an unpinned recipe folder;
  - `check` passes on a good file.
- [ ] **Step 2: Run it to see it fail.**
  - Run: `cd anarchy && test/in-image bash ../packaging/test > /tmp/claude-1000/s/659174768497/scratchpad/packaging-test.log 2>&1`
  - Expected: fails (no `pin`/`check`).
- [ ] **Step 3: Implement** `pin` and `check`, then write `pins` with `packaging/pin --all`.
- [ ] **Step 4: Run** the test and `packaging/check`. Expected: all `ok`; the check passes.
- [ ] **Step 5: Commit**: "Pin the commits Anarchy's apps are packaged from". Push anarchy.

### Task 10: The packages repo builds Anarchy's apps from the pins

**Files (packages repo):**
- Modify: `.github/scripts/run-recipe.sh`, `.github/scripts/describe-all.sh`, `.github/workflows/build.yml`, `wm-hyprland/build.sh` (republish only)
- Delete: the folders `albino anarchy-nvim burrow den hyprland-preview-share-picker kit pelt rouse snare stash warren`, and `.github/scripts/anarchy-src.sh`
- Test: `.github/scripts/tests/lib-test.sh`

**Interfaces:**
- `describe-all.sh` reads pins from `ANARCHY_PINS` (a file), or else from `gh api -H 'Accept: application/vnd.github.raw' repos/itzNOELdev/anarchy/contents/packaging/pins?ref=main`. It errors if a key equals a recipe directory.
- For a pins key, `run-recipe.sh`:
  - fetches the pin (`git fetch --depth 1 --filter=blob:none`), sparse-checks-out the folder plus its `# anarchy:folders=` list, and mounts it at `/src:ro`;
  - runs `/src/<folder>/packaging/build.sh`;
  - exports `SRC=/src/<folder>`, `ANARCHY_COMMIT`, and `ANARCHY_SNAPSHOT` (`%cdgit%h` in UTC, as `anarchy_snapshot` did);
  - adds `source anarchy:<folder>=<tree>[,…]` and `recipe <sha256>` itself.
  - `ANARCHY_GIT` overrides the repository URL.

- [ ] **Step 1: Write the failing test:** add to `lib-test.sh` a case with a local git repo (`ANARCHY_GIT=file://…`) holding `app/packaging/build.sh` (fixture `hello`'s recipe using `$SRC`) and `ANARCHY_PINS` naming it. It asserts the describe has `source\tanarchy:app=<tree>` and an `rpm` line with info `<date>git<7hex>`.
- [ ] **Step 2: Run it to see it fail.**
- [ ] **Step 3: Implement**, delete the folders and `anarchy-src.sh`, and cut `wm-hyprland` to the republish.
- [ ] **Step 4: Run the test**, then run `describe-all.sh` for every key against the real pins. Expected: all `ok`; 28 own recipes + 12 pins described.
- [ ] **Step 5: Commit**: "Build Anarchy's apps from the pins in the anarchy repo". Push, read the run's conclusion, and check an anarchy image builds.

## Step 4: closure gate, run summary and image dispatch (packages repo)

### Task 11: Closure check and publish gate

**Files:**
- Create: `.github/scripts/closure.sh`
- Modify: `.github/scripts/resolve.py`, `.github/scripts/test_resolve.py`, `.github/workflows/build.yml`

**Interfaces:**
- `closure.sh <ferret-repo-url-or-dir> <out-file>`:
  - runs `dnf repoclosure --check ferret` in `fedora-bootc:latest`, with Fedora, updates, the negativo17 multimedia repo and any other repo `images/Containerfile` in anarchy enables during its build, plus `ferret` at the given location;
  - writes one failing RPM name per line, and exits non-zero only when the check itself can't run.
- `plan(..., broken=…)`: adds `"no longer installs"` to the reasons of a package with one of those RPM names, only if its entry has `closure_ok: true`.
- `resolve.py gate --manifest cand.json --previous prev.json --broken-before F --broken-after F --out manifest.json`:
  - reverts to the previous entry each built package that is in broken-after, but whose previous entry exists and isn't in broken-before;
  - sets `closure_ok` for every entry;
  - prints the reverted keys.

- [ ] **Step 1: Write the failing tests:**
  - `test_broken_rebuilds_once`: `closure_ok` true and broken gives `build` with reason `"no longer installs"`; `closure_ok` false and broken gives `keep`.
  - `test_gate_reverts_regression`: a new build broken while the old one was fine is reverted.
  - `test_gate_keeps_when_old_also_broken`: kept with `closure_ok` false.
  - `test_gate_new_package_broken_kept_flagged`: a brand-new package has no previous, so it is kept with `closure_ok` false.
- [ ] **Step 2: Run them to see them fail.**
- [ ] **Step 3: Implement** `closure.sh` and the resolver.
  - **resolve job:** `closure.sh https://ferret-linux.github.io/repo/pkgs/x86_64/` feeds `--broken`.
  - **publish job:** repodata from the candidate manifest goes into a local dir; `closure.sh file://…`, then `gate`, then rebuilt repodata if anything was reverted; the run fails at the end and names the reverted packages.
- [ ] **Step 4: Run the tests, and run `closure.sh` against the live repo.** Expected: tests pass; the live check runs and lists nothing, or only names explained by a missing repo (recorded in the ledger).
- [ ] **Step 5: Commit**: "Publish only packages that install". Push, and read the run's conclusion.

### Task 12: Run summary and anarchy image dispatch

**Files:**
- Modify: `.github/scripts/resolve.py`, `.github/scripts/test_resolve.py`, `.github/workflows/build.yml`

**Interfaces:**
- `summary(plan: dict, manifest: dict|None) -> str`: a markdown table `| Package | Old → new | Reason |`, one row per built or held key, with old/new as `version-N`; `"Nothing to rebuild."` when there are none.
- CLI: `resolve.py summary --plan F [--manifest F]`.

- [ ] **Step 1: Write the failing test** `test_summary_rows`: a plan with qtengine (library moved) and try (held) gives two rows containing `qtengine`, `0.2.4-2 → 0.2.4-3` and the reason.
- [ ] **Step 2: Run it to see it fail.**
- [ ] **Step 3: Implement.**
  - The resolve job appends the plan's summary to `$GITHUB_STEP_SUMMARY`, and publish appends the final one.
  - Last publish step, when anything was published: `gh workflow run builder.yml -R itzNOELdev/anarchy --ref main` with `GH_TOKEN: ${{ secrets.ANARCHY_DISPATCH_TOKEN }}`, or a `::notice::` naming the missing secret.
- [ ] **Step 4: Run the tests.** Expected: pass.
- [ ] **Step 5: Commit**: "Summarize each package run and start the image build". Push, and read the run's conclusion.
