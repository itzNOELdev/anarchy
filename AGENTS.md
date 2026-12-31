# Repository Layout

The repository holds the desktop and, beside it, the projects Anarchy carries as soft forks, one folder each, Otter-style:

| Path | What it holds |
| --- | --- |
| `anarchy/` | The desktop: commands (`bin/`), configs, the Quickshell shell, themes, icons, the manual and its tests, soft fork of `omacom/omarchy`. It is what `$ANARCHY_PATH` points at |
| `albino/` | The theme maker (Go, Wails), soft fork of `omacom/aether` |
| `backstage/` | The helper behind Backstage (Rust), Anarchy's own: it slows and pauses hidden apps and gives apps cores and limits of their own; its panel is `anarchy/shell/plugins/backstage/` |
| `burrow/` | The screensaver (Rust), soft fork of `omacom/omarchy-screensaver` |
| `collar/` | The Hyprland plugin that draws floating windows' titlebars (C++), soft fork of `omacom/omarchy-hyprland-titlebars` |
| `den/` | The Settings app (C++/Qt), soft fork of `ipkalid/omarchy-settings` |
| `dook/` | Terminal text effects (Rust) that burrow draws with, soft fork of `omacom/ttfx` |
| `jill/` | The helper behind Jill, the assistant (Rust), Anarchy's own: it asks before she changes anything, runs it, undoes it and remembers; her card is `anarchy/shell/plugins/jill/` |
| `kit/` | Tiny mode's background, launcher and status bar (C), soft forks of `omacom/omarchy-tiny-*` |
| `lure/` | The screen-share picker (Rust), soft fork of `WhySoBad/hyprland-preview-share-picker` |
| `mask/` | Face Unlock (Rust), Anarchy's own after `palprateek/omafaze`: the helper that keeps the faces and decides, the scanner that reads the camera, and the PAM module; what is seen of it is in `anarchy/shell/plugins/lock/` and `anarchy/shell/plugins/panels/face/` |
| `moult/` | The Qt platform theme that colors Qt apps and recolors open ones (C++/Qt), soft fork of `kossLAN/qtengine` |
| `pelt/` | The video wallpaper engine (C), soft fork of `omacom/owe` |
| `perk/` | The Hyprland plugin that enlarges the cursor when the mouse is shaken and lets it lean as it moves (C++), Anarchy's own, with its effects adapted from `VirtCode/hypr-dynamic-cursors` |
| `roam/` | The Hyprland plugin that zooms and pans the endless layouts, Atlas and Canvas (C++), Anarchy's own |
| `rouse/` | The native boot splash and disk unlock (C), soft fork of `omacom/omarchy-splashd` |
| `snare/` | Screenshots, annotation and text recognition (C++/Qt), soft fork of `omacom/omasnap` |
| `stash/` | The file manager (C++/Qt), soft fork of `omacom/folio` |
| `trail/` | The manual's app (C++/Qt), Anarchy's own: it shows `anarchy/manual/`, whose `README.md` sets the chapters and their order |
| `warren/` | Remote desktop for Hyprland (Rust), soft fork of `omacom/gliff` |
| `nvim/` | Anarchy's Neovim setup (LazyVim), built into the `anarchy-nvim` RPM |
| `packaging/` | The commit each app is packaged from (`pins`), and the `pin` and `check` commands for it |
| `docs/` | Repository-wide documents: the plans and specs under `docs/superpowers/` and the Omarchy porting inventory |
| `.github/` | CI |

Every path in the rest of this guide is relative to `anarchy/` unless it starts at the repository root. Run the tests from there (`cd anarchy && ./test/all`).

Each forked project's upstream is mirrored, untouched, as `itzNOELdev/<upstream-name>-fork` on GitHub, so its page shows how far Anarchy's copy is behind; the mirrors are never committed to. Changes are made in the project's folder here.

