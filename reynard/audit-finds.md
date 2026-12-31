# Anarchy full audit — findings, evidence, and fix plan

Date: 2026-12-18

Scope: repository root `/var/home/himanshu/Projects/anarchy` and the desktop checkout under `anarchy/`. Audited runtime commands (`bin/`), Quickshell shell (`shell/`), defaults and systemd units (`default/`, `etc/`), configs, menu, applications, image build (`images/`), packaging, docs, manual, and tests. Sibling soft forks were inspected where relevant (`burrow/` for the screensaver). This was a read-only audit; no source files were changed.

Path convention: paths are repository-relative. `anarchy/...` is the desktop subtree (the package source mapped to `$ANARCHY_PATH` at runtime); root-level `images/`, `burrow/`, `docs/`, `packaging/`, etc. are outside the desktop subtree. Inside the desktop subtree, lines like `anarchy/bin/foo` refer to files under the checkout root.

## Executive summary

| Category | Verdict |
| --- | --- |
| 1. Legacy Omarchy mitigations/migrations/calls | No live Omarchy paths or command calls remain; only provenance text and a few legacy matchers/labels |
| 2. Broken/wrong/non-working implementations | Several confirmed: bootc writes, missing deps, dead hybrid-GPU stack, invalid camera units, theme partial apply |
| 3. Calls to bins that no longer exist | No live missing `anarchy-*` execution; two misleading bash `$0` labels and metadata gaps |
| 4. Flatpak `--user` | Pervasive and currently deliberate; needs system-scope switch plus migration |
| 5. Bootc-incompatible calls | Confirmed runtime writes to immutable `/usr`, missing tmpfiles dep, supergfx stack, brightness deps |
| 6. Missing deps / apps | `supergfxctl`/`supergfxd` absent; `flatpak`/`mise`/`jq` suspicious; LocalSend is optional Flatpak |
| 7. Theme partial apply | Confirmed by design: privileged failures are logged but never change exit status |
| 8. Logo / watermark | Confirmed: U+E900 PUA collision renders as Nerd Font `dev-cobol`; screensaver uses a box placeholder |
| 9. Build-time patching | Four real patch points |
| 10. `$HOME` seeding | Image is clean; explicit `refresh-*` commands fork defaults into `$HOME` and shadow atomic updates |

Highest-confidence confirmed breakages on a stock bootc image:

- `anarchy/bin/anarchy-install-chromium-claude:20-40` writes into immutable `/usr/share/.../extensions` at runtime.
- `anarchy/bin/anarchy-sudo-passwordless:31,250-256,314-317` requires `/usr/lib/tmpfiles.d/anarchy-nopasswd-sudo.conf`, which is not in the repo or image install.
- Hybrid GPU feature calls `supergfxctl` and enables `supergfxd`, neither of which is packaged or shipped (`anarchy/bin/anarchy-device-gpu-hybrid:35-40,54,59-68`, `anarchy/default/systemd/system-sleep/force-igpu:12`).
- `anarchy/default/systemd/user/anarchy-camera-relay.service:12` and `anarchy-camera-guard.service:14-15` contain literal `@RELAY_BIN@`/`@GUARD_BIN@` placeholders that build-time rewriting does not substitute.
- Theme switch exits 0 while browser and splash accents can remain stale (`anarchy/bin/anarchy-theme-set:56-64`).
- Menu branding icon U+E900 falls back to Nerd Font `dev-cobol` when the `anarchy` font family is not resolved; screensaver fallback is `burrow/assets/screensaver.txt`, a Unicode box.

## 1. Legacy Omarchy references, migrations, and calls

### 1.1 No stale Omarchy runtime paths or commands

Searches for `/usr/share/omarchy`, `~/.config/omarchy`, `~/.local/share/omarchy`, `~/.local/state/omarchy`, `/usr/local/bin/omarchy-*`, `/opt/omarchy`, `OMARCHY_*`, and tracked `*omarchy*` filenames returned no runtime/config hits. `git ls-files | grep -i omarchy` returned nothing.

Every `omarchy` string found is provenance, porting history, or an upstream issue link. Representative examples:

- `AGENTS.md:7,9-11,13,16,29` — fork provenance and port-review policy.
- `README.md:3,150` — downstream credit and license attribution.
- `docs/porting/configuration.md:5,38,47,49,50,52,87,90,92,95` — intentional old-to-new mapping documentation.
- `docs/porting/inventory.md`, `docs/porting/software-routes.md`, `docs/porting/system-setup.md` — upstream package/command names in porting notes.
- `docs/superpowers/specs/2026-12-11-anarchy-design.md:49,75` and `docs/superpowers/plans/2026-12-11-anarchy-implementation.md` — historical design/plan text.
- `anarchy/manual/01-welcome-to-anarchy.md:3` — user-facing provenance.
- `anarchy/shell/plugins/panels/hob/README.md:23`, `anarchy/shell/plugins/panels/sniff/README.md:21` — upstream attribution.
- Subprojects: `albino/docs/custom-apps.md:220`, `burrow/packaging/build.sh:8,65`, `collar/packaging/build.sh:72`, `dook/src/lib.rs:19`, `kit/packaging/build.sh:7,77`, `nvim/NOTICE:2-3`, `pelt/docs/performance-follow-up.md:414`, `rouse/packaging/build.sh:6,72`.
- Runtime comments only: `anarchy/bin/anarchy-agent-usage-openrouter:26-27`, `anarchy/bin/anarchy-bar:314`, `anarchy/test/shell.d/bar-test.sh:629`, `anarchy/default/hypr/apps/jetbrains.lua:1`.

These are not bugs. Keep them.

### 1.2 Legacy command-layer leftovers

No live `omarchy-*` command execution exists. The following are leftover compatibility markers or misleading labels rather than broken calls:

- `anarchy/default/anarchy/anarchy-menu.jsonc:389`, `anarchy/bin/anarchy-webapp-remove:18`, `anarchy/bin/anarchy-webapp-remove-all:15`, `anarchy/bin/anarchy-remove-launcher-entry:83` still match the old `anarchy-webapp-handler` Exec name. Actual launch/remove uses `anarchy-launch-webapp` / `anarchy-webapp-remove`. Decide whether to keep the backward-compat matcher or drop it.
- `anarchy/shell/plugins/clipboard/Clipboard.qml:106` and `:450` pass `anarchy-clipboard-prune` and `anarchy-clipboard-init` as bash `$0` labels for inline scripts. No such commands exist in `bin/`; bash never executes them. Misleading during audits, harmless at runtime.
- `anarchy/bin/anarchy` `GROUP_DESCRIPTIONS` (`:36-121`) omits visible groups `debug`, `show`, `windows`, `runs`, so the top-level listing does not advertise them. All-hidden groups missing descriptions (`apply`, `chromium`, `clipboard`, `done`, `git`, `i18n`, `input`, `provision`, `remove`, `sleep`, `state`, `tray`) are consistent with AGENTS policy.

