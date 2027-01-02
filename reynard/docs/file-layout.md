# File layout

How `reynard/` and `images/` are organized, and where everything lands inside the bootc OCI images and a logged-in user's home directory.

## Mental model

Reynard ships as six immutable `x86_64` Fedora bootc images (`reynard-sx`, `reynard-gx`, `reynard-dx`, plus `-nvidia` builds of each). Instead of Arch PKGBUILDs or `/etc/skel` seeding:

- **Image tree (`/usr/share/reynard/` and `/usr/lib/`)** — [`images/Containerfile`](../../images/Containerfile) and [`images/build_files/install-desktop.sh`](../../images/build_files/install-desktop.sh) install `bin/`, `default/`, `shell/`, `themes/`, `icons/`, `config/` (examples), `applications/`, `manual/`, and top-level artwork into `/usr/share/reynard/`. System-wide vendor units, drop-ins, fontconfig, MIME defaults, portals, and the `90reynard-splash` dracut module live under `/usr/lib/`, `/usr/share/`, and `/usr/libexec/reynard/`.
- **System config (`/etc/`)** — [`images/system_files/`](../../images/system_files/) and `install-desktop.sh` place only files that upstream software reads from a fixed `/etc/` path (`greetd`, PAM rules, `sudoers.d`, `faillock.conf`, the browsers' `policies/managed/`, `xdg/` defaults, `environment`/`profile.d` bootstrap). The browser extensions, packed by [`images/build_files/browser-extensions/pack.py`](../../images/build_files/browser-extensions/pack.py), are in `/etc/reynard/browser-extensions/`, since a Flatpak browser can read `/etc` but not `/usr`. Nothing is written to `/etc/skel/`.
- **Sibling apps (`reynard-pkgs`)** — Reynard's apps (`albino`, `backstage`, `burrow`, `collar`, `den`, `dook`, `forage`, `jill`, `kiln`, `kit`, `mask`, `moult`, `pelt`, `perk`, `reynard-cli`, `roam`, `rouse`, `snare`, `spoor`, `stash`, `tether`, `trail`, `warren`, `reynard-nvim`) are built as RPM packages from their directories in this repository and installed during [`images/build_files/packages.sh`](../../images/build_files/packages.sh).

Repo-only directories (`reynard/docs/`, `reynard/agents/`, `reynard/test/`, repository `docs/`) are not installed into `/usr/share/reynard/`.

### How `$HOME` works on the image

Because nothing seeds `/etc/skel/`:

1. **Image defaults direct** — Hyprland starts from `/usr/share/reynard/default/hypr/reynard.lua` via `/usr/libexec/reynard/start-hyprland`, Starship reads `STARSHIP_CONFIG=/usr/share/reynard/config/starship.toml`, Ghostty/Foot/Kitty read system `/etc/` / wrapper defaults, and Neovim uses `reynard-nvim`'s `/usr/share/reynard-nvim` runtime when `~/.config/nvim/init.lua` is absent.
2. **User overrides (`~/.config/`)** — Overrides layer on top of image defaults. Opening an editor from Setup (`reynard config edit <surface>`) copies `$REYNARD_PATH/config/<surface>` to `~/.config/<surface>` only if absent, and `reynard config reset <surface>` moves the user file aside as `.bak.<timestamp>` so the image default applies again. Only the newest backup of a file is kept (`default/reynard/backups.sh`).
3. **Runtime first-login & session state (`~/.local/state/reynard/`)** — `reynard-provision-first-run` runs once on first login via Hyprland autostart (tracked in `~/.local/state/reynard/done/first-run-user`), and `reynard-theme-ensure` / `reynard-theme-set` writes generated theme files into `~/.local/state/reynard/current/`.

Keep `~/.config/reynard/` for user-managed state worth backing up in dotfiles (custom themes, hooks, shell layout, plugins, and `.tpl` overrides), while `~/.local/state/reynard/` holds machine-generated runtime state.

## Build-time map (repo → image paths)

```
repo path                                        installed in image
─────────────────────────────────────────────    ───────────────────────────────────────────────
reynard/bin/, default/, shell/, themes/,
  icons/, config/, applications/, *.svg, *.txt ─► /usr/share/reynard/
packaging/runner/                                ─► /usr/share/reynard-packaging/runner/
reynard-cli RPM                                  ─► /usr/bin/reynard     (Rust CLI router; reads $REYNARD_PATH/bin or /usr/share/reynard/bin)
source commit + hash of the package list         ─► /usr/share/reynard/build-id
build-only repos & overrides (saved by finish.sh) ─► /usr/share/reynard/image/repos/{yum.repos.d,dnf/repos.override.d}/
base RPM inventory (captured by finish.sh)       ─► /usr/share/reynard/image/base-packages.json
local build identity (immutable per deployment)  ─► /usr/share/reynard/image/build.json

reynard/etc/{sysctl.d,tmpfiles.d,udev/rules.d,
  modprobe.d,sysusers.d,systemd/*.conf.d,
  systemd/user,NetworkManager,pipewire}        ─► /usr/lib/... or /usr/share/pipewire/
reynard/etc/systemd/system/*                   ─► /usr/lib/systemd/system/
  (plymouth-* & systemd-user-sessions.service) ─► /etc/systemd/system/
reynard/etc/{profile.d,security,sudoers.d,
  mise/conf.d,xdg/kitty,xkb,fastfetch,gnupg,
  cups,dconf/db/local.d}                       ─► /etc/... (fixed upstream lookup paths)
reynard/config/{alacritty,foot,tmux,lazygit,
  hypr/hyprsunset.conf,qtengine,fcitx5,
  wireplumber,autostart}                       ─► /etc/{xdg,tmux.conf,alacritty} or /usr/share/wireplumber/
reynard/config/git/config                      ─► git system include.path -> /usr/share/reynard/config/git/config

reynard/default/polkit/*.policy                ─► /usr/share/polkit-1/actions/
reynard/default/polkit/*.rules                 ─► /usr/share/polkit-1/rules.d/ (what needs no password, and what each permission covers; `reynard user` writes the choices to /etc/reynard/permissions.json and, for polkit, /etc/polkit-1/rules.d/10-reynard-permissions.rules)
reynard/default/environment.d/*.conf           ─► /usr/lib/environment.d/
reynard/default/fontconfig/conf.avail/         ─► /usr/share/fontconfig/conf.avail/ (+ /etc/fonts/conf.d/50-reynard.conf)
reynard/default/xdg-terminal-exec/*.list       ─► /usr/share/xdg-terminal-exec/
reynard/default/applications/mimeapps.list     ─► /usr/share/applications/mimeapps.list
reynard/default/fonts/reynard/reynard.ttf      ─► /usr/share/fonts/reynard/
reynard/default/plymouth/*                     ─► /usr/share/plymouth/themes/reynard/ (+ /usr/share/pixmaps/reynard.png)
reynard/default/wayland-sessions/reynard.desktop ─► /usr/share/wayland-sessions/
reynard/default/uwsm/env.d/10-reynard          ─► /usr/share/uwsm/env.d/
reynard/default/systemd/user/*                 ─► /usr/lib/systemd/user/
reynard/default/systemd/system-sleep/*         ─► /usr/lib/systemd/system-sleep/ (reynard-sleep-stats, fprintd-resume, unmount-fuse)
reynard/applications/*.desktop & icons         ─► /usr/share/applications/ & /usr/share/icons/hicolor/256x256/apps/

images/system_files/shared/usr/lib/dracut/
  modules.d/90reynard-splash/                  ─► dracut initramfs module (`rouse` unlock + hand-off)
images/system_files/shared/...                 ─► /etc/{greetd,pam.d,profile.d/zz-reynard.sh,chromium/policies}
  usr/lib/pam.d/reynard-{sudo,polkit,login}    ─► what may stand in for the password: empty, and read until a fingerprint, face or
                                                   key is set up, which writes a file of the same name in /etc/pam.d
                                                  & /usr/{libexec/reynard,share/xdg-desktop-portal,lib/systemd/user,lib/bootc/kargs.d}
images/system_files/nvidia/... (`*-nvidia`)    ─► /usr/share/reynard/default/hypr/nvidia.lua & /usr/libexec/reynard/hw-nvidia-display
images/system_files/{dx,gx}/...                ─► / (that edition)
```

During `install-desktop.sh`, vendor unit files referencing `/usr/bin/reynard-*` are rewritten to `/usr/share/reynard/bin/reynard-*` so systemd services resolve Reynard helpers before shell startup sets `PATH`.

## Platform root (`/usr/share/reynard-platform/`)

Optional hardware/platform integration files live under `/usr/share/reynard-platform/` when supplied by a platform package; Reynard ships none by default, and missing files mean no overrides. No environment variable relocates this root.

- `displays.conf` — Backlight and DDC hints (`backlight-skip <glob>`, `backlight-prefer <name>`, `ddc-require-connector-ddc`) read by `reynard-hw-display` and `reynard-brightness-display`.
- `key-names` — `"<keysym> <name>"` overrides for the keybindings menu.
- `display-cutouts.json` — Camera cutouts avoided by the top bar (see [`reynard-shell.md`](reynard-shell.md)).
- `audio.json` — `hidden` and `replaced` regex rules for PipeWire nodes read by `shell/Commons/AudioNodes.qml` (`test/shell.d/audio-test.sh`).
- `fingerprint-readers` — Non-USB sysfs match lines read by `reynard-hw-fingerprint`.

## Env bootstrap (`default/shell/common/env-bootstrap`)

Single source of truth for `REYNARD_PATH` and dev-link-aware `PATH`. It:

- Reads `/run/reynard/dev/<uid>` (written by `reynard-dev-try`, cleared on reboot) first, then `/etc/reynard/dev/<uid>` (written by `reynard-dev-link`, removed by `reynard-dev-unlink`), revalidating ownership and path safety via `/usr/bin/kiln dev resolve` when a pointer file is present; otherwise sets `REYNARD_PATH=/usr/share/reynard` with zero extra subprocesses.
- Prepends `~/.local/state/reynard/agent-accounts/bin` (dispatchers written by `reynard-agent-account-dispatch` for installed CLI agents), Mise shims where initialized, `$REYNARD_PATH/bin`, then `~/.local/bin` just ahead of the system directories, so what a user installs for themselves wins over a copy in `/usr/local/bin` or `/usr/bin`. SSH sessions receive matching environment entries via `/etc/security/reynard-ssh-env.conf`.
- Leaves Homebrew's directories where `/etc/profile.d/homebrew.sh` (the `homebrew` package) puts them, after the system's, so nothing installed with it takes the place of what the desktop runs on.

The per-account desktop overrides affect only the administrator who set them; other accounts, the login screen, and system services stay on `/usr/share/reynard`. `sudo` keeps an administrator's own `PATH` (`/etc/sudoers.d/reynard-path`), so no global `reynard-dev-path` sudoers drop-in is generated.
- Appends `/opt/rocm/bin` and sets `ROCM_PATH` when ROCm is present.

Sourced by `/etc/profile.d/reynard.sh` (Bash login shells, before `/etc/profile.d/zz-reynard.sh`), the end of `/etc/zshrc` (interactive zsh), `/usr/share/uwsm/env.d/10-reynard` (Hyprland session via UWSM), and `default/bash/rc`.

Interactive shells then take `$REYNARD_PATH/bin` back off `PATH` (`default/shell/common/rc`): at a prompt only `reynard` is there, and `/usr/bin/reynard` (the `reynard-cli` Rust router) reads `$REYNARD_PATH/bin` and puts that command directory back on `PATH` for the command it runs. The session, the shell, Hyprland and the commands themselves keep calling each other by name.

## First-run (`reynard-provision-first-run`)

Triggered once per user on first graphical login (`default/hypr/autostart.lua` + `reynard-provision-next-boot`) until `~/.local/state/reynard/done/first-run-user` is recorded by `reynard-done`:

- `reynard-input-method configure --defaults` — the Fcitx engine the console keymap implies, and Reynard's input defaults.
- `default/first-run/ssh-agent.sh`, `audio-tuning.sh`, `camera-tuning.sh` — the TPM SSH agent where there is a TPM, and hardware tuning that needs a running session.
- `reynard-theme-set-splash` — updates splash colors cleanly when permitted.
- `default/first-run/welcome.sh`, `wifi.sh` — welcome toast and online setup prompts (`setup-agent.hook`, `setup-fingerprint.hook`).

The image enables the always-on user units for every account (`images/build_files/services.sh`) and sets the GNOME and GTK defaults through dconf (`etc/dconf/db/local.d/`), so first-run doesn't.

Completion markers live under `~/.local/state/reynard/done/` (`reynard-done check|mark|ensure <name>`).

## Quick reference: where does X live?

| Goal | Touch |
| --- | --- |
| Default file copied on `reynard config edit <surface>` | `reynard/config/<surface>` (+ `reynard/default/reynard/config-path.sh` if special-cased) |
| `/etc/` file required at a fixed upstream path | `images/system_files/shared/etc/` or `images/build_files/install-desktop.sh` |
| Vendor unit / drop-in / MIME / portal under `/usr/` | `reynard/default/` or `images/system_files/shared/usr/`, wired in `install-desktop.sh` |
| File for one part only (`nvidia`, `dx`, `gx`) | `images/system_files/<part>/` |
| Package | `images/build_files/system.sh`, `packages.sh`, or the part's own script |
| System service on or off | `images/build_files/services.sh` |
| Boot splash & LUKS unlock dracut module | `images/system_files/shared/usr/lib/dracut/modules.d/90reynard-splash/` |
| First-login per-user step | `reynard/default/first-run/` wired into `reynard/bin/reynard-provision-first-run` |
| User-facing `reynard-*` command | `reynard/bin/reynard-<group>-<verb>` — keep `GROUP_DESCRIPTIONS` in `reynard/bin/reynard` current |
| Built-in stock theme | `reynard/themes/<name>/` (+ templates under `reynard/default/themed/`) |
| User-installed theme | `~/.config/reynard/themes/<name>/` |
| Generated current theme state | `~/.local/state/reynard/current/` |
