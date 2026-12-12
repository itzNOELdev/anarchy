# Anarchy design specification

Anarchy is a ready-to-use Fedora bootc distribution in the Ferret Linux family. It is built on Mink OS, the way Norix is, and boots straight into the Omarchy desktop: Hyprland, the Quickshell shell, Omarchy's layout, keybindings, menus, themes and everyday workflows, under Anarchy's name and artwork. The system image is read-only and updated as a whole with bootc; users' settings, themes and installed software live in their home directories and survive every image update and rollback.

This repository starts as a fork of Omarchy at revision `dfd243718` and becomes Anarchy in place. Sibling repositories used as references: `mink-os` (the base), `norix-os` (the house style for image and CI), `packages` (Ferret RPM build scripts) and `ferret-linux.github.io` (the Ferret RPM repositories).

## Images

Four flavours, each in a Mesa and an NVIDIA build: eight images, each on the Mink image of the same name.

| Flavour | Mesa image | NVIDIA image | Purpose |
| --- | --- | --- | --- |
| normal | `anarchy` on `mink-os` | `anarchy-nvidia` on `mink-os-nvidia` | The desktop |
| gx | `anarchy-gx` on `mink-os-gx` | `anarchy-gx-nvidia` on `mink-os-gx-nvidia` | Gaming: Mink's gaming stack (Wine, gamemode, gamescope, MangoHud, 32-bit libraries, controller and wheel drivers such as xpadneo) plus Steam |
| dx | `anarchy-dx` on `mink-os-dx` | `anarchy-dx-nvidia` on `mink-os-dx-nvidia` | Development: Mink's developer tools and container engines (CUDA on NVIDIA) |
| vx | `anarchy-vx` on `mink-os-vx` | `anarchy-vx-nvidia` on `mink-os-vx-nvidia` | dx plus Mink's virtualization stack (libvirt, QEMU, virt-manager) |

All bases are `ghcr.io/ferret-linux/<name>`. Anarchy has no `mx` flavour: Mink's minimal images lack what a full desktop needs.