### 1.3 `ANARCHY_PATH` and bin-path conventions

AGENTS states runtime code must rely on `$ANARCHY_PATH` / `Quickshell.env("ANARCHY_PATH")` and must not derive fallbacks from `HOME`, `Quickshell.shellDir`, or re-export/default `ANARCHY_PATH` manually.

Clearest violations in runtime code:

- `anarchy/bin/anarchy-chromium-copy-url-host:8-10` derives `SCRIPT_PATH` from `BASH_SOURCE`, computes the root via `dirname`, then `export ANARCHY_PATH="${ANARCHY_PATH:-...}"`.
- `anarchy/bin/anarchy-chromium-ytdlp-host:8-16` same pattern, plus PATH export.
- `anarchy/shell/shell.qml:215` logs `Quickshell.shellDir`. The install tree itself correctly uses `Quickshell.env("ANARCHY_PATH")` at `shell.qml:66`, so this is a policy-sensitive diagnostic, not a path-resolution bug.

Manual default/fallback patterns to review (some are bootstrap/compat by design):

- `anarchy/bin/anarchy-version:5`, `anarchy-version-branch:6`, `anarchy-version-channel:5`, `anarchy-debug:42`, `anarchy-channel-current:7`, `anarchy-channel-set:68`, `anarchy-update-available:12`, `anarchy-dev-status:20,59,61`, `anarchy-shell:135`.
- Bootstrap files outside `bin/`: `anarchy/default/shell/common/env-bootstrap:10-19`, `anarchy/default/bash/rc:4-7`, `anarchy/default/bashrc:2-4`, `anarchy/default/uwsm/env.d/10-anarchy:4`, `images/system_files/shared/etc/profile.d/anarchy.sh:1-2`.

Hardcoded `~/.local/bin` assumptions (functional but brittle):

- `anarchy/bin/anarchy-theme-set-hermes:18` hardcodes `HERMES_COMMAND="$HOME/.local/bin/hermes"`.
- Menu/installer checks: `anarchy/default/anarchy/anarchy-menu.jsonc:372,463`, `anarchy/default/anarchy/installers/_curl-cli-common.sh:7`, `dev-laravel.sh:8,24`, `dev-php.sh:24`, `ai-herdr.sh:25,51`, `ai-hermes.sh:20-21`, `ai-openclaw.sh:72-73`, `ai-t3-code.sh:106,152-153`, `editor-cursor.sh:6,12`, `editor-zed.sh:6,16-17,23`, `_ai-cli-common.sh:159`.
- PATH handling: `anarchy/default/shell/common/env-bootstrap:32-40,55-69`, `anarchy/default/shell/common/envs:55-57`, `anarchy/shell/plugins/agents/collectors.py:101`.

Fixed packaged paths that are intentional (security/sudoers identity contracts, not stale paths): `anarchy/bin/anarchy-apply-fingerprint-pam:26-35,56`, `anarchy-sudo-passwordless:33,414,432`, `anarchy-dns:49`, `anarchy-theme-set-splash-colors:18`, `anarchy-theme-set-browser-policy:32`, `anarchy-install-chromium-claude:16`, `anarchy-security-functions:62-65`.

Sibling-script resolution via `BASH_SOURCE`/`dirname`/`readlink` (not ANARCHY_PATH, but explicit bin-path handling): `anarchy/bin/anarchy:5`, `anarchy-dev-benchmark-cli:9`, `anarchy-dev-benchmark-theme-switcher:10`, `anarchy-camera-relay:100`, `anarchy-camera-tuning:15`, `anarchy-dev-unlink:67-68`.

## 2. Broken, wrong, or non-working implementations

This section indexes confirmed defects by mechanism. Details and fix directions are in the category sections that follow.

| Defect | Evidence | Section |
| --- | --- | --- |
| Runtime write to immutable `/usr` | `anarchy/bin/anarchy-install-chromium-claude:20-40` | 5 |
| Missing boot-cleanup tmpfiles file | `anarchy/bin/anarchy-sudo-passwordless:31,250-256,314-317` | 5 |
| Hybrid GPU stack absent from image | `anarchy/bin/anarchy-device-gpu-hybrid:35-40,54,59-68`, `default/systemd/system-sleep/force-igpu:12` | 5, 6 |
| Camera user units contain unsubstituted placeholders | `default/systemd/user/anarchy-camera-relay.service:12`, `anarchy-camera-guard.service:14-15` | 5 |
| Brightness paths require unpackaged binaries | `anarchy/bin/anarchy-brightness-display-ddc:24,76,174`, `anarchy-brightness-display-apple:30,62,102-104` | 5, 6 |
| Theme privileged writes fail invisibly | `anarchy/bin/anarchy-theme-set:56-64`, browser-policy/splash-colors helpers | 7 |
| Non-atomic destructive theme swap | `anarchy/bin/anarchy-theme-set:428-439,515-516,521-535` | 7 |
| Menu logo renders as Nerd Font `dev-cobol` | `anarchy/default/anarchy/anarchy-menu.jsonc:118,469`, font cmap + `fc-match` | 8 |
| Screensaver box placeholder | `burrow/assets/screensaver.txt`, `burrow/src/options.rs:129-146` | 8 |
| Build-time `sed` patching of shipped content | `images/build_files/install-desktop.sh:69-74,82,113-124`, `images/Containerfile:28-29` | 9 |
| Launcher/default config copies shadow updates | `anarchy/bin/anarchy-refresh-applications:6-16`, `refresh-hyprland:7-19`, `refresh-config:45-58` | 10 |
| Pkexec callers missing policy reason | `anarchy/bin/anarchy-theme-set-browser-policy:69-92`, `anarchy-theme-set-splash-colors:56-72`, `anarchy-apply-fingerprint-pam:12-22` | 5 |

