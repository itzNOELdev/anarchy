# Anarchy bootc Migration Implementation Plan

> **For implementers:** Work through the checkboxes in order. Read the linked specification and the repository task guide for each area before editing.

**Goal:** Turn the stock Omarchy checkout into two ready-to-use, lean Anarchy desktop images.

**Architecture:** Build a common Fedora desktop and application layer on two Mink OS bases. Publish image-owned defaults and runtime assets under standard system paths, keep personal overrides and state per user, and separate user software operations from the bootc deployment lifecycle.

**Tech stack:** OCI, Podman/Buildah, Fedora DNF5 and RPM, bootc, systemd, SELinux, Hyprland Lua, Quickshell QML, Bash and GitHub Actions.

**Spec:** [Anarchy bootc distribution specification](../specs/2026-12-11-anarchy-bootc-design.md).

## Global constraints

- Two x86_64 images, normal and NVIDIA, built from the regular Mink OS bases with shared desktop and software content.
- Deliver bootc images. ARM and an installer ISO are later work. No Arch-to-Fedora conversion or history of Omarchy migrations.
- Preserve the Hyprland and Quickshell experience, desktop and app settings, and user customization. Adapt branding and wallpapers.
- Ship Ghostty, Helium DRM, Flea and packaged Neovim/LazyVim. Exclude bundled custom apps and web apps and most optional preinstalls.
- System defaults in the image, user settings take priority and survive upgrades. Avoid home materialization by default. Use scoped helpers only for apps that need them.
- No host package layering. Support Mise, Flatpak, Brew, official installers and Otter.
- Update the image through bootc. Aggregate eligible user updates, excluding Otter containers. Applying an image update is a reboot workflow.
- Source layout and command naming can change as needed. Adopt Anarchy names across user-facing interfaces and preserve applicable notices.

## Review focus

| Failure mode | Verification owner |
| --- | --- |
| A user has an existing regular config, symlink-managed dotfiles or an intentional deletion | Task 4 tests those cases with a second deployment and a nondefault XDG directory |
| The desktop comes up on an empty home but a portal, lock or default app fails when invoked | Tasks 3, 5 and 9 drive the real session and activation paths |
| A user command performs an Arch action or changes software through the wrong manager | Tasks 6 and 8 exercise mixed-manager and unsupported routes |
| The OS stages an update while a user updater fails, or the machine rolls back after rendering new theme defaults | Tasks 4, 7 and 9 verify stage reporting, exit status and recovery |
| An NVIDIA build lints but ships an incompatible driver, or a public tag moves to an unverified digest | Task 9 boots the candidate on hardware and verifies release ordering |

## Starting points and target layout

