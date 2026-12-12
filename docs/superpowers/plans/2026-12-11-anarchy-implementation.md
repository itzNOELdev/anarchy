# Anarchy Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn this Omarchy checkout into the eight Anarchy bootc images (`anarchy`, `-gx`, `-dx`, `-vx`, each also as `-nvidia`), built on Mink OS in Norix's style, booting straight into the Omarchy desktop under the Anarchy name.

**Architecture:** First strip what Anarchy does not ship and rename everything to Anarchy, keeping the repo working at every commit. Then a Norix-style `Containerfile` installs the desktop read-only under `/usr/share/anarchy` on top of Mink, with per-flavour package steps and a build-time NVIDIA overlay for the `*-nvidia` images. Finally the session, configuration layering, theme handling, default apps, software installs and the updater are reworked for an image-based system, and a signed release pipeline publishes verified images.

**Layout:** Since commit 5ecbf1b82 the repository is a monorepo like Otter's. Desktop paths in this plan (`bin/`, `default/`, `config/`, `shell/`, `test/`, `manual/`, the reference `docs/`) live under `anarchy/`; the image recipe lives under `images/`; the soft-forked Omarchy projects (`burrow/`, `collar/`, `dook/`, `kit/`, `pelt/`, `snare/`, `warren/`) sit in their own top-level folders; `docs/superpowers/` and `docs/porting/` stay at the root.

**Tech stack:** Podman, Fedora bootc, DNF5, Ferret RPM repos, greetd, UWSM, Hyprland (Lua config), Quickshell (QML), Plymouth, dracut, Bash, zsh, GitHub Actions, cosign, chunkah, bootc-image-builder, QEMU.

**Spec:** [Anarchy design specification](../specs/2026-12-11-anarchy-design.md). Reference checkouts in `~/Projects`: `mink-os`, `norix-os`, `packages`, `ferret-linux.github.io`.

## Global constraints

- Work on `main`. One commit per coherent change, each leaving the repo working; never amend, rebase or force-push. Every task below lists its commits.
- Eight images: `anarchy`, `anarchy-gx`, `anarchy-dx`, `anarchy-vx` and the `-nvidia` build of each, each on `ghcr.io/ferret-linux/mink-os<same suffix>`; no `mx`. `linux/amd64` only, published to `ghcr.io/${{ github.repository_owner }}/<image>`.
- No NVIDIA packages, kernel arguments or initramfs changes in Anarchy; only the overlay in Task 11.
- Build repos: Fedora, `ferret-pkgs`, negativo17 multimedia. Missing packages are added to `ferret-linux/packages`, never as a COPR in Anarchy's Containerfile.
- No `/etc/skel` dotfiles and no first-login config copying.
- Bash: `#!/bin/bash`, `set -euo pipefail`, and AGENTS.md style, even where Norix differs.
- Package scripts: named arrays, one `dnf5 install -y --setopt=install_weak_deps=False` per script.
- Logs go to files in the session scratchpad (`$SCRATCH` below), never into the repo.
- Tests: follow AGENTS.md. Run the area's test files with output to a log file; run `./test/all` only after shared changes and at the end of a phase; never rerun to "see" output.

## Review focus

| Failure mode | Expected behaviour | Pinned by |
| --- | --- | --- |
| A user already has `~/.config/hypr/hyprland.lua` or symlinked dotfiles | Used as is; the image never writes over or beside them | Task 8 `test_user_entry_wins`, `test_dangling_symlink_respected` |
| A brand-new account logs in | Full desktop and default theme; nothing Anarchy-owned created in `~/.config` | Task 7 `test_fresh_home_untouched` |
| An image update changes a default or a built-in theme | Users without an override get the new value; overrides and chosen theme stay; rollback shows the old image's rendering | Task 8 `test_override_survives_upgrade`, Task 10 `test_theme_follows_deployment` |
| A hybrid laptop on `anarchy-nvidia` | Browser video works: VA-API and GLX variables stay unset when the iGPU drives the display | Task 11 `test_hybrid_leaves_libva_unset` |
| `anarchy update` where the image stages but Flatpak fails | Both outcomes shown, exit status non-zero, staged image kept and reboot offered | Task 14 `test_partial_failure_reports_both` |

---

## File structure

| Path | Responsibility |
| --- | --- |
| `images/Containerfile` | The one recipe for all eight images |
| `images/build_files/packages.sh` | RPMs Anarchy adds to every flavour |
| `images/build_files/gx-setup.sh` | RPMs only the gx images add (Steam) |
| `images/build_files/install-desktop.sh` | Installs the desktop source into its system paths (the map in `anarchy/docs/file-layout.md`, minus `/etc/skel`) |
| `images/build_files/initramfs.sh` | Norix's initramfs rebuild, for the Plymouth theme |
| `images/system_files/shared/` | Overlay for every image: session entry, greetd config, units, presets, vendor configs needing a fixed path |
| `images/system_files/nvidia/` | Overlay for the `*-nvidia` images only |
| `.github/workflows/builder.yml`, `.build.yml`, `.rechunk.yml`, `.push.yml`, `.verify.yml`, `.promote.yml` | Build and release pipeline |
| `cosign.pub`, `.github/renovate.json5` | Signing key, dependency pins |
| `anarchy/` (`bin/`, `default/`, `shell/`, `themes/`, `config/`, `icons/`, `applications/`, `etc/`) | Desktop source |
| `burrow/`, `collar/`, `dook/`, `kit/`, `pelt/`, `snare/`, `warren/` | Soft-forked Omarchy projects, built into RPMs by `ferret-linux/packages` |
| `images/test/image`, `images/test/image.d/` | Checks run against a built image with `podman run` |
| `anarchy/test/bootc-vm`, `anarchy/test/bootc-vm.d/` | Boots an image in QEMU and runs checks in a real session (grown from `anarchy/test/ci-vm`) |
| `docs/porting/inventory.md`, `configuration.md`, `software-routes.md` | Evidence and per-app decisions from Task 1 |

---

## Phase A — Groundwork

### Task 1: Inventory

**Files:**
- Create: `docs/porting/inventory.md`, `docs/porting/configuration.md`, `docs/porting/software-routes.md`

**Interfaces:**
- Produces: the RPM list for Task 6 and the build list for Task 5 (`inventory.md`); the mechanism per config surface for Tasks 8, 9 and 12 (`configuration.md`); the route per Install/Remove option for Task 13 (`software-routes.md`).

