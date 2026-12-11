# File layout

How `anarchy/` is organized and where everything ends up on an installed
system.

## Mental model

Two Arch packages are built from this one repo (PKGBUILDs live in the
separate `anarchy-pkgs` repository, under `pkgbuilds/`):

- **`anarchy`** — runtime binaries (`bin/`, including `bin/anarchy-dev-*`),
  install/finalize scripts (`install/`), migrations, themes, and the
  Quickshell desktop (`shell/`). Depends on `anarchy-settings`.
- **`anarchy-settings`** — everything that has to be on the target *before*
  the anarchy package installs (specifically before `useradd -m` and the
  limine bootloader install): all `/etc/skel/**`, `/etc/` drop-ins,
  package-owned system files under `/usr/share` and `/usr/lib`, fonts,
  plymouth theme, boot splash hook and branding. Also ships the three debug binaries
  (`anarchy-debug`, `anarchy-debug-idle`, `anarchy-upload-log`) needed by
  the live ISO env.

Two other packages live in `anarchy-pkgs` but stand alone:
`anarchy-keyring` (GPG keys for pacman) and `anarchy-nvim` (the Neovim
setup; independently seeds `/etc/skel`).

Some trees ship in neither package and exist only in the repo: `manual/`
(user manual chapters), `agents/skills/` (contributor task guides), `docs/`,
`test/`, and `plans/`.

Three layers populate `$HOME`:

1. **Seed** — `anarchy-settings` ships static defaults to `/etc/skel/`.
   Arch's `useradd -m` copies that tree into a new user's `$HOME` at user
   creation. This is the only mechanism that touches a brand-new user's home
   for these files.
2. **Finalize** — `anarchy-provision-user` (routed as `anarchy finalize
   user`) runs once per user and handles the things `/etc/skel` can't do
   because they need `$HOME` expansion, the live `$ANARCHY_PATH`, or runtime
   detection of system state.
3. **Resync** — `anarchy-reinstall-configs` is the explicit, destructive
   command for an existing user to clobber their configs back to shipped
   defaults.

`/etc/skel` only fires at user creation. Existing users picking up new
defaults must use the resync command.

Deferred-provisioning installs (`anarchy-apply-system --defer-provisioning`)
create no user at all: the ISO leaves `/var/lib/anarchy/provisioning/pending`
behind, which arms `anarchy-provision-owner.service` (shipped from
`install/provisioning/`, alongside the factory-reset finish unit and
`setup-form.sh`). On first boot `bin/anarchy-provision-owner` creates the
user on tty1 and runs the finalize step itself.

An ISO built for an OEM (`anarchy-iso-make --oem-config`) also leaves `/etc/anarchy/oem/`: `oem.json` (`name`, and optionally `tagline`, `color` and `eula_title`), `logo.txt` and `eula.txt`. `install/provisioning/oem.sh` reads them for `anarchy-provision-owner`, which opens on the OEM's logo, tagline and colour in place of Omarchy's, keeps Omarchy's logo through the steps of the form, and under the OEM's again asks for the agreement as its last question, before it creates anything. A logo in braille dots has them drawn into the console font by `console-font.py` while those two screens are up; whose agreement was accepted, by whom and when goes to `/var/lib/anarchy/oem/eula-accepted.json`. The directory is part of the factory snapshot, so the owner after a factory reset is asked again.

On an encrypted install `anarchy-provision-owner` then re-keys LUKS from the staged install key to the owner's password through `default/helpers/luks-rekey.sh`, which journals each step (phase and slot numbers, never keys) in `/var/lib/anarchy/provisioning/luks-rekey.state` so an interrupted first boot resumes. Setup finishes only once the staged key opens nothing, and removes the journal with `pending`, so a retry after the staged key is retired must use the password the disk holds. On a platform whose boot package owns the boot chain, the check before the owner form, the boot-time unlock and the record of the kept key slot go through `anarchy-lifecycle-dispatch`. See [lifecycle-dispatch.md](lifecycle-dispatch.md).

`anarchy-drive-password` reuses those journal helpers when the owner changes the password of the disk holding `/`: it changes the LUKS key and confirms the new key opens the disk and the old one no longer does. With `--login` (_Update > Password_ in the menu) it then sets the login password to the new one, and to the password a rerun settles the disk on; the journal stays in phase `login` until that succeeds, so any later run finishes it. The root password is always left alone. `~/.local/state/anarchy/drive-password.state` records the disk's UUID, the key slots and the phase (never a password) until the change is confirmed and its slot recorded, and the next run finishes an interrupted change with whichever of the old or new password the disk opens with.