- x86_64 (`linux/amd64`) only.
- One recipe builds all eight. The only differences are `BASE_IMAGE`, a short per-flavour package script and a small NVIDIA config overlay (see [Flavours](#flavours) and [NVIDIA](#nvidia)).
- Each build resolves its base to a digest and records it, with the source commit and the installed RPM list.
- Published to `ghcr.io/<repository owner>/<image>` for each of the eight names, with tags `:latest` and `:<YYYYMMDD>`. Users pin an older build with its dated tag.
- Users switch from any compatible bootc system with `sudo bootc switch ghcr.io/<owner>/anarchy:latest` and reboot. Fresh installs use standard bootc install tooling; Anarchy ships no installer ISO.

## What Mink already provides

Mink is plain `fedora-bootc` plus Ferret's hardware and multimedia setup. Anarchy relies on it and does not repeat it:

- Kernel, firmware, kernel modules from `ferret-kmods`, the initramfs setup, Secure Boot enrolment (`secureboot-enroll`), kernel arguments.
- NVIDIA in `mink-os-nvidia`: negativo17 driver and kernel module, CUDA, VA-API, container toolkit, `nvidia-persistenced`, `nvidia-powerd`, CDI refresh, and dracut early loading.
- PipeWire and WirePlumber, codecs, Mesa and Intel media drivers, NetworkManager, BlueZ, firewalld, power-profiles-daemon, fwupd, udisks2, zram, Flatpak (`ferret-flatpak.service`), Podman, Otter, Brew (`brew-helpers`), Mise, zsh, Neovim, starship and CLI tools.
- Package versions locked at build time (`dnf versionlock`), build-only repos removed, `bootc-fetch-apply-updates.timer` masked so nothing updates behind the user's back.

Anarchy adds only the desktop and what the desktop needs, from Fedora, `ferret-pkgs` and negativo17 multimedia. A package that none of those carries gets a build script in `ferret-linux/packages` and is consumed through `ferret-pkgs`; Anarchy's own build adds no COPR repositories.

## The desktop

The desktop must feel like Omarchy on first login. Kept: the bar, launcher, menus, notifications, OSD, lock screen and idle behaviour, clipboard history, screenshots and screen recording, window and workspace behaviour, themes and theme switching, keybindings on their existing planes, the greeter, the boot splash look, the Setup, Appearance, Install, Remove, Update and System menus, and the AI agents feature (launchers, account switching, usage meters).

Removed, because bootc or Mink replaces them or Anarchy does not ship them:

- The Arch installer, first-boot provisioning, factory reset, the ISO and its tests.
- Omarchy's migration system, runner included. Bootc owns the system; user-side changes are handled where the file is read and by theme regeneration on login.
- pacman, AUR, mkinitcpio, Limine, systemd-boot, Snapper and hibernation setup.
- Platforms other than x86_64 and their hardware code.
- Omarchy's bundled apps (Omacut, Monologue, Hype, Signed, Plain, Omawrite, Omacalc, Omaview), the preinstalled third-party apps and the bundled web apps.
- Game Vibes, retro games and the Windows VM.
- Omarchy's own local model server (`omarchy-local-ai`) and the Fantasi and Flowtunes apps built on it, voice mode, Google Chrome, the Xbox controller installer and the Arcade icon set. Running a model yourself stays possible through Ollama and LM Studio.
- Omarchy-only project tooling (its plans, review bot, translation sync service, translated manuals).

### Omarchy projects Anarchy carries

Anarchy never patches an Omarchy project. Each one the desktop depends on is soft-forked: its upstream is mirrored untouched as `itzNOELdev/<upstream-name>-fork`, and its code lives in this repository under a Ferret-style name (`snare`, `pelt`, `burrow`, `dook`, `kit`, `collar`, `warren`, `stash`, `albino`, `rouse`), built into an RPM by `ferret-linux/packages`. ipkalid's Settings app for Omarchy is carried the same way, as `den`. Other software Omarchy doesn't own (Hyprland and its COPR packages, qtengine, herdr) is packaged from its upstream, unforked. A bootc image takes its software from RPMs only.

A menu entry or binding is only shipped when the thing it runs exists in the image or is installable through one of the supported routes. A hardware control may be hidden when the hardware is absent.

### Default apps

| Role | App | Source |
| --- | --- | --- |
| Terminal | Ghostty | `ferret-pkgs` |
| Browser | Helium DRM | `ferret-pkgs` |
| Files | Stash (Omarchy's Folio) | soft fork in this repository |
| Settings | Den (ipkalid's Settings for Omarchy) | soft fork in this repository |
| Theme maker | Albino (Omarchy's Aether) | soft fork in this repository |
| Editor | Neovim with Anarchy's LazyVim setup | new `anarchy-nvim` RPM in `ferret-linux/packages` |

Helium opens PDFs. No office suite, notes app, image editor, media editor, Flatpak store, disk utility or printer app is preinstalled. Before release, image preview, archives, removable drives and printing are checked against the shipped set; anything missing gets the smallest fix (one focused app or a backend), recorded with its reason. Configs for every terminal, editor and app Omarchy offers in Install stay, so an app installed later is themed and configured the Anarchy way.

### Login, session and boot splash

- greetd runs Omarchy's own greeter (`default/splash/`: Hyprland running a Quickshell login screen), rebranded.
- The session is UWSM-managed Hyprland. The session entry starts Hyprland with the user's own `hyprland.lua` if one exists, otherwise with the image's.
- Boot shows Omarchy's Plymouth theme rebranded as Anarchy's, replacing Mink's `zomac` theme; the initramfs is rebuilt so it carries it. Omarchy's native splash program (`omarchy-splashd`, carried as `rouse`, which draws boot, disk unlock and the hand-off to the greeter without Plymouth) is ported afterwards as a separate step: it needs an RPM and a dracut module in place of its mkinitcpio hook.
- Secret Service is oo7 (`oo7-daemon`, `oo7-portal`, `pam_oo7`), Fedora's default, with gcr's SSH agent, as Norix does. Password logins unlock the keyring through PAM. Autologin and fingerprint or FIDO2 logins pass no password; if oo7 cannot offer them a keyring without a prompt, gnome-keyring is used for those logins only.
- Portals: `xdg-desktop-portal-hyprland` and `xdg-desktop-portal-gtk`, as Omarchy uses.

### Interactive shell

The default login shell is zsh, as Mink sets it. Commands in `bin/` keep their `#!/bin/bash` shebang and run under bash whatever the login shell is. Omarchy's interactive shell setup (aliases, functions, environment, prompt, completion) is split into a part both shells can load, a bash-only part and a zsh-only part. zsh loads Anarchy's setup through Mink's `/etc/zsh-ferret-overrides` hook; bash through `/etc/profile.d/anarchy.sh`. Users add their own in `~/.zshrc` or `~/.bashrc`.

### Flavours

Each flavour's base already carries its packages, so Anarchy adds very few. As in Mink and Norix, the Containerfile selects a step by the image's name: `*-gx|*-gx-*`, `*-dx|*-dx-*|*-vx|*-vx-*` (vx includes dx) and `*-vx|*-vx-*`. A flavour gets a `build_files/<flavour>-setup.sh` only when it installs something:

- gx: `steam` (negativo17 multimedia). Install > Gaming > Steam shows it as installed there; elsewhere Steam stays an optional install.
- dx and vx: nothing of Anarchy's own; Mink's set covers them.

### NVIDIA

The `*-nvidia` images install no NVIDIA packages and changes no kernel or boot setup: its base does all of that. It adds a config overlay, copied at build time only for images whose name ends in `-nvidia`, holding:

- `default/hypr/nvidia.lua`, which always sets `GSK_RENDERER=gl` and `NVD_BACKEND=direct`, and sets `LIBVA_DRIVER_NAME=nvidia` and `__GLX_VENDOR_LIBRARY_NAME=nvidia` only when the NVIDIA GPU drives the display. On hybrid laptops the display hangs off the Intel or AMD GPU, and forcing those two breaks video in Chromium-based browsers (Omarchy commit `6ecf4bf20`).
- The display check it uses, which reads `boot_vga` from sysfs and never wakes the GPU.
- A modprobe file setting `nvidia_drm modeset=1`, only if the base does not already set it.

The Mesa images carry no NVIDIA logic at all. Users can override any of these variables in their own Hyprland config, which loads afterwards.

## Configuration

Each setting has three layers: the image's default, an administrator's system override where the app supports one, and the user's own setting, which wins. A new account gets the full desktop with nothing copied into its home: no `/etc/skel` dotfiles, no first-login setup that writes config. Files appear in a home directory only when the user (or an action they take, such as picking a theme or editing a setting from the menu) creates them, or when an app writes its own data.

| Location | Holds |
| --- | --- |
| `/usr/share/anarchy` | The desktop: commands, Hyprland modules, Quickshell shell, menus, themes, templates, example user configs, artwork |
| `/usr/bin/anarchy` | The public command; the other commands live in `/usr/share/anarchy/bin`, which the session puts on `PATH` |
| `/usr/lib/...`, `/usr/share/...` vendor paths | System units, environment, portals config, MIME defaults, fonts, Plymouth theme |
| `/etc` | Only what software reads from a fixed `/etc` path, plus the administrator's own changes. `/usr` is the source of truth for Anarchy's defaults |
| `~/.config` (honouring `XDG_CONFIG_HOME`) | The user's settings, custom themes, hooks, plugins |
| `~/.local/state/anarchy` | Generated state: the rendered current theme, toggles, logs |
| `~/.cache`, `$XDG_RUNTIME_DIR` | Disposable cache and per-session files |
| `/var` | Machine state that survives image updates |

How each app gets its defaults, in order of preference:

1. The app's own include or system-wide config support, when it lets user settings win.
2. A launcher or session option that points the app at the image's config, without creating user files.
3. Only where an app reads nothing but a fixed user path: create a link to the image's file when the user has nothing there. Never replace an existing file, directory or link (dangling ones included), and never link a whole directory the app writes into.
4. Only where an app must rewrite its own file and nothing above works: a small sync step that writes as the user, creates only missing files, updates only a file it created whose contents it recorded and that the user hasn't changed, and reports instead of overwriting when it has been changed. Resetting is an explicit user action that keeps a backup.

Which mechanism each app uses is recorded in `docs/porting/configuration.md`. Nothing runs a general home watcher or dotfile sync service, and the idle shell starts no processes.

Hyprland: the image's entry point loads Anarchy's modules, then the user's optional `hypr/monitors`, `input`, `bindings`, `looknfeel` and `autostart` modules, then the toggles. Early switches (turning off default bindings or gestures) come from an optional user module read first. A broken user module reports its error; a missing one is skipped. A user's own `~/.config/hypr/hyprland.lua` replaces the image's entry point entirely, as an escape hatch.

Menu actions that used to copy a default config into home ("Refresh") become "Edit" (open the user's override, creating it from the shipped example if missing) and "Reset" (move the user's file aside with a timestamped backup).

### Themes

Omarchy's theme system stays: theme sources, templates, staged generation into `~/.local/state/anarchy/current/`, and subscribers signalled only after a complete generation is published. On login, the theme is checked against the running image: a user with no theme gets the image's default rendered without recording a choice; a user whose rendered theme came from a different image build gets it re-rendered. A selected theme that no longer exists falls back to the default with a notification, keeping the user's selection and custom theme files. Image upgrades and rollbacks therefore always show the theme as the running image renders it.

## Installing software

No RPMs are added to the host. DNF is only used while building the image.

| Route | For |
| --- | --- |
| Flatpak | Desktop apps. Menu installs default to user scope, show the app ID and scope, and keep app data on removal |
| Mise | Language runtimes and developer tools, installed per user; version pins are respected |
| Brew | Command-line tools outside the image, using Mink's Brew setup; offered to be set up on first use |
| Official installers | Tools whose upstream documents its own installer (for example OpenCode, Rustup), run as the user, showing what will run |
| Otter | Containers with other distributions, created, entered and removed through Mink's Otter |

The CLI (`anarchy software`) and the Install and Remove menus share one catalog. Every Install and Remove option Omarchy offers is converted to one of these routes; an option is dropped only when no route can provide it, and that list is reviewed before anything is dropped. Apps that are part of the image show as such and cannot be removed. When the same tool is installed by two routes, the one being changed is named.

## Updating

`anarchy update` is Omarchy's updater reworked for bootc, keeping its look, confirmation, lock, stay-awake, logging and restart prompt. It runs, in order: the image (`sudo bootc upgrade`), Flatpak apps (user, then system if any), Brew (skipped when not set up), Mise tools, firmware (fwupd), then post-update hooks. Each step reports updated, already current, skipped or failed; a failed step does not stop the others; the command exits with failure if any step failed. Applying a new image always takes a reboot, which the updater offers only when an image is actually staged and never does by itself. `bootc rollback` and a reboot return to the previous image; users' files and installed software are untouched by either. Otter containers are not updated by it.

## Build, release and trust

The build follows Norix exactly where Norix has an answer:

- A `Containerfile` with a `FROM scratch AS ctx` stage holding `build_files/` and `system_files/`, package scripts with named arrays installed in one `dnf5` transaction each, an overlay copied with `cp -a`, the `/opt` relocation, version locking, build-repo cleanup, `/var` and `/boot` cleanup, and `bootc container lint` last.
- Workflows: `builder.yml` calling `.build.yml`, `.rechunk.yml` (chunkah), `.push.yml` (zstd:chunked, cosign signing of the pushed digest with legacy tag mode), `.verify.yml` (cosign verify, pull and run).

Where Anarchy differs from Norix:

- Each build pulls the matching Mink flavour at `:latest` and records the digest of the image it builds from.
- Images are pushed to a `:candidate` tag, signed and verified, and only then tagged `:latest` and `:<YYYYMMDD>` (`.promote.yml`). Norix tags `:latest` first and rolls back on failure.
- Pull requests build and test all eight images without pushing. Scheduled and manual runs publish.

Users verify with `cosign verify --key cosign.pub ghcr.io/<owner>/anarchy:latest`. The README says plainly that this checks the registry signature and that a bootc host only enforces signatures if configured to.

## Release criteria

- All eight images build, lint and pass the image content tests.
- In a VM: switching from a stock Mink system works; a fresh account and an account with custom Hyprland settings, app configs, a chosen theme and user-installed software both work; an image upgrade brings new defaults to the fresh account and keeps the other's settings; rollback restores the previous image with both accounts intact.
- The core desktop and the four default apps work on first login; login, logout and relogin, lock, portals, clipboard, screenshots and recording work.
- Every other image boots to the desktop in a VM after a switch from its Mink base, and its flavour's additions are present.
- `anarchy-nvidia` and `anarchy-gx-nvidia` on real NVIDIA hardware: driver loaded, hardware rendering, external display, suspend and resume, video in Helium; again after an upgrade. Tested GPU, driver, base digest and Secure Boot state are recorded.
- Published tags point at verified digests, and the README's commands work against them.

## Working rules

- All work is committed on `main`.
- Each commit does one task, is complete on its own and leaves the repo working (tests no worse than before). Many small commits are fine; a commit that does too much is not; commits are neither made for their own sake nor merged to keep the count down.
- History is never rewritten: no amending, rebasing or force-pushing. Fixes are new commits.
- Existing repo conventions in `AGENTS.md` apply (bash style, test discipline, visual verification), updated for Anarchy as the work changes them.

## Established during implementation

Settled by evidence, not decided here: the exact Fedora and Ferret package names and versions (in particular a Hyprland that loads Lua config and a Quickshell with the Qt modules the shell uses), the base digests, whether negativo17 already sets `nvidia_drm modeset=1`, whether oo7 covers passwordless logins, routes for apps without an obvious Flatpak or Brew build (terminals in particular), and the Anarchy artwork (supplied by the project owner; placeholders until then).