- [ ] **Step 1: Bases.** For `mink-os` and `mink-os-nvidia`: `skopeo inspect --format '{{.Digest}}' docker://ghcr.io/ferret-linux/<image>:latest`, then in `podman run --rm <image>@<digest>`: `rpm -qa --qf '%{NAME}\n' | sort`, `/usr/lib/os-release`, enabled system and global user units, `/etc/skel` contents, `plymouth-set-default-theme`, and `modprobe -c | grep nvidia_drm` (NVIDIA image). Record the Fedora version, both package lists and their difference.
- [ ] **Step 2: Runtime packages.** For every package in `install/omarchy-base.packages` and `install/omarchy-x86_64-only.packages`, record one disposition: `in-mink`, `fedora:<name>`, `ferret-pkgs:<name>`, `needs-ferret-build`, or `drop: <reason>` (bundled apps, Arch tooling). Query with `dnf5 repoquery --available` inside the base with `ferret-pkgs` and negativo17 enabled. For Hyprland and its tools, Quickshell, UWSM and the portals, record versions and check them: Hyprland must load a `.lua` config (`Hyprland --config x.lua`), Quickshell must provide every module `git grep -h '^import Q' shell | sort -u` lists.
- [ ] **Step 3: Default apps.** Package, desktop ID, binary and config lookup paths for Ghostty, Helium DRM, Flea and Neovim. Flea and `anarchy-nvim` go on the build list if missing.
- [ ] **Step 4: Commit.** `git add docs/porting/inventory.md && git commit -m "Inventory Mink bases and Omarchy runtime packages"`
- [ ] **Step 5: Config surfaces and home writes.** List every place that writes to home (`git grep -nE '\$HOME|~/|XDG_(CONFIG|STATE|DATA|CACHE)_HOME' bin default shell config install/user` plus `/etc/skel` entries in `docs/file-layout.md`) with writer, moment (install, first login, user action, app use) and disposition. For each `config/` entry and each `etc/` file, record the reader, its lookup path and the spec's mechanism (native include, launcher option, link-when-absent, sync step), or "system file, installed as is" for `etc/`.
- [ ] **Step 6: Commit.** `git commit -m "Record config surfaces and home writes for the image port"`
- [ ] **Step 7: Software routes.** For every `bin/omarchy-install-*` and `bin/omarchy-remove-*` (including the AI ones), record the target and its route: Flatpak app ID, Mise tool, Brew formula, official installer URL, Otter, or "no route" with the reason. Check terminal options (Alacritty, Kitty, Foot) specifically.
- [ ] **Step 8: Commit.** `git commit -m "Map Install and Remove options to Flatpak, Mise, Brew and installers"`

**Exit check:** every base package, home write, config surface and Install option has a recorded decision.

---

## Phase B — Cleanup

### Task 2: Remove what Anarchy does not ship

Each group is one commit. In each group: delete the listed files; `git grep` the deleted names across `bin default shell config etc test .github`; fix or delete each caller (a caller that only serves the deleted thing goes too, with its tests); update `GROUP_DESCRIPTIONS` in `bin/omarchy`, `default/omarchy/omarchy-menu.jsonc`, Hyprland bindings and i18n entries for removed actions; run the touched areas' test files and `i18n-test.sh` to logs; commit.

Kept on purpose until their replacement exists: `omarchy-pkg-*`, `omarchy-install-*`, `omarchy-remove-*` (Task 13), the pacman steps of `omarchy-update` and `default/pacman` (Task 14), and the splash sources `etc/initcpio/install/omarchy-splash`, `etc/initcpio/hooks/omarchy-splash`, `default/splash/plymouth` (Task 17).