The desktop is tracked differently: this repository is itself a GitHub fork of `omacom/omarchy`, whose root maps to `anarchy/`. Its new commits are ported one by one as "Ported from Omarchy" commits, and once all of them up to a commit have been reviewed, `git merge -s ours <commit>` records them as taken without changing any file, with what was left out listed in the merge message. GitHub's "behind omacom/omarchy" count is then the commits nobody has reviewed yet. Each app's package recipe sits beside its code as `<folder>/packaging/build.sh`, and `ferret-linux/packages` builds the RPM from the commit `packaging/pins` names for that folder.

To ship an app, commit the change, run `packaging/pin <folder>`, then commit `packaging/pins` and push. The image build then finds the app missing and has it built, which rebuilds only apps whose folder changed since the last pin.

An image is only built once everything it takes is published: every app as `packaging/pins` pins it, and the kernel modules for the kernel in Fedora's image. `packaging/ready` lists what is missing; with `--wait`, as CI runs it, it has `ferret-linux/packages` or `ferret-linux/kernel-modules` build that and waits (this needs the secret `PACKAGES_DISPATCH_TOKEN`). Every push to `main` that changes what an image is made from is a release, and so are two runs a day for Fedora's updates: work that isn't ready to reach everyone stays unpushed or on a branch. Releases run one at a time, and of the pushes that wait only the newest is built. Nothing is published until all six images have passed, and nothing is when an edition's layers are the same as before. One runner takes each image from its build to the registry (`.github/workflows/.build.yml`), and a second boots the uploaded SX, tests the desktop session and runs the whole test suite in it. The release tags of all six move together, once all of that, the lints and the packaging checks have passed.

# Task Guides

Deeper instructions for specific kinds of work live in `agents/skills/`. Read the
matching guide before starting:

- [`agents/skills/command-metadata.md`](anarchy/agents/skills/command-metadata.md) - adding or changing commands in `bin/`
- [`agents/skills/mise-tools.md`](anarchy/agents/skills/mise-tools.md) - adding a tool to Anarchy, and what Anarchy still uses mise for
- [`agents/skills/shell-dev.md`](anarchy/agents/skills/shell-dev.md) - editing the Quickshell desktop under `shell/`
- [`agents/skills/icon-font.md`](anarchy/agents/skills/icon-font.md) - adding branded glyphs to `default/fonts/anarchy/anarchy.ttf`
- [`agents/skills/acceptance-tests.md`](anarchy/agents/skills/acceptance-tests.md) - writing or running graphical acceptance tests under `test/acceptance.d/`
- [`agents/skills/motion.md`](anarchy/agents/skills/motion.md) - adding or changing any animation or transition in `shell/`
- [`agents/skills/visual-verification.md`](anarchy/agents/skills/visual-verification.md) - verifying any change with a visual effect in the running UI
- [`agents/skills/audio-tuning.md`](anarchy/agents/skills/audio-tuning.md) - authoring, measuring, and verifying laptop speaker tunings under `default/audio/tunings/`

# Documentation Layout

Three documentation trees, split by genre and audience:

- `agents/skills/` - task procedure ("do this when doing X"), for anyone working on the codebase
- `docs/` - reference on how the system is shaped (file layout, update pipeline, theming, shell architecture), for anyone working on the codebase; skills link here for depth
- `manual/` - end-user documentation for using Anarchy, published; never codebase internals

# Style

- In markdown documents (`plans/`, `docs/`, `manual/`), write full lines — no hard wrapping at 80 columns; break only at structural boundaries like headings and list items
- Two spaces for indentation, no tabs
- Use bash 5 conditionals: use `[[ ]]` for string/file tests and `(( ))` for numeric tests
- In `[[ ]]`, don't quote variables, but do quote string literals when comparing values (e.g., `[[ $branch == "dev" ]]`)
- Prefer `(( ))` over numeric operators inside `[[ ]]` (e.g., `(( count < 50 ))`, not `[[ $count -lt 50 ]]`)
- Prefer a full `if`/`else` conditional for simple two-path control flow; don't rely on `exec` or `exit` in one branch to make following statements unreachable
- For strings/paths with spaces, quote them instead of escaping spaces with `\ ` (e.g., `"$APP_DIR/Disk Usage.desktop"`, not `$APP_DIR/Disk\ Usage.desktop`)
- Shebangs must use `#!/bin/bash` consistently (never `#!/usr/bin/env bash`). A security-sensitive entrypoint may use the exact `#!/bin/bash -p` form only when it must suppress `BASH_ENV` and exported-function startup injection before its first command; that exception must be explained at the boundary and covered by a regression that rejects an ordinary Bash launch with a decoy `-p` argument.