The Anarchy checkout starts at Omarchy revision `dfd243718`. Norix reference revision `ae555f0` has a shared Containerfile, build scripts, overlays and a build → rechunk → push → verify → rollback pipeline. Use its matrix and Ferret package integration as references. Norix’s desktop, tier selection, home seeding and portal choices serve its stack and should be evaluated independently. [Norix Containerfile](https://github.com/ferret-linux/norix-os/blob/ae555f0/Containerfile), [Norix workflows](https://github.com/ferret-linux/norix-os/tree/ae555f0/.github/workflows)

| Path | Responsibility |
| --- | --- |
| `Containerfile`, `build_files/` | Thin Mink derivative, RPM inputs and packaging steps, common build for both variants |
| `system_files/etc/`, `system_files/usr/` | Host and vendor overlays. Session desktop entry, configuration requiring a real system path, service presets and other package integration |
| `bin/`, `default/`, `shell/`, `themes/`, selected `config/` content | Retained desktop source. Install explicitly into the target layout and audit any asset references before reorganizing |
| `docs/porting/inventory.md`, `docs/porting/configuration.md` | Base and package delta, runtime dependencies, lifecycle ownership and app-by-app config decisions |
| `test/`, `.github/workflows/` | Focused contract checks, bootc VM checks and candidate/release workflows |
| `README.md`, selected `manual/` pages | What ships, switching, configuration, install/remove, updates and recovery |

Suggested execution order is inventory → build → login and shell → configuration and apps → software and updates → cleanup → release. Proprietary or custom RPM packaging can start once inventory establishes what is missing. Keep the stock desktop source until its replacement path passes a boot check. Make an atomic commit at the end of each reviewable slice.

## Task 1 — Inventory packages, runtime calls and configuration

**Files:** Create `docs/porting/inventory.md` and `docs/porting/configuration.md`. Read `install/omarchy-base.packages`, `install/user/`, `bin/omarchy-install-preinstalls`, `bin/omarchy-remove-preinstalls`, `config/`, `default/`, `shell/`, and the local Norix build and overlays.

- [ ] Resolve the standard and NVIDIA Mink references to candidate digests. Inspect RPM inventory and default system/user services for both images. Record the variant delta and whether the kernel, initramfs, Flatpak remote, Brew setup and Otter integration already come from Mink.
- [ ] Map retained workflows to dependencies. Trace launch and menu calls, QML subprocesses and IPC, systemd and portal activation, permissions and state writes. For each capability record caller, executable/service, source and disposition: inherited, install in image, port, offer on demand, or remove.
- [ ] Resolve Fedora/Ferret RPMs, desktop IDs and service names for core components and the four defaults. Identify missing or out-of-date packages early, including Hyprland’s Lua ABI, Quickshell Qt modules, Flea, Helium DRM, and `anarchy-nvim`. Escalate packaging gaps to the appropriate package source with the exact failure.
- [ ] Classify shipped config by reader, vendor and user lookup, write behavior, override rule, and verification. Audit first-run and provisioning writes, `config/omarchy/`, `default/themed/`, `default/hypr/`, and launch/theme/refresh commands. Keep a disposition for each surviving setup action.
- [ ] Check the proposed lean launch set against PDF opening, thumbnail/preview, archives, removable drives and printing. Record which flows work using the four default apps and base, and the smallest needed additions. Establish a before baseline of image size and installed desktop entries for both bases.

**Exit check:** Every retained menu or session feature has a named backend or tracked packaging gap. Each home write has an owner and a migration decision.

## Task 2 — Build the common image on two Mink bases

**Files:** Create `Containerfile`, `build_files/packages.txt`, `build_files/install-packages.sh`, and `build_files/install-desktop.sh`. Create a PR build workflow separate from publishing. Consult `agents/skills/install-scripts.md`.

- [ ] Accept a digest-qualified `BASE_IMAGE` and build one recipe with the two verified Mink inputs on `linux/amd64`. Add OCI source and revision labels and Anarchy OS release metadata. Preserve the base’s driver and boot integration. Introduce an initramfs rebuild only if the delta actually needs it and verify it against Mink’s shipped kernel.
- [ ] Install only the approved RPM delta with DNF5 during build, using repositories and trust settings from the inventory. Keep build-only repository setup and helper files out of the final runtime tree. Inspect inherited package locks, weak dependencies and `/opt` layout before applying any Norix cleanup pattern.
- [ ] Stage an explicit source allowlist for the desktop, initially preserving internal relative paths. Install only runnable Anarchy or temporarily retained runtime entrypoints. Put vendor data under `/usr/share/anarchy` and actual host/session overlay files under their final paths. Avoid adding distro defaults to `/etc/skel`, home, or package data under `/var`.
- [ ] Run `bootc container lint` as the final build check. Save source revision, base digest, installed RPM list, build log, and image identity for each variant. Build failures surface the missing package/repository or failed lint. PR workflows build without release credentials.

**Produces:** Two locally testable bootc images with a documented build command and matching source revision.

**Exit check:** Both build and lint, their image metadata resolves correctly, and the RPM delta explains any differences beyond the base.

## Task 3 — Boot a packaged Anarchy desktop

**Files:** Package a session entry in `system_files/usr/share/wayland-sessions/` and a launcher under `system_files/usr/libexec/anarchy/`. Port `default/hypr/`, `shell/`, `bin/omarchy-launch-shell`, and needed greetd, UWSM, portal, polkit and user service integration. Read the shell and visual verification guides.

- [ ] Boot a normal Mink-derived candidate in a disposable VM. Choose the inherited or packaged greeter and UWSM entry that starts the Anarchy desktop as the login user. Establish `ANARCHY_PATH=/usr/share/anarchy` as the runtime root in the session. During the port, supply the old root variable only for remaining inherited consumers and track them for removal.
- [ ] Wire the system Hyprland entrypoint, shell launch and matching IPC target. Validate cold login from an empty config directory, no duplicate shell starts, clean logout, remote TTY recovery and relogin. Ensure systemd user and D-Bus clients receive the correct Wayland and desktop environment.
- [ ] Enable/configure only required services. Exercise portals including browser file chooser and screen sharing, authentication dialogs, keyring unlock, suspend/lock, network/audio/Bluetooth controls, clipboard and wallpaper. Review SELinux denials and fix labeling or service configuration at the source.
- [ ] Compare launch, bar, menus, notifications, and lock against the stock Omarchy baseline in a running session. Capture the visible changes for review and retain existing idle/menu performance checks.

**Produces:** A packaged session that reaches the preserved desktop without running the original installer.

**Exit check:** A fresh VM user can log in and exercise desktop controls, and a second session can start independently.

## Task 4 — Preserve config precedence and theme state across deployments

**Files:** Port `config/hypr/hyprland.lua`, `default/hypr/bootstrap.lua`, `default/hypr/omarchy.lua`, `bin/omarchy-theme-set`, `bin/omarchy-theme-current`, applicable `bin/omarchy-refresh-*`, and `default/themed/`. Extend relevant focused suites under `test/shell.d/`.

- [ ] Implement the precedence in the spec. Resolve vendor paths independently of user module search paths. Load user overrides where documented, including the early Hyprland switches. Make missing optional overrides harmless and surface parse or runtime errors from present overrides.
- [ ] Package a valid default theme and fallback assets. Reserve the per-user theme selection and source files for deliberate changes. Refresh generated selected-theme output when the running image or inputs change. Preserve staged generation and trigger subscribers only after successful publication.
- [ ] Replace copy-based refresh on each retained surface with opening the relevant override, explicitly resetting it with backup, or reloading the effective configuration, as appropriate. Apply the adapter priority in the spec. Add an app-specific linker/sync step only when the inventory identifies a real requirement. Document the destination, ownership and opt-out.
- [ ] Exercise a vendor change with no user override, an overlapping user override, an XDG config path outside the default, pre-existing linked and dangling paths, and a deleted managed file where a bridge exists. Include a fresh account with no generated config. Make each new regression assertion fail against the pre-fix behavior.
- [ ] Test theme selection and retinting through the real launcher. Boot a second deployment with changed defaults and an affected theme, then roll back. Verify user edits and selection survive and generated output matches the running deployment in both directions. Run the applicable theme and menu checks, keeping full logs.

**Produces:** Stable application-facing paths and examples for vendor defaults, user overrides and selected-theme output.

**Exit check:** A clean account inherits new defaults. A configured account keeps its files and user choices across reboot, upgrade and rollback.

## Task 5 — Package and wire the four default applications

**Files:** Update the image package list, relevant `config/` and `default/hypr/bindings/applications.lua` entries, launch commands corresponding to `omarchy-launch-browser`, `omarchy-launch-files`, and `omarchy-launch-editor`, system MIME defaults and desktop entries. Port Neovim packaging in the Ferret package source for `anarchy-nvim`.

- [ ] Package the tested LazyVim baseline, pinned plugins and runtime dependencies. Validate in a clean offline home and add a user init override check. Publish the required RPM through the existing Ferret package workflow when ready. Document which optional plugins or language tooling install on demand.
- [ ] Install Ghostty, Helium DRM and Flea from the verified package inputs and confirm their activation paths and XDG configuration behavior. For Ghostty prove theme and user precedence across menu launch, direct launch where supported, and reload. Tie the default browser and file launcher to actual installed desktop IDs.
- [ ] Update app bindings and window rules while preserving their original planes. Remove dangling entries for the excluded apps. Ensure user changes to default browser, terminal, editor and file handling take effect via the normal launcher and portal paths supported by the application.
- [ ] Exercise hotkeys, `xdg-open` with HTTPS, a directory and a text file, a private browser launch, file chooser, DRM playback where supported, and the Flea current-directory path. Verify default app behavior with a conflicting user preference and run the focused browser, launcher and binding tests.
- [ ] Close the essential capability inventory. Use the four defaults and Mink where sufficient. Record the rationale and smoke check for each extra desktop app or helper added.

**Exit check:** All four apps are usable on first login, the editor works with empty caches, and the default plus user override paths agree across entrypoints.

## Task 6 — Port Install, Remove and Setup around supported managers

**Files:** Introduce `bin/anarchy-software` and `default/anarchy/software.json`. Port the router, menu and locale data from `bin/omarchy`, `default/omarchy/omarchy-menu.jsonc` and the current i18n catalog. Consult `agents/skills/command-metadata.md` and `docs/menu.md`.

- [ ] Provide `anarchy software list`, `anarchy software status <id>`, `anarchy software install <id>` and `anarchy software remove <id>`. Define an entry by stable ID, manager, package or tool identity, supported operations, and scope where applicable. Use fixed argument arrays. A curated installer carries a reviewed per-tool implementation. Route these commands and menu actions to the same catalog and manager behavior.
- [ ] Implement the Flatpak, Mise and Brew routes and verify their native detection and uninstall scope. Expose a way to open or use the underlying manager for software outside the curated catalog. Provide supported setup and help for Homebrew if Mink supplies helpers without an initialized prefix.
- [ ] Add OpenCode and Rustup as official installer entries once their documented install, detect and uninstall paths are verified. Show clear action/source and handle a different installed copy without claiming it is the managed one. Expose supported Otter create, enter and remove workflows using Mink’s verified interfaces.
- [ ] Adapt Setup for ordinary desktop settings, networking, input, appearance and remaining useful features. Remove host package toggles and Arch provisioning, route firmware/hardware to supported platform tools where retained, and verify each visible menu action reaches an installed backend.
- [ ] Extend existing menu/CLI tests for a package available through multiple managers, same-ID Flatpaks in different scopes, an unsupported remove operation and an image-owned app. Exercise at least one real install/remove lifecycle per supported manager or documented installer family in a disposable account.

**Exit check:** A user can add and remove software through the retained workflow and distinguish installed image software from manager-owned software.

## Task 7 — Replace the updater with bootc and user software coordination

**Files:** Create `bin/anarchy-update` and route Update and reboot/status actions through the retained router and menu. Replace the Arch flow described in `docs/update-process.md`. Extend the relevant existing update sequence/lock/status tests instead of inheriting tests for retired pacman steps.

- [ ] Run the orchestrator as the invoking user. Use the terminal workflow for authorization and elevate only the bootc operation and any necessary Flatpak system action. Call `sudo bootc upgrade` and use the packaged bootc status interface to report running and staged state. Check inherited timer policy to keep the advertised manual reboot behavior.
- [ ] Run eligible Flatpak, Mise, Brew and supported official-installer updates as described in the spec. Skip absent or uninitialized optional managers. Preserve pinned tools and scope. Keep image-owned RPM updates in the image and leave Otter environments untouched.
- [ ] Collect per-component outcomes and return success only when requested steps succeed or are legitimately current/skipped. Keep a staged image visible when another component fails. Serialize duplicate invocations for the same user, and use the native bootc transaction lock across users. Offer reboot separately and document `bootc rollback`.
- [ ] Test an unavailable manager, a failed image stage with a successful user update, a successful stage with a failed user update, and a fully current run. Verify exit status and reboot messaging. Run the upgrade in a VM and confirm the running shell keeps its original deployment until reboot.

**Exit check:** A single command updates relevant components without restarting the shell, and user software stays independent of bootc rollback.

## Task 8 — Remove retired Omarchy surfaces and finish the identity

**Files:** Prune `migrations/`, `install/`, obsolete package and boot utilities, `applications/` preinstalls, old CI paths and stale docs after reviewing inventory. Adapt `bin/`, `default/`, `shell/`, `themes/`, surviving `config/` files, `README.md`, manuals and agent guides where their conventions change.

- [ ] Delete migration runners/history, Arch installation/provisioning, pacman/AUR and Limine/Snapper maintenance, unused hardware families, bundled custom app and web app launchers, and old preinstall logic. Remove associated keybindings, theme retint hooks, desktop entries, services, package references and tests on retired behavior.
- [ ] Rename the public command, runtime root, distro-facing service and IPC names, config/docs, splash, menus, wallpapers and other visible brand elements. Update both sides of each internal interface in the same change. Retain attribution and relevant application compatibility IDs where they carry real upstream meaning. Align agent instructions with the new runtime convention.
- [ ] Audit the shipped file list and reachable actions for stale `omarchy-`, `OMARCHY_PATH`, pacman, AUR, migration and removed app references. Review intentional historical or upstream references separately. Check user-created entries with arbitrary names still work.
- [ ] Run relevant CLI, menu, theme and i18n suites and run the aggregate suite once after shared changes. Verify actual visible branding and shortcut/menu behavior in the candidate session. Follow the repository’s logging and visual evidence procedure.

**Exit check:** The image exposes Anarchy branding and commands and reachable actions point to shipped or legitimately optional backends.

## Task 9 — Prove the release and publish the image workflow

**Files:** Extend `.github/workflows/` with the Norix-style release flow, add bootc VM coverage under `test/ci-vm/` or an equivalent existing runner path, and finish `README.md` and the user installation, overrides and update docs.

- [ ] Build both images from the same commit and record digest manifests. If using Norix rechunking, test the final rechunked artifact. Publish candidates to nonrelease references, sign exact digests, and verify them with the release trust configuration. Store build metadata and test logs per candidate.
- [ ] Boot the normal candidate in a fresh VM and switch from a compatible Mink deployment. Test upgrade and rollback with two accounts, one fresh and one holding custom Hyprland settings, app config, a selected theme and user-installed software. Compare user files and verify changed vendor settings against the running digest. Verify logout/login, capture, lock, portals and the four default apps.
- [ ] Boot the NVIDIA candidate on supported NVIDIA hardware. Validate module load, hardware rendering, external display and suspend/resume where supported, and check GPU behavior after a deployment upgrade. Record tested GPU, base digest, driver and Secure Boot conditions. A successful container build or software-rendered VM run covers packaging only.
- [ ] Promote a verified candidate digest per variant after both pass the release checks. Keep previous known-good references and rehearse registry tag restoration independently of host rollback. Confirm interrupted or failed verification cannot advance stable tags. Document which verification users can perform, whether the host enforces signatures, and what to do if a new deployment fails.
- [ ] Publish exact switch and recovery instructions with placeholders replaced by the actual published references. Run the README sequence against the release artifacts. Include a short walkthrough for user config overrides, software managers and staged updates.

**Release gate:** Build records and candidate results exist for both variants, user data and overrides survive the deployment cycle, the NVIDIA candidate works on hardware, and the public tags resolve to the verified images.