- [ ] **Step 1: Baseline.** `./test/all >"$SCRATCH/baseline.log" 2>&1`; note the failing files. They are not caused by this work.
- [ ] **Step 2: Group A — project tooling.** Delete `plans/`, `.greptile`, `.github/workflows/i18n-sync.yml`, `manual/<lang>/` for all 49 languages. Commit: `"Remove Omarchy project tooling and translated manuals"`.
- [ ] **Step 3: Group B — installer.** Delete `install/`, `bin/omarchy-reinstall*`, `omarchy-provision-*`, `omarchy-system-factory-reset*`, `omarchy-apply-system`, `omarchy-apply-hardware` (installer entry points; the other `apply-*` commands are runtime settings and stay), `oligarchy-tests/`, `.oligarchyrc`, `.github/workflows/ci-qemu-image.yml`, the Omarchy-VM job in `.github/workflows/test.yml` (keep its actions-lock job; Task 7 adds the bootc VM job), `agents/skills/install-scripts.md`, `agents/skills/oligarchy-tests.md`, `manual/04-*`, `05-*`, `06-*`. Commit: `"Remove the Arch installer and first-boot provisioning"`.
- [ ] **Step 4: Group C — migrations.** Delete `migrations/`, `bin/omarchy-migrate`, `omarchy-migrate-notify`, `omarchy-dev-add-migration`, `default/systemd/user/omarchy-migrate-notify.service`, `agents/skills/migrations.md`; remove the `omarchy-migrate` call from `omarchy-update`. Commit: `"Remove the migration system"`.
- [ ] **Step 5: Group D — boot, kernel, snapshots, hibernation.** Delete `omarchy-boot-*`, `omarchy-kernel`, `omarchy-snapshot`, `omarchy-refresh-limine`, `omarchy-update-boot`, `omarchy-hibernation-*`, `omarchy-security-secure-boot`, `omarchy-setup-security-secure-boot-resume`, `omarchy-lifecycle-dispatch`, `default/boot/`, `default/limine/`, `default/snapper/`, `default/initcpio/`, `etc/initcpio/install/omarchy-kms`, `etc/initcpio/install/omarchy-slim-hwdb`, `etc/mkinitcpio.conf.d/`, `etc/limine-entry-tool.d/`, `etc/tmpfiles.d/linux-modules-cleanup.conf`, `etc/systemd/system/snapper-cleanup.service.d`, `default/systemd/system/omarchy-boot-confirm.service`, `omarchy-boot-sync.service`, `docs/boot.md`, `docs/secure-boot.md`, `docs/lifecycle-dispatch.md`, `manual/48-*`; remove the snapshot and boot calls from `omarchy-update`. Commit: `"Remove bootloader, snapshot and hibernation management"`.
- [ ] **Step 6: Group E — non-x86 hardware.** Delete `omarchy-hw-aarch64*`, `omarchy-hw-apple-silicon`, `omarchy-hw-n1x`, `omarchy-apply-n1x-gpu-memory`, `omarchy-update-apple-graphics`, `omarchy-update-qualcomm-device-trees`, `omarchy-update-legacy-mac-check`, `default/alsa/ucm2/MediaTek/`, ARM tunings in `default/audio/tunings/` (by each tuning's machine match), `default/systemd/system-sleep/omarchy-qualcomm-hibernate-recover`, `yoga-slim7x-lid-wake`, `default/udev/qualcomm-hexagon-npu.rules`, `raspberry-pi-4-ddc.rules`, `agents/skills/snapdragon-power-tuning.md`, the `/usr/share/omarchy-platform` readers' docs; simplify `omarchy-hw-platform` callers to x86; rewrite the "Platforms" section of `AGENTS.md` to "x86_64 only, images built from Mink". Commit: `"Drop non-x86 platforms"`.
- [ ] **Step 7: Group F — host config clashing with Fedora or Mink.** Delete `etc/systemd/system/ufw.service`, `etc/nsswitch.conf`, `etc/docker/daemon.json` and their references. Commit: `"Drop host config that Fedora and Mink own"`.
- [ ] **Step 8: Group G — bundled apps and web apps.** Delete the web-app `.desktop` files and `applications/icons/`, `omarchy-webapp-*`, `omarchy-launch-webapp`, `omarchy-launch-or-focus-webapp`, `omarchy-install-preinstalls`, `omarchy-remove-preinstalls`, launchers, bindings, menu entries and `launcher.hides` lines for Omacut, Monologue, Hype, Signed, Folio, Plain, Omawrite, Omacalc, Omaview and the third-party preinstalls (LibreOffice, Obsidian, Pinta, Spotify, Signal, 1Password and the rest of the preinstall list). Keep every terminal, editor and app config Install offers. Commit: `"Remove bundled apps and web apps"`.
- [ ] **Step 9: Group H — games and Windows VM.** Delete `default/games/`, `omarchy-games-*`, `omarchy-windows-vm`, `applications/Game Vibes.desktop` and their menu entries and bindings. Commit: `"Remove Game Vibes, retro games and the Windows VM"`.
- [ ] **Step 10: Phase check.** `./test/all >"$SCRATCH/cleanup.log" 2>&1`: no failures beyond the baseline. `git grep -nE 'limine|snapper|mkinitcpio|migrations/|aarch64' -- bin default shell config etc` lists only kept items named above. If something needs fixing, it is its own commit.

---

## Phase C — Identity

### Task 3: Rename Omarchy to Anarchy

**Interfaces:**
- Produces, used by every later task: router `bin/anarchy`, commands `bin/anarchy-<group>-<name>`, metadata `# anarchy:...`, `ANARCHY_PATH=/usr/share/anarchy` and other `ANARCHY_*` variables, user dirs `~/.config/anarchy`, `~/.local/state/anarchy`, `~/.cache/anarchy`, Hyprland module `default.hypr.anarchy`, menu `default/anarchy/anarchy-menu.jsonc`, Quickshell IPC target `anarchy`, units `anarchy-*`, splash and greeter paths under `default/splash/` with `anarchy` names.

Kept unchanged: `LICENSE`, copyright lines, links to `omacom/omarchy` issues and commits in comments, upstream application IDs, a credit to Omarchy in `README.md`.

Do each step with a script in the scratchpad (`git mv` for paths, `sed` for contents, longest names first), so a gap found in review is fixed by rerunning on a clean tree before committing. After each step run `./test/all` once to a log: no failures beyond the baseline.

- [ ] **Step 1: Commands.** `bin/omarchy*` → `bin/anarchy*`, every caller, metadata comments, `GROUP_DESCRIPTIONS`, completions, menu `command` fields, sudoers and polkit files naming commands. Commit: `"Rename the omarchy commands to anarchy"`.
- [ ] **Step 2: Paths and environment.** `OMARCHY_*` → `ANARCHY_*`, `/usr/share/omarchy` → `/usr/share/anarchy`, user dirs above, `/run/omarchy-*` and `/var/lib/omarchy`. Commit: `"Rename Omarchy paths and environment variables"`.
- [ ] **Step 3: Internal names.** Lua modules and `default/omarchy/`, menu file, Quickshell IPC target and QML identifiers, systemd units, desktop file IDs Anarchy owns, Plymouth theme and splash file names. Commit: `"Rename Omarchy modules, units and IPC names"`.
- [ ] **Step 4: Visible text.** "Omarchy" in i18n values (all languages), menus, notifications, about screen, greeter, `README.md` title. Commit: `"Show Anarchy instead of Omarchy in the interface"`.
- [ ] **Step 5: Docs and guides.** `AGENTS.md`, `agents/skills/`, `default/agents/skills/` (renamed to `anarchy*`), `docs/`, English `manual/` pages. Add the working rules from the spec to the "Git" section of `AGENTS.md`. Commit: `"Rename Omarchy in docs, guides and agent skills"`.
- [ ] **Step 6: Audit.** `git grep -niI omarchy` lists only the kept items. A fix is its own commit.

### Task 4: Anarchy artwork

**Files:** `logo.svg`, `logo.txt`, `icon.png`, `icon.txt`, `default/plymouth/*.png`, greeter and splash artwork in `default/splash/ui/`, default wallpapers in `themes/*/backgrounds/`, about and screensaver text art.

Artwork comes from the project owner. Until it arrives, use plain placeholders that make the swap a file replacement.

- [ ] **Step 1: Placeholders or final art** in every slot above, keeping file names and sizes the code expects (`git grep` each file name for its readers).
- [ ] **Step 2: Visual check** of the about screen, greeter preview and Plymouth preview (`plymouthd --debug` in a VM or `plymouth-x11` if available) per `agents/skills/visual-verification.md`.
- [ ] **Step 3: Commit** per artwork set: `"Add Anarchy logo and icons"`, `"Add Anarchy boot and login artwork"`, `"Add Anarchy wallpapers"`.

---

## Phase D — The image

### Task 5: Missing packages in ferret-linux/packages

Work happens in `~/Projects/packages`, following that repo's own conventions and workflow.

- [ ] **Step 1:** For each `needs-ferret-build` entry in `inventory.md`, add `<name>/build.sh` modelled on `helium-drm/build.sh` (repackaging a trusted upstream build, or building from source), one commit per package there. The soft-forked projects (including `stash`, `albino`, `den` and `rouse`) build from their folders in this repository at a pinned commit, the way `zutils-rs` builds from the Otter monorepo; the RPM-only tools (`usage`, `playwright-cli`, `disktree`, `try`, `ssh-tpm-agent`) build from their upstream releases.
- [ ] **Step 2:** Add `anarchy-nvim/build.sh`: Anarchy's LazyVim config, `lazy-lock.json` and pre-fetched plugins under `/usr/share/anarchy-nvim`, loaded by Neovim only when the user has no `~/.config/nvim/init.lua` (a `sysinit.vim` or site `runtimepath` entry); works offline with an empty `~/.cache`.
- [ ] **Step 3:** Confirm each package resolves: `dnf5 repoquery --repo=ferret-pkgs <name>` in the Mink base.

**Exit check:** every package on the build list installs from `ferret-pkgs`.

### Task 6: Build the eight images

**Files:**
- Create: `Containerfile`, `build_files/packages.sh`, `build_files/gx-setup.sh`, `build_files/install-desktop.sh`, `build_files/initramfs.sh`, `system_files/shared/`, `.github/workflows/builder.yml`, `.github/workflows/.build.yml`, `test/image`, `test/image.d/contents-test.sh`

**Interfaces:**
- Produces: `podman build -f images/Containerfile --build-arg BASE_IMAGE=<ref>@<digest> --build-arg BASE_NAME=<ref> --build-arg BASE_DIGEST=<digest> --build-arg ANARCHY_IMAGE_NAME=<anarchy[-gx|-dx|-vx][-nvidia]> --build-arg SOURCE_SHA=<sha> -t localhost/<image>:dev .`; `/usr/share/anarchy/build-id` containing `<SOURCE_SHA> <UTC build time>`; `/usr/bin/anarchy`; `images/test/image <image-ref>` runs every `images/test/image.d/*-test.sh` with `IMAGE` set.

Containerfile order (Norix's):
1. `FROM scratch AS ctx`: `build_files`, `system_files`, and the desktop source directories under `/src`.
2. `FROM ${BASE_IMAGE}`; `ARG IMAGE_NAME SOURCE_SHA`; `NAME="Anarchy"`, `PRETTY_NAME="Anarchy Linux"` in `/usr/lib/os-release`.
3. `rm -rf /opt && mkdir -p /opt`; add and enable `ferret-pkgs` and negativo17 multimedia as Norix does.
4. `packages.sh`, then `gx-setup.sh` under `case "${IMAGE_NAME}" in *-gx|*-gx-*)`, then `install-desktop.sh`, each with Norix's cache and tmpfs mounts.
5. `dnf versionlock add $(rpm -qa --qf '%{NAME}\n')`.
6. Services and presets (greetd and the rest from Task 7).
7. Overlay `cp -a /ctx/system_files/shared/. /`, then the `*-nvidia` case (Task 11).
8. `/opt` relocation and directory fixes, repo cleanup, unwanted `.desktop` removal (from `inventory.md`).
9. `plymouth-set-default-theme anarchy`, then `initramfs.sh`.
10. `/var`, `/boot` and `/usr/etc` cleanup; `bootc container lint`.

- [ ] **Step 1: Write the failing image test** `test/image.d/contents-test.sh`:

```bash
test_os_release_names_anarchy()    # NAME="Anarchy" in /usr/lib/os-release
test_desktop_installed()           # /usr/share/anarchy/bin/anarchy, default/hypr/anarchy.lua, shell/shell.qml exist
test_router_runs()                 # anarchy --help exits 0
test_build_id_matches_source()     # build-id starts with $SOURCE_SHA
test_core_rpms_present()           # rpm -q hyprland quickshell uwsm greetd ghostty helium-drm
test_skel_unchanged_from_base()    # /etc/skel lists the same files as BASE_IMAGE's
test_no_build_repos_left()         # no ferret-pkgs or fedora-multimedia repo files
test_plymouth_theme_is_anarchy()   # plymouth-set-default-theme prints anarchy
test_no_arch_tooling()             # no pacman, mkinitcpio, limine, snapper binaries or configs under /usr/share/anarchy
test_steam_only_in_gx()            # rpm -q steam succeeds exactly when IMAGE_NAME matches *-gx|*-gx-*
test_flavour_base_kept()           # every RPM of BASE_IMAGE is still installed
```

- [ ] **Step 2: Run `test/image localhost/anarchy:dev`.** Expected: FAIL, no image.
- [ ] **Step 3: Implement** the Containerfile and build scripts. `install-desktop.sh` follows the repo-to-system map in `docs/file-layout.md`: `bin/`, `default/`, `shell/`, `themes/`, `icons/`, `config/` (as examples) into `/usr/share/anarchy`; units into `/usr/lib/systemd`; environment, fontconfig, MIME and polkit files into their `/usr` paths; `etc/` files Task 1 marked "system file" into `/etc`; nothing into `/etc/skel`. It installs the `/usr/bin/anarchy` launcher and writes `build-id`.
- [ ] **Step 4: Build `anarchy`, `anarchy-nvidia` and `anarchy-gx`** with the digests from `inventory.md` (resolve the gx base the same way) and run `test/image` on each. Expected: PASS. The other five differ from these only by base; CI builds them.
- [ ] **Step 5: Commit.** `"Build the Anarchy images on Mink OS"` (Containerfile, build scripts, image tests).
- [ ] **Step 6: CI.** `builder.yml` and `.build.yml` from Norix with an eight-row matrix (Norix's rows minus the two `mx` ones, renamed); resolve each base to a digest with `skopeo inspect` before building; labels `org.opencontainers.image.revision`, `org.opencontainers.image.base.digest`, `containers.bootc=1`; run `test/image` after the build; pull requests stop there. Commit: `"Build and test all eight images in CI"`.

**Exit check:** the three local images build, lint and pass `test/image`, and all eight do in a pull-request run.

---

## Phase E — The desktop on the image

### Task 7: Boot to the desktop

**Files:**
- Create: `system_files/shared/usr/share/wayland-sessions/anarchy.desktop`, `system_files/shared/etc/greetd/config.toml`, `system_files/shared/usr/libexec/anarchy/start-hyprland`, `test/bootc-vm` (from `test/ci-vm` with `git mv`), `test/bootc-vm.d/session-test.sh`
- Modify: `default/uwsm/env.d/10-anarchy`, `default/splash/greeter` and login-session scripts, `etc/pam.d/greetd-greeter`, `etc/pam.d/anarchy-login`, `build_files/packages.sh`, `Containerfile` service step, `.github/workflows/test.yml` (bootc VM job)

**Interfaces:**
- Consumes: Task 6's image.
- Produces: `test/bootc-vm <image-ref> <out_dir> [test files]`: builds a qcow2 with `quay.io/centos-bootc/bootc-image-builder --type qcow2`, boots it with OVMF in QEMU (keeping `ci-vm`'s QEMU, SSH and log collection), creates users `fresh` and `seasoned`, logs in through greetd and runs `test/bootc-vm.d/*-test.sh` inside. `start-hyprland` (its config choice is completed in Task 8).

- [ ] **Step 1: Write the failing VM checks** in `test/bootc-vm.d/session-test.sh`:

```bash
test_greeter_shows()                  # greetd active, the Anarchy greeter on screen
test_login_starts_one_shell()         # exactly one quickshell for the user
test_session_env()                    # ANARCHY_PATH=/usr/share/anarchy, WAYLAND_DISPLAY, XDG_CURRENT_DESKTOP=Hyprland in systemctl --user show-environment
test_fresh_home_untouched()           # after login and logout, nothing Anarchy-owned new under ~fresh/.config
test_portals_answer()                 # FileChooser and ScreenCast portal interfaces present on the session bus
test_keyring_unlocked()               # secret-tool store and lookup round-trip without a prompt
test_capture_and_clipboard()          # screenshot binding saves and copies a PNG; cliphist lists it; recording starts and stops
test_lock_and_unlock()                # lock binding locks; password unlocks
test_relogin()                        # logout and login: one shell, no failed user units
test_no_selinux_denials()             # ausearch -m avc -ts boot is empty
```

- [ ] **Step 2: Run `test/bootc-vm localhost/anarchy:dev "$SCRATCH/vm" session`.** Expected: FAIL at the greeter.
- [ ] **Step 3: Implement.** `anarchy.desktop` runs `uwsm start -e -D Hyprland /usr/libexec/anarchy/start-hyprland`; greetd runs the greeter from `default/splash`; `packages.sh` adds the session packages from `inventory.md` plus `oo7-daemon`, `oo7-portal`, `pam_oo7`, `gcr`, `xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gtk`; the Containerfile enables `greetd` and `systemctl --global enable gcr-ssh-agent.socket`; fix SELinux denials with labels or unit settings, never by disabling SELinux.
- [ ] **Step 4: Rebuild, rerun.** Expected: PASS.
- [ ] **Step 5: Commit** in two: `"Add the bootc VM test runner"` (runner, `test.yml` job) and `"Start the Anarchy session from greetd on the image"` (session, greeter, packages, services, checks).
- [ ] **Step 6: Keyring without a password.** Turn on autologin in the VM and check `test_keyring_unlocked`. If oo7 prompts, add gnome-keyring for passwordless logins only and port Omarchy's default-keyring setup to it; record the result in `configuration.md`. Commit if anything changed: `"Unlock the keyring on passwordless logins"`.
- [ ] **Step 7: Visual check** per `agents/skills/visual-verification.md`: Plymouth, greeter, bar, launcher, menus, notifications, lock. Screenshots in the run's `out_dir`.

**Exit check:** a fresh user logs in on a freshly booted VM, the desktop works, and their home has no Anarchy files afterwards.

### Task 7.5: Candidate image workflows

- [x] **Step 1:** Extend `builder.yml` and `.build.yml` so an explicit manual run on `main` can supply checked image archives for the eight variants. PRs and branch pushes build and test the images.
- [x] **Step 2:** Port Norix's `.rechunk.yml`, `.push.yml` and `.verify.yml`. Verify archive checksums between runners, rechunk with chunkah, push only `:candidate`, sign the digest returned by the push using cosign's legacy tag mode, and verify, pull and test that digest. Use Anarchy's existing public key and `SIGNING_SECRET` for hosted signing.
- [x] **Step 3:** Check the workflows and action lock locally. Use a loopback registry and a disposable signing key to publish and verify two Anarchy builds, then boot image A in QEMU, switch to image B and reboot. Keep hosted publishing and promotion for Task 16.

**Exit check:** the workflows pass local validation, and a guest boots both signed, rechunked builds across `bootc switch`.

### Task 8: Image defaults with user settings on top

**Files:**
- Create: `default/hypr/hyprland.lua` (image entry point)
- Modify: `config/hypr/hyprland.lua` (now the example users copy), `default/hypr/bootstrap.lua`, `default/hypr/paths.lua`, `system_files/shared/usr/libexec/anarchy/start-hyprland`, every `config/` surface per `configuration.md`, `bin/anarchy-refresh-*`, menu entries, the existing Hyprland config tests (`git grep -l bootstrap.lua test`)

**Interfaces:**
- Produces: `start-hyprland` execs `Hyprland --config "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua"` when that path exists (file or link, even dangling, so errors show instead of being bypassed), else `Hyprland --config /usr/share/anarchy/default/hypr/hyprland.lua`. The image entry point loads optional `hypr.early`, then `default.hypr.anarchy`, then optional `hypr.monitors`, `hypr.input`, `hypr.bindings`, `hypr.looknfeel`, `hypr.autostart` via `require_optional.module`, then `default.hypr.toggles`. `anarchy-config-edit <surface>` and `anarchy-config-reset <surface>` replace the `refresh-*` commands.

- [ ] **Step 1: Write the failing tests** (stub `hl` table, as the existing Hyprland Lua tests do):

```bash
test_entry_loads_with_empty_home()
test_user_module_overrides_default()      # hypr/looknfeel.lua sets gaps_in=0: effective value 0
test_early_switch_disables_bindings()     # hypr/early.lua sets anarchy_default_bindings=false
test_user_entry_wins()                    # start-hyprland chooses the user's hyprland.lua
test_dangling_symlink_respected()         # dangling user hyprland.lua: chosen, Hyprland reports it; nothing written
test_broken_user_module_surfaces()        # syntax error in hypr/input.lua is reported, not swallowed
test_nondefault_xdg_config_home()         # XDG_CONFIG_HOME=/tmp/x: user modules read from there
test_reset_backs_up()                     # anarchy-config-reset hypr/looknfeel moves the file to looknfeel.lua.bak.<timestamp>
```

- [ ] **Step 2: Run, expect FAIL. Step 3: Implement** the entry point, `start-hyprland`, the `bootstrap.lua` and `paths.lua` changes, and `anarchy-config-edit`/`-reset`. **Step 4: Run, expect PASS.** Commit: `"Load the image's Hyprland config with user modules on top"`.
- [ ] **Step 5: Each other `config/` surface** (Ghostty, Alacritty, Kitty, Foot, btop, git, lazygit, tmux, starship, fcitx5, wireplumber, portals, `anarchy/shell.json` defaults, hooks and the rest in `configuration.md`): apply its recorded mechanism, add a test where there is logic (a link-when-absent helper, a merge), and commit each surface or small group of related surfaces on its own, e.g. `"Give Ghostty the image's config through its launcher"`.
- [ ] **Step 6: Remove home seeding.** Delete what `configuration.md` marks `replace: vendor default` (seeding helpers, `refresh-*` commands replaced in Step 3, `reinstall-configs` leftovers), and switch menu "Refresh" entries to Edit and Reset. Commit: `"Stop copying default configs into home"`.
- [ ] **Step 7: VM check** `test/bootc-vm.d/config-test.sh`: `test_vendor_change_reaches_fresh_user` and `test_override_survives_upgrade` (image B changes a default gap; `bootc switch` and reboot; `fresh` gets it, `seasoned` keeps its override). Commit with the checks: `"Check config layering across image upgrades"`.

### Task 9: Interactive shell for zsh and bash

**Files:**
- Create: `default/shell/common/` (aliases, functions, environment valid in both shells), `default/zsh/rc`, `default/zsh/completions/_anarchy`, `system_files/shared/etc/zsh-ferret-overrides`
- Modify: `default/bash/` (keeps only bash-only parts: `shopt`, `bind`/`inputrc`, bash completion), `etc/profile.d/anarchy.sh`, existing bash tests

**Interfaces:**
- Produces: in zsh and bash alike, the Anarchy aliases, functions (`default/bash/fns/*`), environment and prompt; tab completion for `anarchy` in both.

- [ ] **Step 1: Write the failing tests:** `test_common_loads_in_bash`, `test_common_loads_in_zsh` (source `default/shell/common` under `bash -i` and `zsh -i`, check a known alias and function exist and no error is printed), `test_zsh_completes_anarchy_groups` (zsh completion lists the router's groups).
- [ ] **Step 2: Run, expect FAIL. Step 3: Implement** the split: move shared code into `common/`, rewriting bash-only constructs in it (`[[ =~ ]]` is fine in both; `shopt`, `bind`, `complete`, `declare -A` patterns are not) and leaving true bash-only code in `default/bash/`. **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit** in two: `"Share Anarchy's shell setup between bash and zsh"` and `"Load Anarchy's shell setup in zsh through Mink's hook"`.

### Task 10: Theme on login and across image updates

**Files:**
- Create: `bin/anarchy-theme-ensure`
- Modify: `bin/anarchy-theme-set`, the first-session start (`default/hypr/autostart.lua` or the shell's startup, whichever runs first), existing `test/shell.d/theme-*-test.sh`

**Interfaces:**
- Consumes: `/usr/share/anarchy/build-id`.
- Produces: `anarchy-theme-ensure`: no `~/.local/state/anarchy/current/theme.name` → render `anarchy-theme-default` without writing `theme.name`, and run the activation steps Omarchy's `install/user/theme.sh` ran (fcitx5, Qt, btop link, pi); stamp `current/theme.stamp` differs from `"<build-id> <theme>"` → re-render; selected theme missing from the image and from `~/.config/anarchy/themes` → render the default, notify, keep `theme.name`. Publishes through `anarchy-theme-set`'s staged generation and signals subscribers only after publishing.

- [ ] **Step 1: Write the failing tests:**

```bash
test_first_login_renders_default_without_selection()
test_matching_stamp_does_nothing()                 # no render, no signal
test_stale_generation_rerenders()                  # build-id changed
test_missing_builtin_theme_falls_back_visibly()    # notification sent, theme.name kept
test_custom_theme_sources_untouched()
```

- [ ] **Step 2: Run, expect FAIL. Step 3: Implement. Step 4: Run, expect PASS.** Commit: `"Render the theme for the running image on login"`.
- [ ] **Step 5: VM check** `test_theme_follows_deployment` in `config-test.sh`: image B changes a built-in theme's colour; upgrade, then `bootc rollback`; the rendered theme matches the running image both ways and `theme.name` survives. Commit: `"Check theme rendering across upgrade and rollback"`.

### Task 11: NVIDIA config in the -nvidia images

**Files:**
- Create: `system_files/nvidia/usr/share/anarchy/default/hypr/nvidia.lua`, `system_files/nvidia/usr/libexec/anarchy/hw-nvidia-display` (moved from `bin/anarchy-hw-nvidia-display`), and `system_files/nvidia/usr/lib/modprobe.d/nvidia-modeset.conf` only if `inventory.md` shows the base lacks `nvidia_drm modeset=1`
- Delete: `default/hypr/nvidia.lua`, `bin/anarchy-hw-nvidia`, `bin/anarchy-hw-nvidia-gsp`, `bin/anarchy-hw-nvidia-without-gsp` once `git grep` shows no other caller
- Modify: `default/hypr/envs.lua` (`require_optional.module("default.hypr.nvidia")`), `Containerfile` overlay step, the existing NVIDIA detector test, `test/image.d/contents-test.sh`

- [ ] **Step 1: Write the failing tests** (stub `hl`, sysfs fixtures via `ANARCHY_PCI_DEVICES_PATH`):

```bash
test_nvidia_display_sets_all_four()
test_hybrid_leaves_libva_unset()      # iGPU boot_vga=1: only GSK_RENDERER and NVD_BACKEND
test_no_module_without_file()         # tree without nvidia.lua: envs.lua loads, nothing set
test_user_env_wins()                  # user hl.env("GSK_RENDERER","vulkan") afterwards: vulkan
test_nvidia_overlay_only_in_nvidia_image()   # image test: file in anarchy-nvidia and anarchy-gx-nvidia, absent in anarchy and anarchy-gx
```

- [ ] **Step 2: Run, expect FAIL. Step 3: Implement** the trimmed `nvidia.lua` (no GSP branches) and the overlay step:

```dockerfile
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    cp -a /ctx/system_files/shared/. / && \
    case "${IMAGE_NAME}" in \
        *-nvidia) cp -a /ctx/system_files/nvidia/. / ;; \
        *) : ;; \
    esac
```

- [ ] **Step 4: Run tests and `test/image` on the local images.** Expected: PASS. Commit: `"Ship NVIDIA session config only in the NVIDIA images"`.

### Task 12: Default apps

**Files:**
- Modify: `build_files/packages.sh`, `bin/anarchy-launch-browser`, `-launch-files`, `-launch-files-cwd`, `-launch-editor`, `-launch-terminal`, `default/hypr/bindings/applications.lua`, `default/applications/mimeapps.list`, `default/xdg-terminal-exec/`, existing launcher and binding tests

**Interfaces:**
- Consumes: desktop IDs from `inventory.md` (Ghostty `com.mitchellh.ghostty.desktop`; Helium, Stash, Neovim as recorded) and `anarchy-nvim` from Task 5.

- [ ] **Step 1: Write the failing tests:** `test_browser_launches_helium`, `test_files_launches_stash`, `test_files_cwd_opens_stash_in_dir`, `test_editor_launches_packaged_nvim`, `test_terminal_launches_ghostty`, `test_user_default_browser_wins` (a user `mimeapps.list` naming another browser is used).
- [ ] **Step 2: Run, expect FAIL. Step 3: Implement**, keeping every binding on its current key and plane. **Step 4: Run, expect PASS.** Commit per app: `"Make Ghostty the default terminal"`, `"Make Helium the default browser"`, `"Make Stash the default file manager"`, `"Make the packaged Neovim the default editor"`.
- [ ] **Step 5: VM check** `test/bootc-vm.d/apps-test.sh`: each hotkey opens its app; `xdg-open` with an HTTPS URL, a directory, a `.txt` and a `.pdf` opens the right app; Neovim edits offline with empty caches; a private browser window opens; the browser's file chooser comes from the portal. Commit: `"Check the default apps in a real session"`.
- [ ] **Step 6: Gaps.** Check image preview, archives, USB drives and printing; record results in `inventory.md`; any addition is its own commit with its reason in the message.
- [ ] **Step 7: Fit den to Anarchy.** Den still calls the `setup-security-*` commands Omarchy folded into `security` on 2026-12-06 (#21459); it calls Anarchy's `security-*` commands instead. It drops the panes for what Anarchy removed for bootc (kernels, snapshots, boot backend, hibernation, factory reset, `pkg-defaults`), and its Software pane goes through Task 13's routes. Den runs as an RPM app, so its Omarchy plugin wrapper (`plugin/`, `manifest.json`, per-user install) goes. One commit per change, each with den's own tests.

---

## Phase F — Software and updates

### Task 13: Install and remove through supported routes

**Files:**
- Create: `bin/anarchy-software`, `default/anarchy/software.json`, `default/anarchy/installers/<id>.sh` (per official installer), `test/shell.d/software-test.sh`
- Modify: Install, Remove and Setup sections of `default/anarchy/anarchy-menu.jsonc`, `GROUP_DESCRIPTIONS`, i18n
- Delete at the end: `bin/anarchy-pkg-*`, converted `bin/anarchy-install-*` and `bin/anarchy-remove-*`

**Interfaces:**
- Produces: `anarchy software list | status <id> | install <id> | remove <id>`. Entry: `{"id", "name", "manager": "flatpak|mise|brew|installer|otter", "ref", "scope": "user|system" (Flatpak), "operations": ["install","remove","update"]}`. Installer scripts provide `detect`, `install`, `remove` and optionally `update`. Exit codes: 0 done, 1 failed, 2 operation not supported, 3 manager unavailable.

- [ ] **Step 1: Write the failing tests** with recording fakes of `flatpak`, `mise`, `brew` and `otter` on `PATH` (they test the routing, not the managers):

```bash
test_install_flatpak_user_scope()       # flatpak install --user -y flathub <ref>
test_remove_keeps_data()                # no --delete-data
test_status_names_other_scope()         # installed --system, entry is user: says so
test_mise_respects_pins()
test_unsupported_remove_exits_2()
test_image_owned_app_not_removable()    # rpm -q succeeds: refuse with a message
test_missing_manager_exits_3()
test_menu_ids_exist_in_catalog()        # every menu software action names an id in software.json
```

- [ ] **Step 2: Run, expect FAIL. Step 3: Implement** `anarchy-software` with argument arrays (no `eval`); Brew without an initialized prefix offers Mink's `brew-helpers` setup. **Step 4: Run, expect PASS.** Commit: `"Add the anarchy software catalog and router"`.
- [ ] **Step 5: Convert options by category**, following `software-routes.md`: one commit per category (`"Move AI tool installs to the software catalog"`, browsers, editors, terminals, dev environments, services, dictation, gaming launchers that remain, fonts), each replacing its `install-*`/`remove-*` commands and menu entries. Options with no route are listed for the project owner before they are removed.
- [ ] **Step 6: Delete `anarchy-pkg-*`** once nothing calls them. Commit: `"Remove the pacman package helpers"`.
- [ ] **Step 7: VM check:** one real install and removal each through Flatpak, Mise, Brew and one official installer, as `seasoned`. Commit the check: `"Check software installs in a real session"`.

### Task 14: The updater on bootc

**Files:**
- Modify: `bin/anarchy-update`, `-update-available`, `-update-status`, `-update-restart`, `-update-user-notify`, Update menu entries, `docs/update-process.md`, existing update tests (`git grep -l anarchy-update test`)
- Create: `bin/anarchy-update-image`, `bin/anarchy-update-flatpak`, `bin/anarchy-update-brew`
- Delete: `anarchy-update-pacman`, `-pacman-guard`, `-aur-pkgs`, `-keyring`, `-orphan-pkgs`, `-pkg-prune`, `-system-pkgs*`, `-requires-free-space`, `-dev`, `anarchy-refresh-pacman`, `anarchy-version-pkgs`, `anarchy-dev-pkg-test`, `anarchy-dev-install-ydoo`, `anarchy-apply-pacman`, `default/pacman/`, `default/libalpm/`

**Interfaces:**
- Produces: `anarchy update [-y]`: lock, stay-awake, confirm, `anarchy-update-image` (`sudo bootc upgrade`), `anarchy-update-flatpak`, `anarchy-update-brew`, `anarchy-update-mise`, `anarchy-update-firmware`, `anarchy-hook post-update`, summary, `anarchy-update-restart` (offers a reboot only when `bootc status --format json` shows a staged image). One result line per step: updated, current, skipped or failed. Later steps run after a failure; exit status is non-zero if any step failed. `anarchy-update-available` uses `bootc upgrade --check`.

- [ ] **Step 1: Write the failing tests** with fakes of `bootc`, `flatpak`, `brew`, `mise`, `fwupdmgr`:

```bash
test_all_current_exits_0()
test_partial_failure_reports_both()     # flatpak fails, bootc stages: both lines, exit 1, reboot offered
test_staged_image_offers_reboot()
test_no_staged_image_no_reboot_prompt()
test_missing_brew_is_skipped()
test_concurrent_run_refused()           # existing lock behaviour
test_available_uses_bootc_check()
```

- [ ] **Step 2: Run, expect FAIL. Step 3: Implement** the new steps and rewire `anarchy-update`. **Step 4: Run, expect PASS.** Commit: `"Update the image and user software from anarchy update"`.
- [ ] **Step 5: Delete the pacman steps and plumbing** listed above once nothing calls them. Commit: `"Remove the pacman update steps"`.
- [ ] **Step 6: VM check:** with image B available, `anarchy update` stages it while the shell keeps running; reboot lands on B; `bootc rollback` and reboot return to A with user software intact. Commit the check: `"Check updates and rollback in a real session"`.

---

## Phase G — Finish and release

### Task 15: Docs and final audit

- [ ] **Step 1: Reachability.** Add `test_menu_commands_exist` to `test/image.d/contents-test.sh`: every command a menu entry or binding runs exists in the image. Fix what it finds, one commit per cause. Commit the test: `"Check that every menu action exists in the image"`.
- [ ] **Step 2: README.** What Anarchy is, the four flavours and their NVIDIA builds (which to pick), `sudo bootc switch`, switching between flavours, cosign verification (and what it does and does not enforce), where user overrides go, installing software, `anarchy update`, `bootc rollback`, credit to Omarchy. Commit: `"Write the Anarchy README"`.
- [ ] **Step 3: Manual.** Rewrite English pages that describe Arch, pacman, the ISO, Limine, Snapper or removed features; delete pages for removed features. One commit per page group.
- [ ] **Step 4: `docs/`.** Rewrite `file-layout.md`, `update-process.md`, `theming.md`, `testing.md` for the image. One commit each.
- [ ] **Step 5: `./test/all` once.** No failures beyond the baseline.

### Task 16: Release pipeline and release check

**Files:**
- Create: `.github/workflows/.promote.yml`, `.github/renovate.json5`
- Modify: `builder.yml`

**Interfaces:**
- Produces: `:candidate` (pushed and signed each publishing run), then `:latest` and `:<YYYYMMDD>` on the same digest after verification.

- [ ] **Step 1: Promotion.** Extend the candidate pipeline from Task 7.5. `.promote.yml` promotes each image whose own verification passed, then tags the verified digest `:latest` and `:<YYYYMMDD>`. Enable scheduled publishing. Commit: `"Promote verified Anarchy candidates"`.
- [ ] **Step 2: Hosted signing.** Run the pipeline with the existing `cosign.pub` and its private key in `SIGNING_SECRET`. Confirm that the signed candidates can be pulled and verified from GHCR.
- [ ] **Step 3: Release check** on the published candidates, recorded in `docs/porting/release-check.md`:
  - `test/bootc-vm` on `anarchy`, switching from a stock Mink VM, every `test/bootc-vm.d` file with `fresh` and `seasoned`.
  - Each other image in a VM: switch from its Mink base, reach the desktop, and check its flavour's additions (Steam on gx; Mink's dx and vx tools present).
  - `anarchy-nvidia` and `anarchy-gx-nvidia` on real NVIDIA hardware: `nvidia-smi`, Hyprland rendering on the GPU, an external display, suspend and resume, video in Helium; again after an upgrade. Record GPU, driver, base digest and Secure Boot state.
  - Point `:latest` back at an earlier dated tag by hand, then forward again.
  Commit: `"Record the first release check"`.

**Release gate:** all eight images promoted from verified candidates, VM and hardware checks recorded, README commands working against the published images.

### Task 17: Native boot splash (after the first release)

**Files:**
- Uses: the `rouse` RPM from Task 5 (the splash program, soft-forked from `omacom/omarchy-splashd`)
- Create: `system_files/shared/usr/lib/dracut/modules.d/90anarchy-splash/` (`module-setup.sh` and hooks porting `etc/initcpio/install/anarchy-splash` and `hooks/anarchy-splash`)
- Delete afterwards: `etc/initcpio/`, the Plymouth stand-in role of `default/splash/plymouth` if dracut needs another shape

- [ ] **Step 1:** Confirm the `rouse` RPM installs from `ferret-pkgs`.
- [ ] **Step 2:** Write the dracut module: same files and behaviour as the mkinitcpio hook (keyboard layouts, disk unlock prompt, hand-off to the greeter), replacing Plymouth in the initramfs.
- [ ] **Step 3: VM check** `test_boot_splash_hands_off`: boot shows the native splash, an encrypted VM disk unlocks through it, and the greeter appears without a blank gap.
- [ ] **Step 4: Commits:** `"Build the Anarchy boot splash into the initramfs"`, then `"Remove the mkinitcpio splash hook"`.

---

## Order

Task 1 → Task 2 → Task 3 → Task 4 (can wait for artwork; placeholders unblock the rest) → Task 5 (can start once Task 1 Step 2 lists the packages) → Task 6 → Task 7 → Task 7.5 → Tasks 8, 9, 11, 12 in any order, Task 10 after Task 8 → Task 13 → Task 14 → Task 15 → Task 16 → Task 17.