# Command Naming

All commands start with `anarchy-`. Prefixes indicate purpose.

The authoritative list of user-facing command groups lives in `bin/anarchy` in `GROUP_DESCRIPTIONS`. Keep `GROUP_DESCRIPTIONS` updated when adding a new command prefix users are meant to browse to.

A group whose commands are all `# anarchy:hidden=true` gets no entry. That table drives the top-level group listing on its own, so an entry there advertises the group even when every command in it is hidden. `apply-` and `provision-` are deliberately absent for that reason; both still route, and `anarchy <group>` still prints a group header without one.

Common prefixes include:

- `cmd-` - check if commands exist, misc utility commands
- `capture-` - screenshots, screen recordings, and other capture tools
- `hw-` - hardware detection (return exit codes for use in conditionals)
- `refresh-` - copy default config to user's `~/.config/`
- `restart-` - restart a component
- `launch-` - open applications
- `install-` - install optional software
- `setup-` - interactive setup wizards
- `toggle-` - toggle features on/off
- `theme-` - theme management
- `update-` - update components

Do not maintain a second exhaustive prefix list here. Consult
`GROUP_DESCRIPTIONS` when selecting or checking a command group so this
guidance does not drift from the router.

# Runtime Environment

- `$ANARCHY_PATH` is set at the top level by the uwsm session environment and is always available to Anarchy runtime code.
- Commands in `bin/` and Quickshell QML should rely on `$ANARCHY_PATH` / `Quickshell.env("ANARCHY_PATH")`; do not derive fallback paths from `HOME`, `Quickshell.shellDir`, or re-export/default `ANARCHY_PATH` manually.

# Platforms

Anarchy is x86_64 only. It ships in three editions, each also as a `-nvidia` build: six bootc images, all built by `images/Containerfile` straight from Fedora's bootc image. `anarchy-sx` (standard) is complete for everyday use, `anarchy-gx` adds gaming, and `anarchy-dx` adds development, local AI models and virtual machines. Neither fills a hole in SX: something everyone may need goes in SX.

- In `images/build_files/`, `system.sh` (hardware, media, network, shells) and `packages.sh` (the desktop) are in every image; `gx.sh` is GX's, `dx.sh`, `vm.sh` and `ai.sh` are DX's, and `nvidia.sh` is the `-nvidia` builds'. A package goes in one list only.
- An image carries drivers, system services, what the desktop needs, and tools clearly better built in. Anything else optional is an entry in `software.json`.
- `images/system_files/` mirrors that: `shared/`, and a folder each for `gx`, `dx` and `nvidia`. Kernel, memory, network and systemd settings for every image are in `anarchy/etc/` instead. A setting is made in one place, never in a second file that overrules the first.
- `images/build_files/services.sh` is where services are turned on or off, whatever they came with.
- Kernel modules Fedora lacks come from `ferret-linux/kernel-modules`, built for one exact kernel, so the build fails until they exist for the kernel in Fedora's image.

- A single model's quirk in one of Anarchy's own features stays behind `anarchy-hw-match` on its DMI name.
- NVIDIA configuration lives in the `*-nvidia` images' overlay and keeps the guards that leave hybrid laptops on their integrated GPU.

When a package or feature is missing or broken, the default is to get it fixed upstream (Fedora or the maintainer) and leave the gap visible meanwhile, not to paper over it. When asked for a workaround, say so and propose the upstream fix first.

# Privileged Commands