No live runtime call to a missing `anarchy-*` command was found. Dynamic dispatchers all resolve:

- `anarchy/bin/anarchy-agent-account-add:377` → `anarchy-agent-usage-<provider>` for a fixed supported set; all exist.
- `anarchy/bin/anarchy-agent-usage-local:207` → `anarchy-agent-usage-{hermes,kimi,qwen,vibe}`; all exist.
- `anarchy/bin/anarchy-dictation:21-27`, `anarchy-dictation-use:23-24`, `anarchy-default-dictation:31-39` gate on command presence.
- `anarchy/bin/anarchy-menu-plugin:53`, `anarchy-toggle-input-device:30`, `anarchy-bar:184`, `anarchy-update-restart:46` use validated/state-driven names; targets exist.

## 3. Calls to commands or bins that no longer exist

See section 1.2 for the complete account. Bottom line:

- No `omarchy-*` command is executed at runtime.
- No menu action points to a nonexistent `bin/` command.
- No routed alias points to a missing command.
- The only nonexistent names are bash `$0` labels in `Clipboard.qml:106,450` and the legacy `anarchy-webapp-handler` matcher.
- `anarchy-action` is a notification namespace, `/usr/share/anarchy-platform/*` is platform data, and `anarchy-splash-*.service` / PAM service names are identifiers, not `bin/` commands. Do not “fix” them as missing commands.

## 4. Flatpak `--user` and the system-scope switch

### 4.1 Current state

User scope is deliberate today. Git history deliberately added it (`528b94fa5` “Ensure user Flathub remote and Brew prefix lookup work in software installs”, plus `fed521d65`, `4f0665cf5`, `b05ed74cd`, `b17355570`, `df752babc`, `422ec64a6`, `10cd59862`). No commit proposes `--system`. Design docs explicitly choose user scope (`docs/superpowers/specs/2026-12-11-anarchy-design.md:138`, `docs/superpowers/plans/2026-12-11-anarchy-implementation.md:355,360`). Switching to system scope is therefore a new decision, not completion of an existing plan.

### 4.2 Central helper

`anarchy/default/anarchy/installers/_flatpak-common.sh`:

- `:6` `flatpak info --user "$app_id" || flatpak info --system "$app_id"` — detection already handles both scopes.
- `:15-18` adds user Flathub remote when `flatpak` resolves to `/usr/bin/flatpak`, then `flatpak install --user -y flathub "$app_id"`.
- `:24` `flatpak update --user -y "$app_id"`.
- `:30` `flatpak uninstall --user -y "$app_id"`.

Nine installers source it:

- `gaming-battlenet.sh:5`
- `gaming-geforce-now.sh:5` (detect/update/remove only; its NVIDIA `GeForceNOWSetup.bin` at `:15-18` needs separate scope verification)
- `gaming-heroic.sh:5` (also via `gaming-epic.sh:3`)
- `gaming-lutris.sh:5`
- `gaming-retroarch.sh:5`
- `gaming-steam.sh:5`
- `service-1password.sh:5`
- `service-dropbox.sh:5`
- `service-sunshine.sh:5`

### 4.3 Duplicated installers

`anarchy/default/anarchy/installers/editor-vscode.sh` — `:8` dual-scope detect, `:18` user install, `:30` user update, `:34` user remove.

`anarchy/default/anarchy/installers/browser-ladybird.sh` — `:9` dual-scope detect, `:19` user install from `.flatpakref` URL, `:23` user update, `:28` user remove.

`anarchy/default/anarchy/installers/gaming-retroarch.sh:24` — `flatpak override --user --filesystem=xdg-config/retroarch:ro`. Not an app install; decide whether a per-user permission should stay or become a privileged system override.

### 4.4 Router and catalog

`anarchy/bin/anarchy-software`:

- `:35` catalog default `(.scope // "user")`.
- `:154` status default `user`; `:156-163` checks selected scope then opposite scope and reports `installed in <other> scope (catalog uses <scope> scope)`.
- `:229-232` user Flathub remote add + `flatpak install "--${ENTRY_SCOPE:-user}" -y flathub "$ENTRY_REF"`.
- `:274` `flatpak uninstall "--${ENTRY_SCOPE:-user}" -y "$ENTRY_REF"`, deliberately without `--delete-data`.
- `:312` list default `(.scope // "user")`.

`anarchy/default/anarchy/software.json` has 17 entries with `"scope": "user"`: `chromium:42`, `chrome:50`, `brave:58`, `edge:66`, `firefox:74`, `zen:82`, `sublime:132`, `emacs:147`, `opencode-desktop:498`, `bitwarden:576`, `dingtalk:591`, `localsend:619`, `signal:627`, `slack:635`, `wechat:657`, `minecraft:740`, `moonlight:748`. Installer-backed entries have no scope field; their scope is baked into the scripts above.

### 4.5 Updater

`anarchy/bin/anarchy-update-flatpak:27` runs `flatpak update --user -y` unconditionally; `:29-30` runs `flatpak update --system -y` only if system apps exist. After migration, system update should run unconditionally and user update should remain only as a legacy fallback until user installs are gone.

### 4.6 Detection that already handles both scopes — leave alone

- `anarchy/default/anarchy/anarchy-menu.jsonc:284-353,395-445` guards check both `~/.local/share/flatpak/app/<id>` and `/var/lib/flatpak/app/<id>`.
- `anarchy/bin/anarchy-default-browser:48-52` same dual-path check.
- `anarchy/bin/anarchy-menu-share:17`, `anarchy-remove-launcher-entry:106`, `anarchy-launch-browser:28-31` use scope-agnostic `flatpak info`/`run`.
- Detection lines in the helper and the two duplicate installers should remain dual-scope; only install/update/remove/remote-add need scope changes.

### 4.7 Docs and tests

Docs stating user scope is intended:

- `anarchy/manual/17-other-packages.md:3,17`
- `anarchy/manual/22-commercial-apps-services.md:17`
- `anarchy/manual/47-updates.md:14`
- `anarchy/default/agents/skills/anarchy/apps.md:42,46,53`
- `anarchy/docs/update-process.md:6,36,61`
- `anarchy/docs/porting/software-routes.md:3`
- `docs/superpowers/specs/2026-12-11-anarchy-design.md:138`
- `docs/superpowers/plans/2026-12-11-anarchy-implementation.md:355,360`

Tests asserting user scope:

- `anarchy/test/shell.d/software-test.sh:79-88` fake catalog entry hard-codes `"scope": "user"`.
- `anarchy/test/shell.d/software-test.sh:134-140` `test_install_flatpak_user_scope` asserts `flatpak:install --user -y flathub app.zen_browser.zen`.
- `anarchy/test/shell.d/software-test.sh:143-153` asserts user uninstall and no `--delete-data`.
- `anarchy/test/shell.d/software-test.sh:156-164` other-scope status test should still be valid with a system-scope catalog (flip fixture direction).
- `anarchy/test/shell.d/platform-app-hooks-test.sh:52,55,63` asserts Steam `flatpak install/uninstall --user` and ordering.
- `anarchy/test/shell.d/update-sequence-test.sh:95-116` fake flatpak does not assert flags; review anyway.

### 4.8 Privilege and feasibility

Repo rule: `anarchy/default/agents/skills/anarchy/SKILL.md:41,71-91` — use `sudo` when a terminal can prompt (Install menu actions already go through `anarchy-launch-floating-terminal-with-presentation`, e.g. `anarchy-menu.jsonc:284-353`); use `pkexec` only when there is no terminal, with a reason set via `anarchy shell -q anarchy.polkit expect "${cmd[*]}" "reason"` immediately before it. Check `EUID` first and don't wrap commands that elevate themselves (`anarchy/bin/anarchy-dns:62-72` is the repo's `require_root()` pattern).

On this host `flatpak` is installed (`/usr/bin/flatpak`, 1.19.x), `/usr/libexec/flatpak-system-helper` and the polkit policy are present, and a local-active `wheel` rule returns `polkit.Result.YES` for install/uninstall/modify-repo. Both system and user Flathub remotes exist; system has no apps, user has VS Code plus runtimes. Note the tension: `flatpak` does not appear in `images/build_files/packages.sh`, so confirm it comes from the Mink base before relying on it in the image.

### 4.9 Migration plan

- Ship catalog and installer scope as `system`; add `flatpak remote-add --system --if-not-exists flathub ...` with privilege.
- Keep dual-scope detection and both-scope menu guards unchanged.
- For existing user apps: uninstall with `--user` **without** `--delete-data`, then install `--system`; `~/.var/app/<id>` survives.
- Keep `flatpak update --user` in `anarchy-update-flatpak` during transition; drop it once no user apps remain.
- Decide explicitly what to do with `flatpak override --user` for RetroArch and with NVIDIA's `GeForceNOWSetup.bin` scope.
- Add a one-time migration command or document a manual procedure; do not silently leave two copies.

## 5. Bootc-incompatible calls and behavior

### 5.1 Confirmed bootc failures

- **Runtime `/usr` write:** `anarchy/bin/anarchy-install-chromium-claude:20-40` installs JSON with `install -D` into `/usr/share/chromium/extensions` and `/usr/share/microsoft-edge/extensions` after `sudo`/`pkexec`. `/usr` is immutable on bootc; this fails even as root. Move to a mutable location or make it an image-build step.
- **Missing boot cleanup file:** `anarchy/bin/anarchy-sudo-passwordless:31` declares `BOOT_CLEANUP_FILE` under `/usr/lib/tmpfiles.d`, checks it at `:250-256`, and fails closed at `:314-317`. No `anarchy-nopasswd-sudo.conf` exists in repo or `images/build_files/install-desktop.sh`. Add the file to the image or change the cleanup mechanism.
- **Hybrid GPU feature:** `anarchy/bin/anarchy-device-gpu-hybrid:35-37` exits when `supergfxctl` is missing; otherwise writes `/etc/supergfxd.conf` (`:42-54`), enables `supergfxd` (`:54`), rewrites config and system unit paths (`:76-113`), and reboots. `anarchy/default/systemd/system-sleep/force-igpu:12-59` calls `/usr/bin/supergfxctl`. No package and no `supergfxd.service` exist in the image; only `anarchy/default/systemd/system/supergfxd.service.d/delay-start.conf` is shipped, an inert drop-in. Hide/disable the feature or add the package and unit.
- **Camera unit placeholders:** `anarchy/default/systemd/user/anarchy-camera-relay.service:12` and `anarchy-camera-guard.service:14-15` contain `@RELAY_BIN@` and `@GUARD_BIN@`. `images/build_files/install-desktop.sh:113-124` rewrites only `/usr/bin/anarchy-` strings and copies the units verbatim otherwise. `anarchy/bin/anarchy-camera-tuning` generates working units under `~/.config/systemd/user`, but the shipped vendor copies are invalid if enabled directly.
- **Brightness deps:** `anarchy/bin/anarchy-brightness-display-ddc:24,76,174` uses `ddcutil` without a presence guard; `anarchy/bin/anarchy-brightness-display-apple:30,62,102-104` uses `sudo asdcontrol` with no pkexec fallback or reason. Neither binary is in the image recipes.

### 5.2 Legitimate on bootc

- No runtime `dnf`, `rpm-ostree install`, `apt`, `pacman`, or `zypper` calls exist in executable runtime code.
- Writes to `/etc` for local policy are appropriate and persistent: PAM (`anarchy-apply-fingerprint-pam:31-59`, `anarchy-apply-lock:31-75`, `anarchy-security-fingerprint:180-227`), sudoers (`anarchy-sudo-passwordless`), sshd hardening (`anarchy-security-sshd`), sleep config, supergfxd config, systemd overrides.
- Writes under `$HOME`, `$XDG_CONFIG_HOME`, `$XDG_STATE_HOME`, `$XDG_RUNTIME_DIR`, `/tmp`, `/var/lib/anarchy`, `/var/opt` are fine.
- Update path is bootc-native: `anarchy/bin/anarchy-update-image:24-43` uses `bootc upgrade`; `anarchy-update-available:28-39` uses `bootc upgrade --check`; `anarchy-update-restart:23-33` reads `bootc status --format json`.
- `/opt` is migrated by `images/Containerfile:101-118` to `/usr/lib/opt` plus tmpfiles symlink to `/var/opt`; runtime scripts do not write `/opt`.

### 5.3 Privilege-rule gaps

Per `anarchy/default/agents/skills/anarchy/SKILL.md:83-91`, pkexec callers should set a reason. Missing `anarchy shell -q anarchy.polkit expect ...`:

- `anarchy/bin/anarchy-theme-set-browser-policy:69-92`
- `anarchy/bin/anarchy-theme-set-splash-colors:56-72`
- `anarchy/bin/anarchy-apply-fingerprint-pam:12-22`

`anarchy/bin/anarchy-brightness-display-apple:30,62,102-104` uses `sudo` only, which will block/fail when invoked from a GUI or noninteractive context.

## 6. Missing dependencies and optional apps

Image package evidence: `images/build_files/packages.sh` includes `grim slurp wtype pamixer ffmpegthumbnailer ImageMagick qrencode zbar tesseract yt-dlp fastfetch inxi plocate tldr tree-sitter-cli whois lazygit tmux luarocks uv nodejs ruby cmake fakeroot bluez-tools tailscale gvfs-* bsdtar libheif-tools`, `fcitx5*`, hyprpicker, browsers/terminals, etc. `images/build_files/gx-setup.sh` adds only `steam`.

| Dependency | Call sites | Image evidence | Status |
| --- | --- | --- | --- |
| `supergfxctl`/`supergfxd` | `anarchy/bin/anarchy-device-gpu-hybrid:35-68,76-113`, `anarchy-hw-hybrid-gpu:20-31`, `anarchy/default/systemd/system-sleep/force-igpu:12`, menu `:168-169` | No package, no service, only a drop-in | Confirmed missing; feature dead |
| `flatpak` | `anarchy-software:130-171,229-276`, `anarchy-menu-share:14-21`, many installers, catalog | Not in Anarchy image scripts | Must verify against Mink base; everything Flatpak depends on it |
| `mise` | `anarchy-software:156-166,236-242`, `anarchy-update-mise:13-29`, many installers | Config installed at `images/build_files/install-desktop.sh:75-78`; binary not evidenced | Must verify; likely mismatch |
| `jq` | `anarchy-software`, update scripts, weather, bluetooth, menu-share, etc. | Not listed in `packages.sh` | Must verify; high blast radius if absent |
| `ddcutil` | `anarchy-brightness-display-ddc:24,76,174` | Not in `packages.sh` | Confirmed unpackaged; no guard |
| `asdcontrol` | `anarchy-brightness-display-apple:30,62,102-104` | Not in `packages.sh` | Confirmed unpackaged; sudo-only |
| `brew` / linuxbrew | `anarchy-software:109-127,244,283`, `anarchy-update-brew:14-43`, installer scripts | Not packaged; bootstrap via `brew-install` only when interactive | Intentionally optional |
| `easyeffects` | `anarchy-audio-tuning:194-337`, `anarchy-audio-output-sink:47-89` | Not packaged | Defensive/optional; mostly guarded |
| `asusctl` | `anarchy-theme-set-keyboard-asus-rog:8-11` | Not packaged | Guarded optional |
| `localsend` | `anarchy/bin/anarchy-menu-share:14-21`, `anarchy/default/anarchy/software.json:615-622` | Optional Flatpak, not native image | Correct design but inherits Flatpak issues |
| `nm-online`, `fprintd*`, `brightnessctl`, `wl-clipboard`, `pactl`/`wpctl`, `playerctl` | Various runtime calls | Not explicitly in Anarchy packages; may be in Mink base | Needs verification |

`anarchy/default/anarchy/software.json` `manager: "image"` entries (`ghostty`, `foot`, `kitty`, `helium`, `brave-origin`, `nvim`) match packages in `packages.sh` — fine. WIP entries (`hermes`, `nordvpn`) have no operations and are reported as WIP.

## 7. Theme writes and partial application

### 7.1 Where themes actually write privileged state

Contrary to the reported mental model, no theme command writes into `/usr/share/anarchy` or `$ANARCHY_PATH`. The privileged writes are:

- `/etc/chromium/policies/managed/color.json`, `/etc/opt/edge/policies/managed/color.json`, `/etc/brave/policies/managed/color.json` — `anarchy/bin/anarchy-theme-set-browser-policy:23-27,88-120`, guarded by `[[ -d $policy_dir && ! -L $policy_dir ]]` at `:91`.
- `/var/lib/anarchy/login/colors` and `/var/lib/anarchy/login/shutdown.png` — `anarchy/bin/anarchy-theme-set-splash-colors:22,100-114`.
- `/sys/bus/hid/drivers/razerkbd/*/matrix_effect_static` — `anarchy/bin/anarchy-theme-set-keyboard-razer:16-19`, guarded by writability check.

`anarchy/bin/anarchy-theme-set-fcitx5:12,77-79` only reads `/usr/share/fcitx5/themes/default/*.svg` and symlinks into `~/.local/share/fcitx5/themes/anarchy`. `anarchy-theme-set-vscode:203` uses `/usr/bin/cursor` as a command path. `default/helpers/browser-policy.sh:24-27,202-245` contains writes to `/usr/lib/firefox/distribution` and `/opt/zen-browser/distribution`, but those are setup/install helpers and are not called by the theme path (`anarchy-theme-set-browser:6,9,12,17` only uses the managed dirs and hex helper).

### 7.2 Why a theme switch can partially apply

- `anarchy/bin/anarchy-theme-set` has no `set -e`. Failure contract at `:56-64`: “A retint that fails leaves one app on the old colours while the rest of the desktop moved on. The switch itself still succeeded, so this never changes the exit status.” `anarchy/docs/theming.md:45-47` documents this as intentional.
- `run_parallel` at `:56-58` collects failed pids into `FAILED_THEME_COMMANDS`; `report_failed_theme_commands` at `:646-648` only reports them.
- Both privileged writers re-exec hardcoded packaged paths: `anarchy-theme-set-browser-policy:32,68,70` and `anarchy-theme-set-splash-colors:18,54,56`. A checkout without the installed package cannot perform these writes.
- `anarchy-theme-set-splash:13-18` silently exits for non-wheel users; no splash color change and no message.
- Staging errors swallowed: `anarchy-theme-set:428-439` uses `cp -r ... 2>/dev/null`, so a partial theme dir continues to the swap.
- Destructive, non-atomic swap: `anarchy-theme-set:515-516` `rm -rf "$CURRENT_THEME_PATH"` then `mv "$NEXT_THEME_PATH" "$CURRENT_THEME_PATH"`, no rollback. `Color.qml:17` reads `current/theme` as the live palette.
- State files written separately at `:521-535`; `theme.name` and `theme.stamp` can desync. Generation token failure is explicitly treated as “assume latest” at `:522-524`.
- `browser-policy` continues after one browser fails, so Chrome/Edge/Brave accents can disagree. `splash-colors` publishes `shutdown.png` at `:101` before `colors` at `:114`, so `ShutdownCover.qml:16` can show the old image with new colors.
- `anarchy-theme-set-glass:39-41,82-83,128-130` uses in-place `sed`/`truncate`; its status is ignored by `set-templates:489` and then by `theme-set:506`. `anarchy-theme-set-vscode:182-189` uses in-place `sed -i` on settings.json.