Prebuilt images are set up away from the machine they will run on, so their hardware setup waits for that machine. The builder writes a root-owned manifest, `/var/lib/anarchy/image/target` (`format=1`, `platform=<anarchy-hw-platform value>`), before `anarchy-apply-system`. While it exists, `anarchy-apply-hardware` runs no hardware leaf: it queues each one in `/var/lib/anarchy/image/deferred-steps` and arms `anarchy-provision-hardware.service` (shipped from `install/provisioning/`). On the machine's first boot, before owner setup and the login screen, `bin/anarchy-provision-hardware` renames the manifest to `target.booted` and runs the queue in order, dropping each step that succeeds. Before the first step it makes the machine's own pacman keyring when the build asked for one (`/var/lib/anarchy/image/pacman-keyring`, which install finalization writes on aarch64 platforms other than Apple Silicon instead of running `pacman-key --init`, so no two machines share a master key). A failed step stays queued for the next boot. It refreshes no package databases: the image carries its sync databases and every package its queued steps install, so the queue runs offline (the image build checks that it carries them; a step whose package is missing stays queued). Once the queue is empty it rebuilds the initramfs if a step changed its inputs (the mkinitcpio configuration, module options in `/etc/modprobe.d/` and `/usr/lib/modprobe.d/`, or the kernel command line in `/etc/default/limine` and `/etc/limine-entry-tool.d/`, or on systemd-boot in `/etc/kernel/cmdline` and `/etc/cmdline.d/`) or asked for the rebuild (`/var/lib/anarchy/image/boot-rebuild`), and disables the service; the unit file stays, so a start job already queued is skipped on the emptied queue rather than failed. A platform's own first boot may run `anarchy-provision-hardware` itself: runs are serialised, and it exits 75 when a step or the keyring failed and stays queued, and 1 when it refused to run (an untrusted manifest or queue) or the final rebuild failed, which the next run retries. Steps know they run on an image's first boot from `ANARCHY_IMAGE_DEFERRED_HARDWARE=1` (Bluetooth starts its service there, since boot already brought up its target). `install/helpers/image-target.sh` holds the contract. Root always uses these fixed paths; no environment variable turns a live system into an image build.

Current generated theme state lives under
`~/.local/state/anarchy/current/`. Keep `~/.config/anarchy/` for files a user
may intentionally version in a dotfile manager, such as user themes, hooks,
shell layout, plugins, and themed template overrides.

## Build-time map (repo → installed paths)

```
anarchy/                            built into          installed at
─────────────────────────           ──────────────      ────────────────────────────────────

bin/anarchy-*                  ──►  anarchy             /usr/bin/anarchy-*
                                                        (and symlinks in /usr/share/anarchy/bin/)
bin/anarchy-debug,
bin/anarchy-debug-idle,
bin/anarchy-upload-log         ──►  anarchy-settings    /usr/bin/  (needed before anarchy is installed)

default/libalpm/hooks/*.hook
                                ──►  anarchy             /usr/share/libalpm/hooks/*.hook
default/polkit/*.policy        ──►  anarchy             /usr/share/polkit-1/actions/*.policy

install/**                     ──►  anarchy             /usr/share/anarchy/install/
migrations/**                  ──►  anarchy             /usr/share/anarchy/migrations/
themes/**                      ──►  anarchy             /usr/share/anarchy/themes/   (stills, intros and loops ship from anarchy-themes-backgrounds, -intros and -loops)
icons/**                       ──►  anarchy             /usr/share/anarchy/icons/    (icon sets, see theming.md "App icons")
shell/**                       ──►  anarchy             /usr/share/anarchy/shell/
version                        ──►  anarchy             /usr/share/anarchy/version
                                                        + /etc/skel/.local/state/anarchy/migrations/*

config/**                      ──►  anarchy-settings    /etc/skel/.config/**         (seeds new users)
                                                        /usr/share/anarchy/config/** (resync source)
etc/fastfetch/config.jsonc     ──►  anarchy-settings    /etc/fastfetch/config.jsonc
etc/xdg/kitty/kitty.conf       ──►  anarchy-settings    /etc/xdg/kitty/kitty.conf
etc/xkb/{rules/evdev,symbols/anarchy}
                               ──►  anarchy-settings    /etc/xkb/                    (Shift + Caps Lock compose option)

applications/*.desktop         ──►  anarchy-settings    /etc/skel/.local/share/applications/
                                                        /usr/share/anarchy/applications/
default/applications/*.desktop
                                ──►  anarchy-settings    /usr/share/anarchy/default/applications/
                                                        (optional and legacy launcher templates)
applications/icons/*           ──►  anarchy-settings    /usr/share/icons/hicolor/{48,256,scalable}/apps/

etc/**                         ──►  anarchy-settings    /etc/**           (drop-ins we own outright)
  ├─ initcpio/{install,hooks}/anarchy-splash             (the boot splash; mkinitcpio reads /etc/initcpio)
  ├─ mise/conf.d/anarchy.toml
  ├─ NetworkManager/, sudoers.d/, sysctl.d/, tmpfiles.d/,
  │  profile.d/anarchy.sh, …                            (a summary — `ls etc/` for the full ~17-entry tree)
  └─ security/faillock.conf,
     cups/cups-browsed.conf, plymouth/plymouthd.conf    /usr/share/anarchy/etc-overrides/
                                                          → /etc/* (post_install cp -f, see below)

default/**                     ──►  anarchy-settings    /usr/share/anarchy/default/
  ├─ bash/env-bootstrap                                 /usr/share/anarchy/default/bash/env-bootstrap
  │                                                       (sourced by every shell/session entry point; see "Env bootstrap")
  ├─ bashrc                                             /usr/share/anarchy/etc-overrides/dot.bashrc
  │                                                       → /etc/skel/.bashrc (post_install cp -f)
  ├─ hypr/toggles/*.lua (flags,
  │    single-window-aspect-ratio, window-no-gaps)      /etc/skel/.local/state/anarchy/toggles/hypr/
  ├─ nautilus-python/extensions/*.py                    /etc/skel/.local/share/nautilus-python/extensions/
  ├─ uwsm/env.d/10-anarchy                              /usr/share/uwsm/env.d/
  ├─ environment.d/*.conf                               /usr/lib/environment.d/
  ├─ fontconfig/conf.avail/50-anarchy.conf              /usr/share/fontconfig/conf.avail/
  │                                                       + symlink /etc/fonts/conf.d/50-anarchy.conf
  ├─ xdg-terminal-exec/*.list                           /usr/share/xdg-terminal-exec/
  ├─ applications/mimeapps.list                         /usr/share/applications/mimeapps.list
  ├─ systemd/user/*.service                             /usr/lib/systemd/user/
  ├─ systemd/user/app.slice.d/10-oomd.conf              /usr/lib/systemd/user/app.slice.d/
  ├─ systemd/user/wireplumber.service.d/10-anarchy-camera-access.conf  /usr/lib/systemd/user/wireplumber.service.d/
  ├─ systemd/user/wireplumber.service.d/20-anarchy-soundwire.conf      /usr/lib/systemd/user/wireplumber.service.d/
  ├─ systemd/system-sleep/anarchy-sleep-stats           /usr/lib/systemd/system-sleep/
  ├─ systemd/system-sleep/unmount-fuse                  /usr/lib/systemd/system-sleep/
  ├─ systemd/zram-generator.conf.d/90-anarchy.conf      /usr/lib/systemd/zram-generator.conf.d/
  ├─ systemd/timesyncd.conf.d/10-anarchy.conf          /usr/lib/systemd/timesyncd.conf.d/
  ├─ fonts/anarchy/anarchy.ttf                          /usr/share/fonts/anarchy/
  ├─ splash/                                            /usr/share/anarchy/default/splash/
  │                                                       (boot splash, built into the initramfs by
  │                                                        etc/initcpio/; and the greetd login screen)
  ├─ wayland-sessions/anarchy.desktop                   /usr/local/share/wayland-sessions/
  └─ plymouth/                                          /usr/share/plymouth/themes/anarchy/

logo.{txt,svg}, icon.{txt,png}  ──► anarchy-settings    /usr/share/anarchy/  (resync source)
                                                        /usr/share/pixmaps/anarchy.png
                                                        /usr/share/icons/hicolor/256x256/apps/anarchy.png
                                                        /etc/skel/.config/anarchy/branding/{about,screensaver}.txt
```

