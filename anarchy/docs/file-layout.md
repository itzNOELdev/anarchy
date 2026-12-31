# File layout

How `anarchy/` and `images/` are organized, and where everything lands inside the bootc OCI images and a logged-in user's home directory.

## Mental model

Anarchy ships as twelve immutable `x86_64` Fedora bootc images (`anarchy`, `anarchy-gx`, `anarchy-dx`, `anarchy-vx`, `anarchy-ai`, `anarchy-ax`, plus `-nvidia` builds of each). Instead of Arch PKGBUILDs or `/etc/skel` seeding:

- **Image tree (`/usr/share/anarchy/` and `/usr/lib/`)** — [`images/Containerfile`](../../images/Containerfile) and [`images/build_files/install-desktop.sh`](../../images/build_files/install-desktop.sh) install `bin/`, `default/`, `shell/`, `themes/`, `icons/`, `config/` (examples), `applications/`, `manual/`, and top-level artwork into `/usr/share/anarchy/`. System-wide vendor units, drop-ins, fontconfig, MIME defaults, portals, and the `90anarchy-splash` dracut module live under `/usr/lib/`, `/usr/share/`, and `/usr/libexec/anarchy/`.
- **System config (`/etc/`)** — [`images/system_files/`](../../images/system_files/) and `install-desktop.sh` place only files that upstream software reads from a fixed `/etc/` path (`greetd`, PAM rules, `sudoers.d`, `faillock.conf`, the browsers' `policies/managed/`, `xdg/` defaults, `environment`/`profile.d` bootstrap). The browser extensions, packed by [`images/build_files/browser-extensions/pack.py`](../../images/build_files/browser-extensions/pack.py), are in `/etc/anarchy/browser-extensions/`, since a Flatpak browser can read `/etc` but not `/usr`. Nothing is written to `/etc/skel/`.
- **Sibling apps (`ferret-pkgs`)** — Anarchy's apps (`albino`, `backstage`, `burrow`, `collar`, `den`, `dook`, `jill`, `kit`, `mask`, `moult`, `pelt`, `perk`, `roam`, `rouse`, `snare`, `stash`, `trail`, `warren`, `anarchy-nvim`) are built as RPM packages from their directories in this repository and installed during [`images/build_files/packages.sh`](../../images/build_files/packages.sh).

Repo-only directories (`anarchy/docs/`, `anarchy/agents/`, `anarchy/test/`, repository `docs/`) are not installed into `/usr/share/anarchy/`.

### How `$HOME` works on the image

Because nothing seeds `/etc/skel/`:

1. **Image defaults direct** — Hyprland starts from `/usr/share/anarchy/default/hypr/anarchy.lua` via `/usr/libexec/anarchy/start-hyprland`, Starship reads `STARSHIP_CONFIG=/usr/share/anarchy/config/starship.toml`, Ghostty/Foot/Kitty read system `/etc/` / wrapper defaults, and Neovim uses `anarchy-nvim`'s `/usr/share/anarchy-nvim` runtime when `~/.config/nvim/init.lua` is absent.
2. **User overrides (`~/.config/`)** — Overrides layer on top of image defaults. Opening an editor from Setup (`anarchy config edit <surface>`) copies `$ANARCHY_PATH/config/<surface>` to `~/.config/<surface>` only if absent, and `anarchy config reset <surface>` moves the user file aside as `.bak.<timestamp>` so the image default applies again.
3. **Runtime first-login & session state (`~/.local/state/anarchy/`)** — `anarchy-provision-first-run` runs once on first login via Hyprland autostart (tracked in `~/.local/state/anarchy/done/first-run-user`), and `anarchy-theme-ensure` / `anarchy-theme-set` writes generated theme files into `~/.local/state/anarchy/current/`.

Keep `~/.config/anarchy/` for user-managed state worth backing up in dotfiles (custom themes, hooks, shell layout, plugins, and `.tpl` overrides), while `~/.local/state/anarchy/` holds machine-generated runtime state.

## Build-time map (repo → image paths)

```
repo path                                        installed in image
─────────────────────────────────────────────    ───────────────────────────────────────────────
anarchy/bin/, default/, shell/, themes/,
  icons/, config/, applications/, *.svg, *.txt ─► /usr/share/anarchy/
/usr/bin/anarchy wrapper                       ─► /usr/bin/anarchy     (execs /usr/share/anarchy/bin/anarchy)
source commit + UTC timestamp                  ─► /usr/share/anarchy/build-id

anarchy/etc/{sysctl.d,tmpfiles.d,udev/rules.d,
  modprobe.d,sysusers.d,systemd/*.conf.d,
  systemd/user,NetworkManager,pipewire}        ─► /usr/lib/... or /usr/share/pipewire/
anarchy/etc/systemd/system/*                   ─► /usr/lib/systemd/system/
  (plymouth-* & systemd-user-sessions.service) ─► /etc/systemd/system/
anarchy/etc/{profile.d,security,sudoers.d,
  mise/conf.d,xdg/kitty,xkb,fastfetch,gnupg,
  cups,dconf/db/local.d}                       ─► /etc/... (fixed upstream lookup paths)
anarchy/config/{alacritty,foot,tmux,lazygit,
  hypr/hyprsunset.conf,qtengine,fcitx5,
  wireplumber,autostart}                       ─► /etc/{xdg,tmux.conf,alacritty} or /usr/share/wireplumber/
anarchy/config/git/config                      ─► git system include.path -> /usr/share/anarchy/config/git/config

anarchy/default/polkit/*.policy                ─► /usr/share/polkit-1/actions/
anarchy/default/polkit/*.rules                 ─► /usr/share/polkit-1/rules.d/ (what needs no password)
anarchy/default/environment.d/*.conf           ─► /usr/lib/environment.d/
anarchy/default/fontconfig/conf.avail/         ─► /usr/share/fontconfig/conf.avail/ (+ /etc/fonts/conf.d/50-anarchy.conf)
anarchy/default/xdg-terminal-exec/*.list       ─► /usr/share/xdg-terminal-exec/
anarchy/default/applications/mimeapps.list     ─► /usr/share/applications/mimeapps.list
anarchy/default/fonts/anarchy/anarchy.ttf      ─► /usr/share/fonts/anarchy/
anarchy/default/plymouth/*                     ─► /usr/share/plymouth/themes/anarchy/ (+ /usr/share/pixmaps/anarchy.png)
anarchy/default/wayland-sessions/anarchy.desktop ─► /usr/share/wayland-sessions/
anarchy/default/uwsm/env.d/10-anarchy          ─► /usr/share/uwsm/env.d/
anarchy/default/systemd/user/*                 ─► /usr/lib/systemd/user/
anarchy/default/systemd/system-sleep/*         ─► /usr/lib/systemd/system-sleep/ (anarchy-sleep-stats, fprintd-resume, unmount-fuse)
anarchy/applications/*.desktop & icons         ─► /usr/share/applications/ & /usr/share/icons/hicolor/256x256/apps/

images/system_files/shared/usr/lib/dracut/
  modules.d/90anarchy-splash/                  ─► dracut initramfs module (`rouse` unlock + hand-off)
images/system_files/shared/...                 ─► /etc/{greetd,pam.d,profile.d/zz-anarchy.sh,chromium/policies}
                                                  & /usr/{libexec/anarchy,share/xdg-desktop-portal,lib/systemd/user,lib/bootc/kargs.d}
images/system_files/nvidia/... (`*-nvidia`)    ─► /usr/share/anarchy/default/hypr/nvidia.lua & /usr/libexec/anarchy/hw-nvidia-display
images/system_files/{dx,vx,gx,ai}/...          ─► / (the flavours with that part)
```

During `install-desktop.sh`, vendor unit files referencing `/usr/bin/anarchy-*` are rewritten to `/usr/share/anarchy/bin/anarchy-*` so systemd services resolve Anarchy helpers before shell startup sets `PATH`.

## Platform root (`/usr/share/anarchy-platform/`)

Optional hardware/platform integration files live under `/usr/share/anarchy-platform/` when supplied by a platform package; Anarchy ships none by default, and missing files mean no overrides. No environment variable relocates this root.

- `displays.conf` — Backlight and DDC hints (`backlight-skip <glob>`, `backlight-prefer <name>`, `ddc-require-connector-ddc`) read by `anarchy-hw-display` and `anarchy-brightness-display`.
- `key-names` — `"<keysym> <name>"` overrides for the keybindings menu.
- `display-cutouts.json` — Camera cutouts avoided by the top bar (see [`anarchy-shell.md`](anarchy-shell.md)).
- `audio.json` — `hidden` and `replaced` regex rules for PipeWire nodes read by `shell/Commons/AudioNodes.qml` (`test/shell.d/audio-test.sh`).
- `fingerprint-readers` — Non-USB sysfs match lines read by `anarchy-hw-fingerprint`.

## Env bootstrap (`default/shell/common/env-bootstrap`)

Single source of truth for `ANARCHY_PATH` and dev-link-aware `PATH`. It:

- Sources `/etc/anarchy.conf` (written by `anarchy-dev-link`, removed by `anarchy-dev-unlink`) if readable; otherwise sets `ANARCHY_PATH=/usr/share/anarchy` so a stale inherited value does not linger.
- Prepends `~/.local/state/anarchy/agent-accounts/bin` (dispatchers written by `anarchy-agent-account-dispatch` for installed CLI agents), Mise shims where initialized, `$ANARCHY_PATH/bin`, then `~/.local/bin` just ahead of the system directories, so what a user installs for themselves wins over a copy in `/usr/local/bin` or `/usr/bin`. SSH sessions receive matching environment entries via `/etc/security/anarchy-ssh-env.conf`.
- Leaves Homebrew's directories where `/etc/profile.d/homebrew.sh` (the `homebrew` package) puts them, after the system's, so nothing installed with it takes the place of what the desktop runs on.
- Appends `/opt/rocm/bin` and sets `ROCM_PATH` when ROCm is present.

Sourced by `/etc/profile.d/anarchy.sh` (Bash login shells, before `/etc/profile.d/zz-anarchy.sh`), the end of `/etc/zshrc` (interactive zsh), `/usr/share/uwsm/env.d/10-anarchy` (Hyprland session via UWSM), and `default/bash/rc`.

Interactive shells then take `$ANARCHY_PATH/bin` back off `PATH` (`default/shell/common/rc`): at a prompt only `anarchy` is there, and `/usr/bin/anarchy` runs the router of `$ANARCHY_PATH`, which puts its command directory back on `PATH` for the command it runs. The session, the shell, Hyprland and the commands themselves keep calling each other by name.

`anarchy-dev-link` also writes `/etc/sudoers.d/anarchy-dev-path` (validated with `visudo -c` and removed by `anarchy-dev-unlink`) so `sudo anarchy-*` resolves commands in the linked checkout.

## First-run (`anarchy-provision-first-run`)

Triggered once per user on first graphical login (`default/hypr/autostart.lua` + `anarchy-provision-next-boot`) until `~/.local/state/anarchy/done/first-run-user` is recorded by `anarchy-done`:

- `anarchy-input-method configure --defaults` — the Fcitx engine the console keymap implies, and Anarchy's input defaults.
- `default/first-run/ssh-agent.sh`, `audio-tuning.sh`, `camera-tuning.sh` — the TPM SSH agent where there is a TPM, and hardware tuning that needs a running session.
- `anarchy-theme-set-splash` — updates splash colors cleanly when permitted.
- `default/first-run/welcome.sh`, `wifi.sh` — welcome toast and online setup prompts (`setup-agent.hook`, `setup-fingerprint.hook`).

The image enables the always-on user units for every account (`images/build_files/services.sh`) and sets the GNOME and GTK defaults through dconf (`etc/dconf/db/local.d/`), so first-run doesn't.

Completion markers live under `~/.local/state/anarchy/done/` (`anarchy-done check|mark|ensure <name>`).

## Quick reference: where does X live?

| Goal | Touch |
| --- | --- |
| Default file copied on `anarchy config edit <surface>` | `anarchy/config/<surface>` (+ `anarchy/default/anarchy/config-path.sh` if special-cased) |
| `/etc/` file required at a fixed upstream path | `images/system_files/shared/etc/` or `images/build_files/install-desktop.sh` |
| Vendor unit / drop-in / MIME / portal under `/usr/` | `anarchy/default/` or `images/system_files/shared/usr/`, wired in `install-desktop.sh` |
| File for one part only (`nvidia`, `dx`, `vx`, `gx`, `ai`) | `images/system_files/<part>/` |
| Package | `images/build_files/system.sh`, `packages.sh`, or the part's own script |
| System service on or off | `images/build_files/services.sh` |
| Boot splash & LUKS unlock dracut module | `images/system_files/shared/usr/lib/dracut/modules.d/90anarchy-splash/` |
| First-login per-user step | `anarchy/default/first-run/` wired into `anarchy/bin/anarchy-provision-first-run` |
| User-facing `anarchy-*` command | `anarchy/bin/anarchy-<group>-<verb>` — keep `GROUP_DESCRIPTIONS` in `anarchy/bin/anarchy` current |
| Built-in stock theme | `anarchy/themes/<name>/` (+ templates under `anarchy/default/themed/`) |
| User-installed theme | `~/.config/anarchy/themes/<name>/` |
| Generated current theme state | `~/.local/state/anarchy/current/` |