### 7.3 State locations that can desync

- `$ANARCHY_PATH/themes/<name>` — read-only source, `/usr/share/anarchy/themes` installed.
- `~/.config/anarchy/themes/<name>` — user-installed source.
- `~/.local/state/anarchy/current/next-theme` — staging.
- `~/.local/state/anarchy/current/theme` — active generated config.
- `theme.name`, `theme.stamp`, `theme.generation`, `theme.fallback`, `theme.fallback-notice` — separate files.
- `~/.local/state/anarchy/current/background`, `~/.local/state/anarchy/theme-backgrounds/<name>`, `~/.cache/anarchy/background-transitions/*`.
- `/etc/.../color.json`, `/var/lib/anarchy/login/{colors,shutdown.png}` — system-level accent.

### 7.4 Tests/docs acknowledging the limitation

- `anarchy/docs/theming.md:45-47` explicitly documents detached retints, “failed retint never changes the exit status”, and generation tokens.
- `anarchy/test/shell.d/theme-set-retint-order-test.sh:160-163,181-183` asserts failed retints are reported but not fatal; `:304-312` asserts token-write failure still retints.
- `anarchy/test/shell.d/theme-set-browser-test.sh:22-28,36-95` stubs the privileged writer.
- `anarchy/test/shell.d/theme-set-splash-test.sh:291-341` tests shutdown.png publishing and the retry marker in a mount namespace.
- `anarchy/test/shell.d/theme-set-budget-test.sh:71-77` stubs sudo/pkexec specifically so tests do not rewrite system policy.
- No test treats “theme succeeded but `/etc`/`/var` accent is stale” as a bug.

### 7.5 Fix direction

- Preflight privileged writability (sudo grant/wheel, policy dirs, `/var/lib/anarchy/login`) before the theme swap; refuse early or write a persistent `theme.partial` marker and notification.
- Publish `current/theme` atomically (generation directory + symlink flip, or at least a retained backup and abort on copy failure).
- Consolidate `name`/`stamp`/`generation`/`fallback` into one atomically written state file, or make their writes transactional.
- Stage all browser policies and splash payloads first, validate all destinations, then publish all or none. Version `colors` and `shutdown.png` with one token.
- Replace in-place `sed`/`truncate` with temp-file + `mv`.
- Keep “a misbehaving app cannot fail the switch” as a design goal; fix visibility and preflight, not by making arbitrary retints fatal.

## 8. Logo, icon font, and screensaver watermark

### 8.1 The “COBOL” glyph

- Font: `anarchy/default/fonts/anarchy/anarchy.ttf` (17,796 bytes, 35 glyphs, cmap format 4). Family name `anarchy`.
- `U+E900` maps to glyph ID 1 (real outline, 7 contours, bbox `64 64 960 960`). Source mark: `anarchy/anarchy-logo.svg`, documented in `anarchy/default/fonts/anarchy/README.md:5`.
- Menu uses `iconFont: "anarchy"` with literal `U+E900` at `anarchy/default/anarchy/anarchy-menu.jsonc:118` (`appearance.branding`) and `:469` (`update.anarchy`). Other Anarchy-branded entries use other PUA codepoints; there are 50 `iconFont` entries.
- Model propagation: `anarchy/shell/plugins/menu/MenuModel.js:28,113,450`. Renderer: `anarchy/shell/plugins/menu/Menu.qml:1623,1665-1672` chooses `altVariant.iconFont || iconFont` and sets `font.family`.
- On this host: `fc-list | rg -i anarchy` returns nothing; `fc-match anarchy` returns Liberation Sans; `fc-match ':charset=e900'` returns JetBrainsMono Nerd Font, where `U+E900` is `dev-cobol` (Nerd Fonts devicon PUA block). That is the exact collision causing the “COBOL” rendering.
- Image installs the font to `/usr/share/fonts/anarchy/anarchy.ttf` via `images/build_files/install-desktop.sh:109`. `anarchy/default/fontconfig/conf.avail/50-anarchy.conf` exists but does not bind the `anarchy` icon family. `anarchy/agents/skills/icon-font.md:55-74` notes fontcache/Qt restart and that an old copy in `~/.local/share/fonts` can win.
- Notifications already special-case the range in `anarchy/shell/plugins/notifications/Delivery.js:55-60`, but still rely on the family name resolving.
- Existing test `anarchy/test/shell.d/menu-test.sh:445-455` only checks that menu codepoints exist in the TTF via `fc-query`; it does not check fontconfig family resolution or render fallback.

Fix options: add a fontconfig alias/binding for `anarchy` plus an image test that `fc-match anarchy` resolves to the installed font, or move Anarchy glyphs outside the Nerd PUA range and update the menu, `Delivery.js`, `icon-font.md`, and any bookkeeping. Prefer keeping a single canonical codepoint set.

### 8.2 The screensaver box

- `burrow/src/options.rs:129-146` selects branding text in this order: `--input PATH`, `~/.config/anarchy/branding/screensaver.txt`, then bundled `include_str!("../assets/screensaver.txt")` at `:145`. Help text at `:177-179`.
- `burrow/assets/screensaver.txt` is a 5-line Unicode box containing the word `anarchy` — the reported “box ass watermark”.
- `anarchy/bin/anarchy-launch-screensaver:1-6` execs `/usr/bin/burrow`; menu and idle hooks call it (`anarchy/default/anarchy/anarchy-menu.jsonc:39,142-143`, `anarchy/shell/plugins/services/idle/screensaver.py`).
- `anarchy/bin/anarchy-branding-screensaver:22-23` reset copies `anarchy/logo.txt` (the real block-letter `ANARCHY` wordmark) into `~/.config/anarchy/branding/screensaver.txt`. So reset gives the intended logo, but the default fallback gives the box.
- `anarchy/bin/anarchy-branding-about:22-23` reset uses `anarchy/icon.txt` (braille Anarchy mark) for About; `anarchy/etc/fastfetch/config.jsonc:5` reads `~/.config/anarchy/branding/about.txt`. About is internally consistent.
- `burrow/README.md:9,22` documents the bundled fallback.
- Tests: `burrow/tests/cli.rs:32,63` pass the bundled box asset as input but do not assert branding semantics; `burrow/benches/render.rs:60` uses it. No test compares fallback with reset, and no test ensures the default is the real logo.

