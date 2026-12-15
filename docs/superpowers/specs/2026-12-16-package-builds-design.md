# Package builds that keep themselves current

Design for how `ferret-linux/packages` decides what to build, and how it builds Anarchy's own apps.

## Why

On 2026-12-15 Fedora moved Qt from 6.11 to 6.12. qtengine and stash link Qt's private API, so their published builds stopped installing and every Anarchy image build failed. Nothing rebuilt them: the packages repo skips a package whenever an RPM of the predicted file name is already published, and qtengine's name hadn't changed. It took a hand-edited `RELEASE=2.mink` to fix.

The same shape shows up elsewhere:
- Five packages hardcode an upstream version nobody chose to hold.
- Every change to an Anarchy app needs a second commit in the packages repo: bumping `ANARCHY_COMMIT=`, and sometimes editing the recipe, as den's and warren's `pkgbuild/` → `data/` rename did.

## Goals

1. A scheduled run works out on its own what is stale and rebuilds it. Nobody edits a version or release number by hand.
2. A package rebuilds when any of these change:
   - its upstream version;
   - its upstream bytes at the same version;
   - a library it links against;
   - its recipe;
   - its Anarchy pin.
3. Versions come from upstream. A hardcoded version stays only where upstream's latest is known bad, with the reason written beside it.
4. Anarchy's apps are pinned and described in the anarchy repo. The packages repo holds no per-app knowledge, so a change in anarchy never needs a commit in packages.
5. The repo never publishes metadata naming a package that can't install.

## Non-goals

- Building Anarchy apps from unpinned main. The user chose explicit pins: following main is a gamble.
- Changing which packages exist, or how they are signed and hosted (GitHub release assets, repodata on the Pages site).
- Changing the builds of the other Ferret images. They benefit, since they use the same repo.

## Anti-goals

These would make it a failure even if it worked:
- **Rebuild storms:** every compiler or tool update rebuilding everything.
- **A release that goes backwards,** or two builds of one version-release with different contents served at once.
- **A half-published run:** new assets without matching metadata, or metadata pointing at deleted assets.
- **Packages-repo commits as part of shipping an Anarchy change.**

## Constraints

- dnf upgrades only to a higher epoch-version-release. A rebuild therefore needs a higher release, and a checksum can't serve as one.
- The publish job strips and re-signs every RPM, so our file's sha256 never matches upstream's. "Upstream changed" has to compare against the upstream checksum recorded when we published.
- dnf5's `repoquery` has no checksum tag. Upstream checksums come from the upstream repo's `primary.xml` (the `pkgid` checksum).
- Today a same-name re-upload races the Pages deploy: images fail with "checksum doesn't match" until the new repodata is live. The workflow says so at its upload step. The prune step also deletes superseded assets before the new repodata is published.
- Builds run in `quay.io/fedora/fedora-bootc:latest`, one fresh container per package, as now.
- Scripts follow the anarchy repo's bash style (`AGENTS.md`).

## Approaches

**What triggers a rebuild:**
- **A. Fingerprint plus a counting release.** Each run fingerprints what a package is built from. A changed fingerprint means a rebuild at release N+1. It is proactive (the Qt move is caught the run after Fedora ships it, before images break) and covers same-version upstream rebuilds. It costs a rebuild whenever a linked library's version moves.
- **B. Rebuild what no longer installs.** A repoclosure check against current Fedora. Fewest rebuilds, but it only reacts after the break, and can't see "same version, new bytes".
- **C. Rebuild everything on a timer.** Simple, wasteful, and broken until the next tick.

**Picked: A, with B as a safety net.** The closure check also feeds broken packages into the build set, and gates publishing.

**Where Anarchy's pins live:**
- In packages, as today: rejected, because every Anarchy change needs a packages commit.
- None, following main: rejected by the user as a gamble.
- **Picked: a pin file in the anarchy repo,** with each app's recipe beside its code, read at the pinned commit.

## Design

### Anarchy side

- **`packaging/pins`** at the monorepo root holds one line per app: `<app> <40-hex commit>`. `#` starts a comment.
  - The apps: albino, anarchy-nvim (folder `nvim`), burrow, collar, den, kit, pelt, rouse, snare, stash and warren, plus the screen-share picker.
  - collar comes out of the packages repo's `wm-hyprland` recipe, which keeps only the Copr republish.
- **Recipes:** each app's recipe moves from `packages/<app>/build.sh` to `<folder>/packaging/build.sh` in anarchy. The builder reads it at the pinned commit, so the recipe always matches the code it builds, and a pin bump carries both.
  - A recipe that needs other folders lists them; burrow, for example, needs `dook`. The builder sparse-checks-out the app's folder plus those.
- **`packaging/pin <app>... | --all`** writes the current `HEAD` commit into `pins`. It refuses an app whose folder has uncommitted changes, so a pin always names code that exists on the remote once pushed.
- **A check in anarchy's CI** verifies that:
  - `pins` parses;
  - every pinned commit is an ancestor of `main`;
  - every pinned commit has the app's `packaging/build.sh`.
- A push to anarchy `main` that changes `packaging/pins` dispatches the packages build, so a bump doesn't wait for the next scheduled run (up to two hours). This uses a token stored as `PACKAGES_DISPATCH_TOKEN`; without it, the schedule still picks the bump up.
- `AGENTS.md` gains a `packaging/` row and a short "shipping an app" note: change the app, run `packaging/pin <app>`, commit, push.

### Recipe contract (both repos)

A recipe is a bash script run in the build container in one of two modes.