The hardware-conditional `force-igpu`, `anarchy-intel-lpmd-wake-boost`, and `keyboard-backlight` sources also live under `default/systemd/system-sleep/`, but their setup commands publish root-owned copies only on machines that need them; they are not installed by `anarchy-settings`.

### Platform root

A platform's runtime package adds its desktop files under a fixed root that only the one installed platform package owns. Omarchy ships nothing there, and a missing root or file means no platform additions. No environment variable moves it; tests reach fixtures through test-only seams, never through a desktop session's environment.

```
/usr/share/anarchy-platform/
  displays.conf                backlight and DDC hints for the display commands (below)
  key-names                    "<keysym> <name>" lines the keybindings menu shows in place of keysyms
  display-cutouts.json         camera cutouts the top bar keeps out of (see anarchy-shell.md)
  keyrings                     signing keyring packages of the repositories the platform adds, one per line
  audio.json                   audio processing nodes the audio panel and microphone widget leave out (below)
  fingerprint-readers          readers the kernel drives without USB, and the file that shows each one is usable (below)
```

`anarchy-update-keyring` refreshes each installed package `keyrings` names (`#` comments and blank lines skipped, and a line that isn't a `*-keyring` package name skipped with a warning; an installed keyring that no configured repository carries once the databases are synced is skipped with a warning too) along with Arch's, before the system upgrade, installing any newer version the repository has, so a key rotation in the platform's own repository never fails that upgrade's signature checks. No platform names one today.

#### Display hints (`displays.conf`)

`anarchy-hw-display` picks the built-in panel's backlight by name (`gmux_backlight`, then `amdgpu_bl*`, `intel_backlight`, `acpi_video*`, else the first one listed, never a T2 Touch Bar's `appletb_backlight`), and `anarchy-brightness-display` probes every external monitor over DDC. Where a platform's names or display driver differ, its platform package says so in `/usr/share/anarchy-platform/displays.conf`; Omarchy ships none, and without it both behave as above. One directive per line, whitespace-separated; blank lines, whole-line `#` comments, unknown directives, and lines with a wrong word count or a name that is `.`, `..` or has a `/` are ignored:

- `backlight-skip <glob>`: a `/sys/class/backlight` name (a shell glob) that never drives the built-in panel, such as a Touch Bar's. It is never picked, not even when a later directive or the built-in order names it.
- `backlight-prefer <name>`: the built-in panel's backlight, a literal name, tried after `gmux_backlight` and before the GPU and ACPI ones, in file order.
- `ddc-require-connector-ddc`: the display driver registers no DDC channel, so a probe would only walk unrelated I2C buses. An external monitor (other than an Apple Studio or XDR Display, which `anarchy-brightness-display-apple` drives with asdcontrol) is probed only when its DRM connector has a `ddc` node (`/sys/class/drm/card*-<connector>/ddc`); otherwise it gets no DDC or backlight control, and the built-in panel is never dimmed in its place.

No environment variable moves the file: these commands also run under `sudo` and from the brightness keys. Their tests (`test/shell.d/hw-display-test.sh`, `test/shell.d/brightness-display-test.sh`) run a copy rewritten to read a fixture in its place.

#### Fingerprint readers (`fingerprint-readers`)

`anarchy-hw-fingerprint` finds USB readers by their product string or vendor. A reader the kernel drives some other way is named by the platform package in `/usr/share/anarchy-platform/fingerprint-readers`; Omarchy ships none. Each line is an absolute path, a shell glob, then the value that file reads once the reader is usable; the reader is present when any file the glob matches reads that value. The value must be the file's whole content, not part of it. Three details decide a match: the file's trailing newlines are dropped before comparing (sysfs ends every value with one), fields are split on whitespace (so neither the glob nor the value can contain a space), and the file is read as the user running the check, the session user, so it must be readable by that user and not only by root. Blank lines, whole-line `#` comments, relative paths and lines with a missing or extra word are ignored. A platform file never hides a USB reader: when no platform-named file matches, the USB scan still runs.