No literal Omarchy watermark asset exists in `anarchy/` or `burrow/`; the intended Anarchy assets are `logo.txt` (wordmark) and `icon.txt` (mark). Fix direction: make burrow's bundled default the real `logo.txt` content (shared source or build-generated `include_str!`), and add a regression test tying fallback to reset. Keep About on `icon.txt`.

### 8.3 Other branding consistency notes

- `anarchy/logo.svg` is the wordmark used by `anarchy/bin/anarchy-theme-bg-generate:9-33` and embedded in `anarchy/default/splash/ui/Logo.qml:4-18`; `anarchy/default/plymouth/logo.png` is the boot raster.
- `anarchy/anarchy-logo.svg` is the mark used as the font glyph source and by agent/backdrop and splash-icon paths.
- Menu root label is `Go` (`MenuModel.js:113`), unrelated to the glyph bug.

## 9. Build-time patching that should be in-tree or upstream

### 9.1 Real patch points

1. **`images/build_files/install-desktop.sh:113-124`** — after copying systemd units, runs `sed -i 's|/usr/bin/anarchy-|/usr/share/anarchy/bin/anarchy-|g' "$installed"`. Source units still contain `/usr/bin/anarchy-*`, e.g. `anarchy/default/systemd/user/anarchy-browser-prewarm.service:15,18`, `anarchy-clock-resync.service:11`, `anarchy-crash-watch.service:14`, `anarchy-recover-internal-monitor.service:8`, `anarchy-sleep-lock.service:17`, `anarchy-tailscale-receive.service:13`, `anarchy/etc/systemd/system/anarchy-high-memory.service:12`, `greetd.service.d/10-anarchy-wait-drm.conf:7`, the four sleep drop-ins, and `wireplumber.service.d/20-anarchy-soundwire.conf:3`. Fix: ship final `/usr/share/anarchy/bin/...` content in-tree, or install stable `/usr/bin/anarchy-*` entrypoints without mutating copied unit text. No runtime script duplicates this rewrite.
2. **`images/Containerfile:28-29`** — `sed -i` on `/usr/lib/os-release` for `NAME` and `PRETTY_NAME`. Fix: ship an Anarchy-owned `os-release` file or use a Mink branding hook.
3. **`images/build_files/install-desktop.sh:69-74`** — appends `pam_env.so conffile=/etc/security/anarchy-ssh-env.conf readenv=0` to Fedora's `/etc/pam.d/sshd` if absent. Order-sensitive and tied to upstream PAM layout. Fix: upstream/Mink composition hook, or consciously own the full file.
4. **`images/build_files/install-desktop.sh:82`** — `git config --system --add include.path "$DEST/config/git/config"` to preserve Mink's Git LFS config. Fix: native git config drop-in if the packaged git supports it.

AGENTS guidance applies: when a package or feature is missing/broken, prefer fixing it upstream (Fedora, Mink, maintainer) and leave the gap visible meanwhile, not paper over it; hardware support belongs to Mink.

### 9.2 Necessary image composition — not patching

Router generation (`install-desktop.sh:20-29`), payload copies (`:14-17,34-39,42-55,57-67,75-101,103-113,125-132`), fontconfig symlink (`:106`), dconf compile (`:89`), sudoers validation (`:98-100`), build-id generation (`:30`), initramfs/dracut composition (`initramfs.sh:17-49`, `images/system_files/shared/usr/lib/dracut/modules.d/90anarchy-splash/module-setup.sh`), SELinux module install (`Containerfile:90`), systemd enable/default (`:93-98`), plymouth default theme (`:132`), `/opt` migration and tmpfiles (`:101-118`), repo cleanup and labels. No patching exists in `packaging/*` or `images/system_files/**` beyond static files.

## 10. `$HOME` seeding and least-home-footprint

### 10.1 Good baseline

The image does not seed `/etc/skel`; `images/build_files/install-desktop.sh:1-7,74-113,149-155` installs system files, and `images/test/image.d/contents-test.sh:63-65,74-77,390` asserts skel stays as the base. Packaged fallbacks already exist:

- Hyprland: `images/system_files/shared/usr/libexec/anarchy/start-hyprland:7-14` uses packaged default when `~/.config/hypr/hyprland.lua` is absent; `anarchy/config/hypr/hyprland.lua:1-7` delegates to packaged default; `anarchy/default/hypr/anarchy.lua:9-45` and `require_optional.lua:1-13` load user overrides.
- Config surface resolver: `anarchy/default/anarchy/config-path.sh:3-33` maps a user override in `${XDG_CONFIG_HOME:-~/.config}` over packaged `$ANARCHY_PATH/config` / `default/xcompose`.
- On-demand editing: `anarchy/bin/anarchy-config-edit:11-31` copies only when the user explicitly customizes; `anarchy-config-reset:12-39` moves the override aside.
- Shell config: `anarchy/bin/anarchy-shell-config:5-30,71-85` uses packaged default until mutated.
- XCompose: `anarchy/default/hypr/envs.lua:26-35`, `anarchy/bin/anarchy-restart-xcompose:32-43` prefer existing `~/.XCompose`, else packaged default.

### 10.2 What still gets seeded

First-run / genuine user state (keep):