**`describe`** prints, without compiling anything:
- the RPM names it produces and their upstream versions;
- its **source identity**:
  - a commit hash;
  - or a tag plus the downloaded tarball's sha256;
  - or, for a republished RPM, the upstream `pkgid` checksums;
- its **linked libraries**: the `-devel` packages it builds against (`qt6-qtbase-devel`, the `hyprland-devel` that collar uses, for example).

It replaces today's `--print-nvr`. Probe and build still share one code path.

**`build`** receives `RELEASE` from the runner and writes RPMs to `/output`.

**Shared helpers** live in `packages/.github/scripts/` and are mounted into every build container. Anarchy's recipes use the same helpers, so the helper names are an interface; changing one is a change to both repos. They cover:
- the latest GitHub release (with a floor: an optional pinned commit or tag that wins until upstream releases something newer);
- fetching a tarball and its sha256;
- the version of a resolved `-devel` package;
- upstream `pkgid`s from a repo's `primary.xml`;
- spec boilerplate.

### Fingerprint and release

- The **fingerprint** is the sha256 over:
  - the recipe file;
  - the helper library version;
  - the source identity;
  - `name-version` (not release) of each linked library, resolved from the current repos.

  Counting library versions but not releases, and never compilers or tools, is what keeps rebuild storms away.
- **Release for built packages:** `<N>.<info>.mink`.
  - N starts at 1 for a new upstream version and goes up by one on every rebuild at the same version, so EVR only ever rises.
  - `<info>` is informational: the pinned commit's snapshot for Anarchy apps (`20261216git31e0a30`), empty otherwise.
  - On migration, N starts one above the leading number of each package's currently published release.
- **Republished packages** (Copr, vendor, `dnf download`) keep upstream's file name. They are re-fetched when the upstream `pkgid` differs from the one recorded.
- **State:** one `manifest.json` records, per package: fingerprint, N, source identity and the asset names. It is committed to the Pages repo in the same commit as the repodata. That makes it exactly what's published, with history in git. A missing manifest means "everything changed".

### Assets

- Asset names gain a short content hash: `<nvr>.<sha8>.rpm`. createrepo records that name, so a new build never overwrites a file the live metadata still points at, and the Pages race goes away.
- Pruning deletes assets that the current manifest doesn't reference and that are older than one day. The metadata that named them has been gone for at least a run.

### A run

1. Read the published `manifest.json`, and `packaging/pins` from anarchy `main`.
2. Run `describe` for every recipe: the packages repo's own, plus each Anarchy app's at its pin. Each runs in a fresh container, as the probe does now.
3. Compute fingerprints and diff them against the manifest. The build set comes with a reason per package:
   - new upstream version;
   - upstream bytes changed;
   - library moved (`qt6-qtbase 6.11.2 → 6.12.1`);
   - recipe changed;
   - pin moved;
   - forced (the existing `force_packages` input stays).
4. Closure-check the published repo against the repos the images build with (Fedora, updates, negativo17 multimedia, Ferret). Anything that no longer installs joins the build set as "no longer installs".
5. Build the matrix as today, with `RELEASE` computed in step 3. The exact-set check stays.
6. Sign, then upload the content-named assets.
7. Build the new repodata and manifest, and closure-check them.
   - A new build that doesn't install is left out, and its previously published entry is kept. The run is marked failed and names it. The rest publish.
8. Commit the repodata and manifest to the Pages repo together.
9. Write a run summary: a table of package, old → new, and reason.
10. If anything was published, dispatch anarchy's `builder.yml`.
    - This needs a fine-grained token with actions:write on `itzNOELdev/anarchy`, stored as `ANARCHY_DISPATCH_TOKEN`. The user creates it; until then the step is skipped with a notice.

### Versions

These five become upstream lookups through the latest-release helper:
- disktree, herdr, try, qtengine: GitHub releases;
- playwright-cli: its release tags.

### The screen-share picker becomes an Anarchy app

hyprland-preview-share-picker becomes a soft fork in the monorepo, like the other apps, because Anarchy plans its own changes to it. The fork:
- is imported at upstream's latest `main`, which includes #33 and #35, the crash fixes the current pin lacks;
- is mirrored untouched as `itzNOELdev/hyprland-preview-share-picker-fork`;
- gets its own folder, recipe and pin.

Its packages-repo folder goes with the other apps' folders in step 3. Renaming it the way den and stash were renamed is a separate change.

### Tests

The resolve logic (fingerprint diff, release numbering, closure reasons, manifest read/write) lives in one Python script with unit tests run in the packages repo's CI. Recipes are exercised by `describe` in every run, and in full whenever they build.

## Order of work

1. **Helpers, contract and manifest** in packages. Convert its own recipes to `describe`/`build`, and adopt fingerprints, counting releases and content-named assets.
2. **Dynamic versions** for the five, and the floor for hyprland-preview-share-picker.
3. **Anarchy side:**
   - import the screen-share picker as a fork;
   - move the twelve recipes into their folders;
   - add `packaging/pins`, `packaging/pin` and the CI check;
   - the packages repo reads them, and its `<app>/` folders and `wm-hyprland`'s collar half go.
4. **Closure gate, run summary and image dispatch.**

Each step leaves the repo publishing correctly on its own.

## Left to the builder

- The exact `describe` output format.
- The helper names.
- The manifest's JSON shape.
- How a recipe lists its extra folders.
- How the closure check is invoked (`dnf repoclosure` in a Fedora container is the obvious choice).