The rest of the fingerprint path is the same for every reader: the setup's first-run invitation follows `anarchy-hw-fingerprint`, so it reaches a machine once its platform's reader is usable or can be turned on, and `anarchy-security-fingerprint` installs `libfprint-git`, runs the platform's `enable-fingerprint` hook (a no-op where there is none) and enrolls. On the desktop that command summons the fingerprint panel, which does the same through `anarchy-setup-security-fingerprint-enroll` and leaves the hook, which asks on a terminal, to `anarchy-security-fingerprint --terminal`. Removal (`anarchy-security-fingerprint --disable`) authenticates `sudo` in view, then deletes the user's prints through `fprintd-delete` while fprintd still runs, since a match-on-chip reader (a Mac's Touch ID among them) keeps them in the device too; a delete that fails, or finds no reader, is reported and doesn't stop the removal. It runs `disable-fingerprint` before the packages go. Setup can only enroll a platform's reader once that package carries its driver; for a Mac's Touch ID that is the aarch64 build from omacom/omarchy-pkgs#806. `test/shell.d/hw-fingerprint-test.sh` runs a copy rewritten to read a fixture in place of the file.

#### Audio hints (`audio.json`)

The audio panel lists every output, input and playback stream PipeWire has, and the microphone widget counts every recording as the microphone in use (the shell's own level meters never count). A platform whose audio runs through its own processing (DSP filter graphs in front of raw devices, say) has nodes that are neither devices nor apps, and its platform package names them in `/usr/share/anarchy-platform/audio.json`; Omarchy ships none, and without it nothing is left out.

```json
{
  "hidden": ["<pattern>", "..."],
  "replaced": [{ "node": "<pattern>", "by": "<pattern>" }]
}
```

A pattern is a JavaScript regular expression matched against a whole `node.name`. A `hidden` node is never listed as an output, an input or an app stream, unless it is the current default output or input (so the panel always shows what's in use), and never lights the microphone widget; a `replaced` node is left out only while a node matching `by` exists (a mono processed microphone behind a stereo copy of it, say). Missing or malformed JSON means no hints, and an invalid pattern or entry is skipped. The shell reads the file at that fixed path, which no environment variable moves (`shell/Commons/AudioNodes.qml`), and `test/shell.d/audio-test.sh` covers the parsing.

A virtual source (an `Audio/Source/Virtual`, such as EasyEffects' or a platform's microphone mapping) needs no hint: Quickshell leaves it untyped, so the panel and widget set its volume and mute through `wpctl` (`shell/Commons/UntypedInput.qml`, one `pactl subscribe` for the whole shell), shows no level meter for it (Quickshell's peak monitor takes typed nodes only), and the panel lists it because PulseAudio does (`anarchy-audio-sink-availability sources`).

### Why `etc-overrides/` exists

Some files under `/etc/` (`.bashrc` in `/etc/skel`,
`security/faillock.conf`, `cups/cups-browsed.conf`, `plymouth/plymouthd.conf`)
are owned by upstream Arch packages, so we can't install over them via pacman
without a file conflict. Instead their sources (under `etc/` in the repo;
`.bashrc` from `default/bashrc`) ship at
`/usr/share/anarchy/etc-overrides/` and the `anarchy-settings` `post_install`
/ `post_upgrade` scriptlet `cp -f`'s them into place.

Tradeoff: user edits to those files get clobbered on every `anarchy-settings`
upgrade. This is documented in the PKGBUILD.

## Locate indexing

`default/systemd/system/plocate-updatedb.service.d/10-anarchy.conf` ships through `anarchy-settings` to `/usr/lib/systemd/system/plocate-updatedb.service.d/10-anarchy.conf`. It replaces the existing service's `ExecStart` with `updatedb --prune-bind-mounts=no --add-prunepaths=/.snapshots`, keeping Btrfs subvolume mounts searchable and excluding Snapper snapshots. The upstream service retains its timer, resource limits, and sandbox; Omarchy's existing AC-power condition still applies.

`/etc/updatedb.conf` remains owned by plocate and is never rewritten by Omarchy. The command-line options override bind-mount pruning and add to the administrator's existing path exclusions. AUR package refreshes pass the same options directly because an explicitly requested refresh should work on battery. A fresh install builds no database: the timer is `Persistent`, so the first run comes soon after first boot, once on AC power.

Arch's systemd package hook reloads units when the vendor drop-in is installed or upgraded. The settings package containing the drop-in must ship alongside the runtime package that removes the old configuration helper and migration. Pacman removes those retired files; no new state migration is needed. A running indexer finishes with its original options, and subsequent service starts use the drop-in. For an immediate local test after installing the packages, restart `plocate-updatedb.service` while connected to AC power.

## Env bootstrap (`default/bash/env-bootstrap`)

Single source of truth for `ANARCHY_PATH` and dev-link-aware `PATH`. It:

- Sources `/etc/anarchy.conf` (written by `anarchy-dev-link`, reset to the
  package path by `anarchy-dev-unlink`) if present; otherwise forces
  `ANARCHY_PATH=/usr/share/anarchy` so a stale inherited value can't survive
  an `anarchy-dev-unlink`.
- Prepends `$ANARCHY_PATH/bin` to `PATH` **only when** `ANARCHY_PATH` is
  not `/usr/share/anarchy`. On a production install the binaries are
  already on `PATH` as `/usr/bin/anarchy-*` via the `anarchy` package.
- Prepends `~/.local/state/anarchy/agent-accounts/bin` so subscription account dispatch runs before inherited tool binaries (and drops mise's old `command-wrappers/bin` that did this once), puts mise's shims just ahead of the system directories, so login shells and SSH commands run the versions pinned with mise over system copies as the uwsm session does, while in a login shell directories a parent put first keep their place, and appends `~/.local/bin`. SSH commands that run no shell setup get the same order from the PAM PATH line `install/config/ssh-command-path.sh` writes. The directory holds a dispatcher for each of `claude`, `codex` and `grok` that is installed, which `anarchy-agent-account-dispatch` writes when an agent is installed or removed through Omarchy. Each invocation resolves the selected account through `anarchy-agent-account-exec`, while an explicit provider home takes precedence. Claude sessions all start in `~/.claude`, which holds the active account's login; the others wait in their own homes (Main's in `accounts/claude/.primary`), and switching moves logins between them under Claude Code's own lock directories, so running sessions re-read the new login on their next message. Codex and Grok credentials and running sessions remain in their original account homes.
- Appends `/opt/rocm/bin` and sets `ROCM_PATH` when ROCm is installed, as rocm-core's `/etc/profile.d/rocm.sh` does for login shells only; AMD machines get its GPU tools (`rocminfo`, `amd-smi`, `rocm-smi`) by default.

Sourced by every entry point that needs the env set:

```
/etc/profile.d/anarchy.sh                      (system login shells)
/etc/skel/.bashrc                              (interactive shells)
/usr/share/uwsm/env.d/10-anarchy               (Hyprland session via uwsm)
/usr/share/anarchy/default/bash/envs           (SSH / non-login bash)
```

Idempotent — safe to source more than once in the same shell.

`PATH` covers everything the user runs, but not `sudo`, which resolves command
names against `secure_path` from `/etc/sudoers`. So `anarchy-dev-link` also
writes `/etc/sudoers.d/anarchy-dev-path`:

```
Defaults secure_path="<checkout>/bin:/usr/local/sbin:/usr/local/bin:/usr/bin"
```

Without it, `sudo anarchy-*` fails for a command the package has not shipped
yet and silently runs the packaged copy of one it has. The drop-in is validated
with `visudo -c` before install and removed by `anarchy-dev-unlink`; unlike
`/etc/anarchy.conf`, it takes effect without a reboot.

Factory reset is an exception: it always self-elevates through `/usr/bin/anarchy-system-factory-reset` and refuses a checkout copy that differs from the installed command, including when invoked with `sudo`. Install the matching package before resetting so a newer checkout cannot silently hand off to older account-scrubbing code.

## Runtime finalization (`anarchy-provision-user`)

Runs once per user. It does **not** copy `~/.config/**`, `~/.bashrc`,
`flags.lua`, or the nautilus extensions — `/etc/skel` already seeded those.
It only does the things `/etc/skel` can't:

- Skill symlinks into `~/.agents/skills/<name>`, `~/.claude/skills/<name>`, `~/.codex/skills/<name>`, `~/.pi/agent/skills/<name>`, `~/.gemini/config/skills/<name>` (Antigravity), `~/.hermes/skills/<name>`, and each existing `~/.hermes/profiles/*/skills/<name>` → `$ANARCHY_PATH/default/agents/skills/<name>`, looping over every skill directory there (such as `anarchy` and `anarchy-diagnose-crash`) so new skills need no edit. Symlinks (not copies) so `anarchy dev link` against a dev checkout repoints them correctly. Hermes profile dirs are only linked when they already exist — provision does not create Hermes profiles.
- `xdg-user-dirs-update` (Templates/Public/Desktop folded back into `$HOME`)
  and `~/.config/gtk-3.0/bookmarks` (needs `$HOME` expansion).
- Hyprland's package-owned default input reads `XKBLAYOUT` / `XKBVARIANT`
  from `/etc/vconsole.conf`; no per-user Hyprland config rewrite is needed.
- `xdg-settings set default-web-browser chromium.desktop` (XDG-aware paths).
  Mail links go to HEY because its launcher declares the `mailto` handler, so
  a region without HEY has none.
- `anarchy-refresh-applications` (composes generated `.desktop` launchers).
- Sources `install/user/all.sh` — theme, chromium, git, xcompose, mise,
  keyring, per-user hardware quirks (asus mic/mixer, framework f13 audio, …).
- On `--first-install`, marks every shipped user migration as already applied
  for the freshly-created user.

Idempotency marker: `~/.local/state/anarchy/done/finalize-user`, managed
by `anarchy-done`.

The ISO calls it as `anarchy-provision-user --force --first-install` in the
target chroot as the install user, after `anarchy-apply-system` has finished
the root-side work. `anarchy-provision-owner` makes the same call (with
`ANARCHY_SETUP_CONTEXT=provision-owner`) when it creates the user during
deferred first-boot provisioning.

## Migrations (`anarchy-migrate`)

See [`migrations.md`](../agents/skills/migrations.md) for the full migration model, authoring
guidelines, and troubleshooting notes.

Omarchy migrations live in `migrations/*.sh` and run per-user through
`anarchy-migrate`. Completion state lives in
`~/.local/state/anarchy/migrations/`, so every user gets a chance to run every
migration. Migrations run as the user; privileged work should invoke the
appropriate helper or privilege prompt. Migrations must be idempotent;
machine-wide repairs should no-op when another user already applied them.

Each graphical user has `anarchy-migrate-notify.service`, started once per login
through `WantedBy=graphical-session.target` and ordered after that target so
notification actions can safely launch through UWSM. The `anarchy-pkgs`
PKGBUILD has shipped `anarchy-update-user-notify.service` as a symlink onto
it, so users enabled under the old unit name keep working before they reach
migration `1785095882`.
It runs `anarchy-migrate-notify` as
that user, which checks `anarchy-migrate --pending`. If this user has missing
migration state, it shows a notification that opens a terminal for
`anarchy-migrate`. The notifier never runs migrations in the background.

Login is the only trigger. Nothing watches the packaged migration directory: a
watcher cannot tell a bypassed `pacman -Syu` from the package transaction inside
a normal `anarchy update`, so it notified about migrations that `anarchy-migrate`
was already applying in the visible update terminal.

`anarchy-migrate` waits for any active pacman transaction to finish, then runs
pending migrations. It does not need `--force`; migrations happen when state
files are missing. `anarchy update` runs `anarchy-migrate` after the package
transaction in the already-visible update terminal, then runs
`anarchy-hook post-update`.

## First-run (`anarchy-provision-first-run`)

Runs once on first interactive login, after the user manager is live. It
first runs `anarchy-provision-user || true` so finalize catches up if it
never ran, then handles the steps that need a running graphical session
and/or a working user systemd instance:

- `default/first-run/enable-user-units.sh` — enables the shipped user units (`bt-agent`, `owed`, `anarchy-sleep-lock`, `anarchy-recover-internal-monitor`, `anarchy-fcitx5.service`, `anarchy-crash-watch.service`, `anarchy-clock-resync.timer`) with `--no-reload`, runs a single `systemctl --user daemon-reload`, and starts each enabled unit so they run in the first session too. Done here, not at finalize, because the user manager isn't reachable from the ISO chroot; `ConditionPath*` in the unit files keeps services inert when they don't apply.
- `default/first-run/gnome-theme.sh`,
  `default/first-run/gtk-primary-paste.sh`,
  `default/first-run/gtk-window-buttons.sh` — GNOME/GTK settings that
  need the dconf daemon.
- `default/first-run/audio-tuning.sh` — apply speaker tuning.
- `default/first-run/welcome.sh` — keybindings toast that greets the
  first login and opens the cheatsheet when clicked. The caller runs
  `anarchy-notification-wait` once before this and the Wi-Fi step, so both
  toasts land on a live notification server.
- `default/first-run/disk-recovery-key.sh` — sticky reminder to save the disk recovery key when TPM2 disk unlock staged `~/.local/state/anarchy/disk-recovery-key`, opening the recovery-key overlay on click.
- `default/first-run/wifi.sh` — Wi-Fi toast, then (waiting detached on `nm-online` for the first connection, however long that takes) the default-agent and fingerprint invitations (`setup-agent.hook`, `setup-fingerprint.hook`). Each invitation is sent only once. A pending first update shows as the bar's update icon instead (see `docs/update-process.md`).

The entire sequence has one idempotency marker: `~/.local/state/anarchy/done/first-run-user`, managed by `anarchy-done`. Completed users exit before the normal first-run steps, except that `default/first-run/disk-recovery-key.sh` still re-posts its reminder on subsequent logins while `~/.local/state/anarchy/disk-recovery-key` remains unsaved. On failure the marker is not written and the sequence retries next login.

Completion markers live under `~/.local/state/anarchy/done/`. Use
`anarchy-done check <name>` to check one and `anarchy-done mark <name>` to record it.
Use `anarchy-done ensure <name>` as a conditional when the guarded work should
run only once; it records completion before returning success.
The Quattro upgrade completes graphical first-run for upgraded users and moves
the legacy finalization marker from `~/.local/state/anarchy/` into `done/`.

## Root-side install orchestration

`anarchy-apply-system` (root, in chroot) runs target-side setup at ISO
finalization. It sources:

- `install/config/all.sh` — theme links, lockout limits, lockscreen PAM,
  SSH command path and keepalive, docker setup, ntsync module autoload,
  Snapper retention, locate index tuning, service enablement, firewall.
- `install/hardware/all.sh` via `anarchy-apply-hardware` — vendor- and
  device-specific kernel modules, udev rules, microcode, wireless regdom,
  ASUS / Framework / Intel / Apple / Lenovo quirks.
- `install/login/all.sh` — greetd, the login screen.
- `install/post-install/all.sh` — final pacman and udev passes; the `plocate-updatedb` timer builds the locate database after first boot.

Logging goes to `/var/log/anarchy-install.log` via
`install/helpers/logging.sh`.

Platform-specific setup asks `anarchy-hw-platform`, which prints `x86`, `aarch64`, `aarch64-apple`, `aarch64-qualcomm`, `aarch64-n1x` or `aarch64-gb10` (the naming standard is in AGENTS.md under Platforms). It reads the vendor prefix of each token in the device tree's root `compatible` (`apple,` or `qcom,`, from `/proc/device-tree` or `/sys/firmware/devicetree/base`) and the CPU architecture, and fails when they contradict each other. A Snapdragon laptop's `qcom,` tree is `aarch64-qualcomm` when the machine booted through UEFI (`/sys/firmware/efi`). A `qcom,` tree without UEFI, as on phones and handhelds started from the Android bootloader, is plain `aarch64`, since the Snapdragon laptop setup assumes a UEFI boot chain. The NVIDIA N1x boots with ACPI and no device tree; it is `aarch64-n1x` when its MediaTek I2C controllers (ACPI `NVDA0200`) or its GPU (PCI `10de:2e06` or `10de:2e03`) are present, and a device tree naming Apple or Qualcomm alongside them is a contradiction. An NVIDIA GB10 desktop, such as the DGX Spark, also boots with ACPI; it is `aarch64-gb10` when its GPU (PCI `10de:2e12`) is present, with the same contradictions, and an N1x signature alongside it is one too. A manifest written by an older image builder may still say `apple-silicon`, `generic-aarch64`, `generic` or `qualcomm`, which read as `aarch64-apple`, `aarch64`, `x86` and `aarch64-qualcomm`.

An image built away from the machine it will run on names its target in a root-owned manifest, `/var/lib/anarchy/image/target` (`format=1`, `platform=<anarchy-hw-platform value>`, unknown keys ignored). While the root is being built rather than booted, the detector answers from the manifest and never reads the build host's device tree. The root counts as built when it shows it: no `/run/systemd/system`, PID 1's root is another one (a chroot), or PID 1 is not systemd (a PID namespace). A booted system always answers from its hardware, even with a manifest left behind, so no unit that asks the detector may use `PrivatePIDs=`. As root the detector restarts in an empty environment and ignores the fixture variables its tests use.

The package lists the ISO pacstraps live at `install/anarchy-base.packages`, `install/anarchy-other.packages`, and `install/anarchy-other-aarch64.packages` (optional and hardware-specific packages built for aarch64 only); the ISO builder reads them when constructing its offline mirror.

A platform's default package set is the base list, then its architecture's additions, then its own: `install/anarchy-aarch64.packages` on every aarch64 platform, then `install/anarchy-<platform>.packages` when that platform has one (`install/anarchy-aarch64-apple.packages` on Apple Silicon, `install/anarchy-aarch64-qualcomm.packages` on Snapdragon, `install/anarchy-aarch64-n1x.packages` on the N1x, `install/anarchy-aarch64-gb10.packages` on the GB10). x86 installs the base list alone. `anarchy-pkg-defaults [platform]` prints the composed set, for the running machine by default (via `anarchy-hw-platform`, so an image build gets its target's set), and `anarchy-reinstall-pkgs` installs it.

## Platform display hints (`/usr/share/anarchy-platform/displays.conf`)

`anarchy-hw-display` picks the built-in panel's backlight by name (`gmux_backlight`, then `amdgpu_bl*`, `intel_backlight`, `acpi_video*`, else the first one listed, never a T2 Touch Bar's `appletb_backlight`), and `anarchy-brightness-display` probes every external monitor over DDC. Where a platform's names or display driver differ, its platform package says so in `/usr/share/anarchy-platform/displays.conf`; Omarchy ships none, and without it both behave as above. One directive per line, whitespace-separated; blank lines, whole-line `#` comments, unknown directives, and lines with a wrong word count or a name that is `.`, `..` or has a `/` are ignored:

- `backlight-skip <glob>`: a `/sys/class/backlight` name (a shell glob) that never drives the built-in panel, such as a Touch Bar's. It is never picked, not even when a later directive or the built-in order names it.
- `backlight-prefer <name>`: the built-in panel's backlight, a literal name, tried after `gmux_backlight` and before the GPU and ACPI ones, in file order.
- `ddc-require-connector-ddc`: the display driver registers no DDC channel, so a probe would only walk unrelated I2C buses. An external monitor (other than an Apple Studio or XDR Display, which `anarchy-brightness-display-apple` drives with asdcontrol) is probed only when its DRM connector has a `ddc` node (`/sys/class/drm/card*-<connector>/ddc`); otherwise it gets no DDC or backlight control, and the built-in panel is never dimmed in its place.

No environment variable moves the file: these commands also run under `sudo` and from the brightness keys. Their tests (`test/shell.d/hw-display-test.sh`, `test/shell.d/brightness-display-test.sh`) run a copy rewritten to read a fixture in its place.

## Explicit resync (`anarchy-reinstall-configs`)

When an existing user wants to reset to shipped defaults:

```
~/  ←  cp -af /etc/skel/.
```

Replaying `/etc/skel` over `$HOME` is exactly what `useradd -m` does for a
brand-new user, so this one copy resyncs `.bashrc`, `.config/**`,
`.local/share/applications/`, the nautilus-python extensions, hypr toggles,
branding files, and the shipped migration markers in a single pass.

Then it runs the nvim refresh. Destructive: existing user files copied from `/etc/skel` are
clobbered without backup. Fastfetch is package-owned at
`/etc/fastfetch/config.jsonc`; delete `~/.config/fastfetch/config.jsonc` to
return to the packaged default.

## Quick reference: where does X live?

| Goal | Touch |
| --- | --- |
| Default file at `~/.config/foo/` | `config/foo/` |
| `/etc/` drop-in we own outright | `etc/` |
| `/etc/` file owned by an upstream package | `etc/` (see `etc/security/faillock.conf`), then add to `etc-overrides` in `anarchy-settings` PKGBUILD + scriptlet |
| Package-owned system file (e.g. systemd user service in `/usr/lib`) | `default/`, then add the `install -Dm644` line in `anarchy-settings` PKGBUILD |
| Per-user file that's static but lives outside `~/.config` | `default/`, then add `install -Dm644 ... $pkgdir/etc/skel/...` in `anarchy-settings` PKGBUILD |
| Runtime tweak that needs `$HOME` or live system state | extend `anarchy-provision-user`, or add a per-user leaf under `install/user/` and wire into `install/user/all.sh` |
| One-time root-side setup step | `install/config/*.sh` or `install/hardware/*.sh`, wire into `install/config/all.sh` or `install/hardware/all.sh` |
| One-time fix for existing installs | `migrations/<unix-timestamp>.sh` |
| Package-owned path something else may already write | Prefer a path nothing else writes, such as a vendor drop-in under `/usr/lib`. Otherwise the `--overwrite` entry in `bin/anarchy-update-system-pkgs` has to ship a release before the file |
| User-facing `anarchy-*` command | `bin/anarchy-<group>-<verb>` — see `GROUP_DESCRIPTIONS` in `bin/anarchy` |
| New stock theme | `themes/<name>/` (+ matching templates under `default/themed/` if they need theme colors) |
| User-installed theme | `~/.config/anarchy/themes/<name>/` |
| Generated current theme/background state | `~/.local/state/anarchy/current/` |

## Kitty defaults and user overrides

Kitty loads `/etc/xdg/kitty/kitty.conf` before `~/.config/kitty/kitty.conf`. The `anarchy-settings` package owns the system file; the user template contains only the active theme include and commented examples for personal overrides. Keeping the theme include in the user file lets users remove it without changing the packaged defaults. Individual inherited keybindings can be unmapped with an empty `map <shortcut>` directive, or all inherited bindings can be cleared with `clear_all_shortcuts yes`.

The system default uses `allow_remote_control socket-only` so Omarchy can query the active terminal directory over its Unix socket while Kitty rejects remote-control requests arriving through terminal output. Changing this setting requires restarting Kitty. The migration refreshes the exact previous stock config with a backup; customized configs retain their settings and ordering, with only explicit unrestricted `yes`, `y`, or `true` remote-control settings commented out.