- `~/.local/state/anarchy/first-run.log`, `~/.local/state/anarchy/done/first-run-user` — `anarchy/bin/anarchy-provision-first-run:38-47,93-97`, `anarchy-done:14-36`.
- `~/.local/state/anarchy/next-boot/<cmd>` — `anarchy/bin/anarchy-provision-next-boot:20-45`, queued by `anarchy-security-ssh-agent:124-129`.
- `~/.config/environment.d/95-ssh-tpm-agent.conf`, `~/.config/systemd/user/ssh-tpm-agent.service.d/10-anarchy.conf` — `anarchy-security-ssh-agent:10-11,58-79,94-101`, generated per-user session state.
- `~/.ssh/config` edits/backups, `~/.local/share/keyrings/*` — genuine user secrets/config.
- `~/.config/pipewire/anarchy-speaker-tuning.conf*`, `~/.config/systemd/user/anarchy-speaker-tuning.service` — `anarchy-audio-tuning:15-37,300-402`.
- `~/.config/anarchy/camera-relay.env`, `camera.conf`, `~/.config/systemd/user/anarchy-camera-{relay,guard}.service` — `anarchy-camera-tuning:17-31,120-169,238-369`.
- Theme state/cache: `~/.local/state/anarchy/current/*`, `theme.name`, `theme.stamp`, `theme.generation`, `theme.fallback*`, `background` link, `~/.local/state/anarchy/theme-backgrounds/*`, `~/.cache/anarchy/background-transitions/*` — `anarchy-theme-set:13-25,102-143,166-241,428-556`, `anarchy-theme-ensure:11-189`.
- `~/.config/btop/themes/current.theme` symlink — `anarchy-theme-ensure:174-183`.
- `~/.local/state/anarchy/icons.name`, `icons.revision`, `current/icons/*`, hicolor symlinks — `anarchy-icons-set:11-48`, `anarchy-theme-set-icons:11-141`.

Verbatim system-default copies (candidates to stop):

- `anarchy/bin/anarchy-refresh-applications:6-16` copies region launchers into `~/.local/share/applications`; called by `anarchy-region-set:80`. The same files are already installed to `/usr/share/applications` by `images/build_files/install-desktop.sh:149-155`. HOME copies shadow atomic updates. Highest ROI to remove.
- `anarchy/bin/anarchy-refresh-hyprland:7-19` full-copies Hyprland defaults into `~/.config/hypr`; redundant with packaged fallback. Also seeds `~/.local/state/anarchy/toggles/hypr/flags.lua` at `:17-18`, freezing toggle defaults.
- `anarchy/bin/anarchy-refresh-config:45-58` and wrappers `anarchy-refresh-chromium:6`, `refresh-tmux:7-10`, `refresh-shell:9-15`, `refresh-hyprsunset:7-12`, `refresh-herdr:5` fork packaged defaults into HOME.
- Generated tuning units/fragments under `~/.config/pipewire` and `~/.config/systemd/user` survive image updates and need migration logic; already partially mitigated by stale-path cleanup in `anarchy-audio-tuning:34-37,236-267`.

Keep as user-owned: `shell.json` (only on mutation/reset), hooks, branding overrides, user-installed themes/icons, agent defaults/accounts, SSH/keyring, clipboard/battery/crash/drive-password state.

Tests encoding current behavior: `anarchy/test/bootc-vm.d/session-test.sh:140,174`, `anarchy/test/shell.d/launchers-test.sh:17-33`, `theme-staging-test.sh:330-405`, `dock-test.sh:272-377`, `config-test.sh`, `acceptance.d/menu-test.sh:7-8`, `runtime-smoke-test.sh:641-790`, `security-ssh-agent-test.sh:70,135-139`, `audio-pactl-test.sh:313-456`.

## Consolidated fix plan

Atomic commits, each leaving the tree working and tests no worse:

1. **Branding — icon font:** register/bind the `anarchy` family or move glyphs out of the Nerd PUA block; update menu, `Delivery.js`, `icon-font.md`; add image/fontconfig regression test and visual verification.
2. **Branding — screensaver:** make burrow's bundled fallback the real Anarchy wordmark; add test tying fallback to `anarchy-branding-screensaver reset`.
3. **Flatpak system scope:** helper, duplicate installers, router, catalog, updater; add privilege path following `SKILL.md`; update docs and tests; add migration command or documented procedure. Keep dual-scope detection.
4. **Bootc correctness:** move the Chromium Claude extension writer out of `/usr`; ship the tmpfiles cleanup file; hide or package the hybrid-GPU feature; replace camera unit placeholders; guard/package `ddcutil` and `asdcontrol`; add pkexec reasons.
5. **Build-time patch removal:** ship final systemd unit content, owned `os-release`, handle sshd PAM and git config without mutating upstream-owned files.
6. **Least `$HOME` footprint:** stop launcher and Hyprland default copies; make `refresh-config` an explicit fork action rather than a default seed; keep user state/settings.
7. **Theme atomicity and visibility:** preflight privileged writes, atomic publish/state, persistent partial marker and notification; keep nonfatal retint semantics.
8. **Path/metadata hygiene:** fix host-script `ANARCHY_PATH` derivation, `shell.qml` shellDir diagnostic, `GROUP_DESCRIPTIONS`, clipboard `$0` labels, and decide on the legacy webapp matcher.

## Verification notes

- Run focused suites for the area changed, writing full output to a log file: `bash test/shell.d/<area>-test.sh >/tmp/<area>.log 2>&1`. Do not pipe runs through `grep`/`head`/`tail`.
- Relevant files: `software-test.sh`, `platform-app-hooks-test.sh`, `update-sequence-test.sh`, `menu-test.sh`, `theme-set-*.sh`, `launchers-test.sh`, `audio-pactl-test.sh`, `security-ssh-agent-test.sh`, `burrow` CLI tests, and image `contents-test.sh`.
- Run `./test/all` once at the end only if shared code changed; compositor tests in nested Hyprland or a disposable VM, never on the live desktop.
- Visual changes (font glyph, screensaver, theme) need running-UI verification per `anarchy/agents/skills/visual-verification.md`.

## Caveats and open questions

- Mink base contents are not fully visible from this repo. `flatpak`, `mise`, `jq`, `brightnessctl`, `wl-clipboard`, `pactl`/`wpctl`, `playerctl`, `nm-online`, and `fprintd` must be verified against the actual image before declaring them missing rather than merely absent from Anarchy recipes.
- The system-scope Flatpak decision is new; this audit assumes the user's stated intent that `--user` is unwanted for Anarchy-provided installs.
- Font resolution was observed on this development host, not inside a booted Anarchy image. The image does install `anarchy.ttf`; the regression to add is family resolution, not just file presence.
- NVIDIA `GeForceNOWSetup.bin` and `flatpak override --user` for RetroArch need explicit scope decisions during the Flatpak migration.
- Legacy `anarchy-webapp-handler` matching and manual `/usr/share/anarchy` fallbacks are judgment calls: some are deliberate bootstrap/security contracts, not accidental staleness.