- Follow the "Privilege Escalation" section of `default/agents/skills/anarchy/SKILL.md`. It draws the
  `sudo`/`pkexec` line by whether the caller has a terminal to enter a password in, and the repo's
  own scripts follow it.

# Git

- All work is committed on `main`.
- Commits should be atomic: include only one coherent change or fix, and do not mix unrelated work. Each one is complete on its own and leaves the repo working (tests no worse than before). Many small commits are fine; a commit that does too much is not; commits are neither made for their own sake nor merged to keep the count down.
- History is never rewritten: no amending, rebasing or force-pushing. Fixes are new commits.
- Commit messages should be succinct and describe the change being made.

# Helper Commands

Use these instead of raw shell commands:

- `anarchy-cmd-missing` / `anarchy-cmd-present` - check for commands
- `anarchy-software` - install and remove optional software through the catalog in `default/anarchy/software.json` (Flatpak, Homebrew, mise or an installer, as each entry says); the image's own packages are changed in `images/`, never at runtime
- `anarchy-notification-send` - send desktop notifications; do not call `notify-send` directly
- `anarchy-hw-laptop` - detect a laptop (and similar `hw-*` commands)

Commands installed by Anarchy's default package set are runtime invariants. Invoke them directly; do not add defensive `anarchy-cmd-present` / `anarchy-cmd-missing` checks around them. Use command-presence helpers only for genuinely optional dependencies or code that can run before the default package set is installed.

Exceptions are allowed where the helper itself is being implemented.

# Background Work

- Long-running code (the shell, daemons, watchers) reacts to events instead of polling with a timer. Polling is the last resort, for state with no change signal; [`agents/skills/shell-dev.md`](anarchy/agents/skills/shell-dev.md) lists the event sources and the push-refresh pattern.
- `test/shell.d/shell-idle-spawn-test.sh` fails when an idle shell starts any process, and other tests hold the router, menu guards and theme switch to budgets; see "Performance guards" in [`docs/testing.md`](anarchy/docs/testing.md).

# Menu

- The menu definition lives in `default/anarchy/anarchy-menu.jsonc`;
  [`docs/menu.md`](anarchy/docs/menu.md) covers the schema, guards, and providers.
- Do not add `aliases` to new menu entries. Aliases are reserved for
  established alternate names users already type, kept for compatibility.

# Keybindings

- Default hotkeys follow the planes in [`manual/10-hotkeys.md`](anarchy/manual/10-hotkeys.md#how-hotkeys-are-laid-out). Pick the plane from what the binding does, never move an existing binding to make room for a new one, and use `Alt` only for a variant of the same binding without it. Hold new and changed bindings in review to the same rules.

# Config Structure

- `config/` - default configs copied to `~/.config/`
- `default/themed/*.tpl` - templates with `{{ variable }}` placeholders for theme colors
- `themes/*/colors.toml` - theme color definitions (accent, background, foreground, red/green/yellow/blue/magenta/cyan and bright_* variants)

# Tests

Run focused automated tests for the area you changed;
[`docs/testing.md`](anarchy/docs/testing.md) covers how the suites are shaped. Current
test entry points:

- `./test/all` - aggregate runner for CLI and shell tests; it intentionally does not run graphical acceptance tests
- `./test/cli` - CLI routing, command metadata, theme helpers, and safe dispatch coverage
- `./test/shell` - all Anarchy shell tests under `test/shell.d/`

The tests run on Anarchy only, and always test this checkout: the runners and `base-test.sh` refuse to start anywhere else. On another machine, run them in the Anarchy image or in an Anarchy VM:

- `test/in-image <command>` runs a command inside the Anarchy image with podman, e.g. `test/in-image test/all` or `test/in-image bash test/shell.d/<area>-test.sh`. There is no desktop session there, so the tests that need one skip.
- `test/bootc-vm <image> <out-dir> suites` runs `./test/all` in a booted Anarchy desktop, the tests that need a compositor included. CI runs it on every release and pull request.

Tests must never open windows on, or take focus from, the desktop someone is using. On a desktop session, everything that needs a compositor runs in a hidden nested Hyprland:

- `./test/all`, `./test/shell` and a test file run directly all do this by themselves.
- Run anything else that opens windows, such as a one-off `quickshell -p` or a command you are trying out, with `./test/headless <command>`.
- Never set `ANARCHY_TEST_USE_LIVE_COMPOSITOR=1` outside a disposable VM. If the nested Hyprland does not start, report that instead of running on the live desktop.

How to run them without wasting runs:

- Run the files for what you changed directly: `bash test/shell.d/<area>-test.sh`. A change inside one plugin or command runs that area's files (and `i18n-test.sh` when catalog strings changed), not `./test/shell`.
- Run `./test/shell` or `./test/all` only when the change reaches shared code (`shell/Commons/`, `base-test.sh`, the runners, a widely used `bin/` helper), and then once, at the end.
- Always write the whole output to a log file and read it from there: `bash test/shell.d/<area>-test.sh >/tmp/<area>.log 2>&1`. Never pipe a test run straight through `grep`, `head` or `tail`: what they drop is gone, and getting it back costs a whole run. `./test/shell` keeps every file's log and prints the directory at the end; read a failure from its log.
- Run a test again only after changing something it covers. Never rerun to see output, to confirm a pass, or in the hope that a failure goes away.
- For a failure in a file you did not touch, run that one file once on the base branch (in a worktree, or with `git stash`). If it fails there too, it was already broken: report it and leave it out of this change.
- Compositor tests share the machine's CPU, GPU and session bus with the desktop, so a busy one can fail a timing budget or `shell-idle-spawn-test.sh`. One that fails in a full run and passes alone is session noise: say so; do not loop on it.

When to add a test. A test earns its place only by catching a regression nothing else would; every one costs a maintainer to read and everyone a slower suite. Before writing one, name the breakage it would catch. If the answer is "someone edits the line I just added", don't write it.

- No test for a small declarative change: a menu row, a config value, a package-list entry, a string, a rename. Those need no test of their own, and certainly not a new file.
- Don't restate the implementation: grepping the source or config for the string you just added, asserting a value equals itself, or re-reading the file you edited to confirm the edit is there.
- A test must fail without your change. Revert the fix, or reason it through, and check that the test goes red for the reason the change exists. One that stays green guards nothing.
- Don't test your own stub. If a fake binary or fixture the test writes provides the behaviour under test, nothing real is tested.
- No change-detectors: snapshots of large output, file lists, or exact counts that break whenever someone adds an unrelated entry.
- Extend the area's existing test file (`git grep` the command or function under `test/`) rather than adding a new `*-test.sh`, and follow its style.
- Keep tests in proportion to the change. A few lines of change rarely justify more than a few lines of test, and usually none.
- Do test real logic: parsing, routing, a guard on hardware without the feature, the edge case a fix handles. A bug fix with logic in it gets the one test that fails on the base branch and passes with the fix.

New Anarchy shell tests should live in `test/shell.d/*-test.sh` so `./test/shell` picks them up automatically. Source `test/shell.d/base-test.sh` for shared root-path discovery, assertions, and Node test helpers.

The graphical acceptance suite runs in a disposable VM, not in the active
development session; see [`agents/skills/acceptance-tests.md`](anarchy/agents/skills/acceptance-tests.md).

Visual changes must be verified in the running UI in addition to automated
tests; follow [`agents/skills/visual-verification.md`](anarchy/agents/skills/visual-verification.md).

# Refresh Pattern

To copy a default config to user config with automatic backup:

```bash
anarchy-refresh-config hypr/hyprland.lua
```

This copies `$ANARCHY_PATH/config/hypr/hyprland.lua` to `~/.config/hypr/hyprland.lua`. The argument must be a plain relative path: an absolute path or any `..` segment is rejected before anything is copied. That check is lexical, so a symlink under `~/.config` is still followed and its target rewritten — which is what keeps symlink-managed dotfiles working.
