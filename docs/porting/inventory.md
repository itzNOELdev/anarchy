# Inventory: Mink bases and Omarchy runtime packages

Recorded 2026-12-11 for Tasks 5 and 6. Package queries ran inside the standard base with `ferret-pkgs` (key imported) and negativo17 multimedia enabled, as the Anarchy build will have them.

## Bases

| Image | Digest | Built |
| --- | --- | --- |
| `ghcr.io/ferret-linux/mink-os` | `sha256:0c533e5d6b783ffffcabb37ee7a08657db31be82b2efe74f877f0bea017f185e` | 2026-12-11 08:45 UTC |
| `ghcr.io/ferret-linux/mink-os-nvidia` | `sha256:07bf76a009cca704b0c9682778f9197df6a79fa8822a97e6ca7893f5722ff2f0` | 2026-12-11 08:46 UTC |

- Fedora 45 (`VERSION_ID=45`, `NAME="MinkOS"`), kernel `7.3.8-300.fc45`, bootc 1.17.1.
- 1343 packages in the standard image, 1377 in the NVIDIA image.
- NVIDIA image adds: `kmod-nvidia` and `nvidia-driver` 620.85.02, `nvidia-driver-cuda(-libs)`, `nvidia-settings`, `nvidia-persistenced`, `nvidia-modprobe`, `nvidia-xconfig`, `libva-nvidia-driver`, `libnvidia-fbc`, `egl-gbm`, `egl-wayland2`, `egl-x11`, the container toolkit, `prime-run`, and an Xorg server (`xorg-x11-server-Xorg`, `xorg-x11-nvidia`, `xorg-x11-drv-libinput`). Nothing is only in the standard image.
- `nvidia-drm` `modeset` defaults to 1 in driver 620 and no base file changes it, so `anarchy-nvidia` needs no modprobe file. Kernel arguments (both images): `modprobe.blacklist=nouveau,nova_core`, `rd.driver.blacklist=nouveau,nova_core`, plus Mink's latency set.
- Plymouth theme `zomac`. Helium DRM 0.23.1.1 is already installed (`/opt` relocated via `99-optfix-helium.conf`).
- `/etc/skel`: `.bash_logout`, `.bash_profile`, `.bashrc`, `.zprofile`, `.zshrc`, `.config/topgrade.toml`. Anarchy adds nothing.
- Enabled system units include `NetworkManager`, `bluetooth`, `firewalld`, `power-profiles-daemon`, `upower`, `udisks2`, `rtkit-daemon`, `systemd-resolved`, `systemd-oomd`, `systemd-homed`, `accounts-daemon`, `cups.socket`, `avahi-daemon`, `sshd`, `kmsconvt@`, the ZFS units and the `ferret-*` units. Enabled globally for users: `pipewire.socket`, `pipewire-pulse.socket`, `wireplumber.service`. No display manager is enabled.
- Vendor drop-ins already present that overlap Omarchy's: `/usr/lib/sysctl.d/70-ferret.conf`, `/usr/lib/tmpfiles.d/thp.conf`, `coredump.conf`, Mink's zram, journald and systemd limits. Task 6 keeps Mink's where both set the same thing and records any Omarchy value it keeps on top.

## Omarchy runtime packages

From `install/omarchy-base.packages` (196 entries; `omarchy-x86_64-only.packages` is empty).

### Already in Mink (43)

`alsa-utils` `avahi` `bash-completion` `bat` `bluez` `bolt` `brightnessctl` `btop` `crun` `cups` `cups-filters` `cups-pk-helper` `ddcutil` `dosfstools` `exfatprogs` `eza` `ffmpeg` `fontconfig` `fzf` `ghostscript` `git` `gum` `inotify-tools` `jq` `kmscon` `less` `libsecret` `libyaml` `man-db` `nss-mdns` `plymouth` `podman` `ripgrep` `rtkit` `socat` `starship` `system-config-printer` `udisks2` `unzip` `wireless-regdb` `wireplumber` `wl-clipboard` `zoxide`. Also in Mink under Fedora names: `fd-find` (fd), `neovim` (nvim), `vim-minimal` (vi), `qt6-qtbase`, `google-noto-*` fonts, `python3-gobject`, `tesseract-langpack-eng`, `adwaita-cursor-theme`, `hostname` (inetutils), `qemu-user-static`, `luajit`, `tpm2-tss`, `mise`, `cliphist`, `otter`, `brew-helpers`, `flatpak`.

### Install from Fedora (same or Fedora name)

| Omarchy (Arch) | Fedora |
| --- | --- |
| `fcitx5` `fcitx5-chewing` `fcitx5-chinese-addons` `fcitx5-gtk` `fcitx5-hangul` `fcitx5-mozc` `fcitx5-qt` `fcitx5-table-extra` | same |
| `greetd` `sway` `seatd` `xdg-desktop-portal-gtk` `xdg-terminal-exec` `xdg-user-dirs` | same (greetd 0.10.3, sway 1.12) |
| `grim` `slurp` `wtype` `pamixer` `ffmpegthumbnailer` `imagemagick` `qrencode` `zbar` `tesseract` `yt-dlp` | same |
| `fastfetch` `inxi` `plocate` `tldr` `tree-sitter-cli` `whois` `lazygit` `tmux` `luarocks` `uv` `nodejs` `ruby` `cmake` `fakeroot` `bluez-tools` | same |
| `gvfs-mtp` `gvfs-nfs` `gvfs-smb` `gnome-disk-utility` `gnome-keyring` | same (gnome-keyring 51.1 is still in Fedora 45, available as the keyring fallback) |
| `networkmanager` | `NetworkManager` (in Mink) |
| `qt6-declarative` `qt6-multimedia` `qt6-svg` `qt6-wayland` `qt6-imageformats` | `qt6-qtdeclarative` `qt6-qtmultimedia` `qt6-qtsvg` `qt6-qtwayland` `qt6-qtimageformats` (6.11.2) |
| `libvips` `terminus-font` `xorg-xrandr` `woff2-font-awesome` `mariadb-libs` `postgresql-libs` `lua51` | `vips` `terminus-fonts` `xrandr` `fontawesome-fonts-all` `mariadb-connector-c` `libpq` `compat-lua` |
| `gnome-themes-extra` | not in Fedora 45: use `adw-gtk3-theme` (Norix does) |
| `ttf-jetbrains-mono-nerd-basic` | `jetbrains-mono-fonts-all` plus Mink's `nerdfontssymbolsonly-nerd-fonts`, or a Ferret build of JetBrains Mono Nerd Font so the family name `JetBrainsMono Nerd Font` in configs keeps working (Task 5 decides; Ferret already builds `hack-nerd-fonts`) |
| `pi-coding-agent` | same (0.80.3; the AI agents feature's default agent) |
| Secret Service, Norix style | `oo7-daemon` `oo7-portal` `pam_oo7` 0.7.3, `gcr` 4.4.1 |

### From `ferret-pkgs`

`ghostty` 1.4.0, `satty` 0.23.0, `helium-drm` (already in Mink), `starship` and `mise` (in Mink).

### Too old in Fedora

| Package | Fedora 45 | Omarchy uses | Why it matters |
| --- | --- | --- | --- |
| `quickshell` | 0.2.1 (git 2026-02-09) | 0.3.2 | The shell imports `Quickshell.Networking` and `Quickshell.Bluetooth`, which 0.2.1 lacks |
| `hyprutils` `hyprlang` `hyprcursor` `hyprgraphics` | 0.7.1, 0.6.4, 0.1.11, 0.1.5 | versions Hyprland 0.57 requires | Hyprland 0.57 cannot build against them |

### Needs a Ferret build (Task 5)

Desktop-critical, in build order:

1. Hyprland stack for Hyprland 0.57.x (Omarchy runs 0.57.2; the config is Lua): `hyprwayland-scanner`, `glaze`, `hyprutils`, `hyprlang`, `hyprcursor`, `hyprgraphics`, `aquamarine`, `hyprtoolkit`, `hyprland`, `hyprland-guiutils`, `xdg-desktop-portal-hyprland`, `hyprpicker`, `hyprsunset`, `hyprland-preview-share-picker`. None is in Fedora 45 at a usable version. Source: repackage a maintained Fedora build of the stack (as `helium-drm/build.sh` repackages a COPR) or build from upstream tags.
2. `uwsm` (not in Fedora 45).
3. `quickshell` 0.3.x.
4. `omarchy-hyprland-titlebars` (Hyprland plugin from `omacom`; must be built against the same Hyprland).
5. Omarchy's own desktop programs from `omacom`: `omasnap` (screenshots and annotation), `owe` (wallpaper engine, video backgrounds), `omarchy-screensaver`, `ttfx` (text effects used by the about and screensaver screens), `qtengine` (Qt theming), `omarchy-tiny-background`, `omarchy-tiny-launcher`, `omarchy-tiny-status` (tiny mode).
6. `gpu-screen-recorder` (screen recording; not in Fedora or negativo17).
7. `flea` from the `thisisgm/flea` release tarball, with its desktop file, FileManager1 service and portal files.
8. `anarchy-nvim`: Anarchy's LazyVim setup with cached plugins, modelled on Omarchy's `omarchy-nvim` (2026.9.21).
9. A JetBrains Mono Nerd Font package if Task 5 keeps the family name.

For the AI agents feature: `herdr`, `omarchy-local-ai`, `playwright-cli`, `usage` (jdx; also installable with Mise). Optional tools: `disktree`, `tobi-try`, `gliff` (Hyprland remote desktop), `ssh-tpm-agent`. Task 5 builds these after the desktop-critical set, or Task 13 routes them through Mise, Brew or an installer where upstream offers one.

`omarchy-splashd` (native boot splash) waits for Task 17.

### Dropped

| Packages | Reason |
| --- | --- |
| `omarchy-themes-intros` `omarchy-themes-loops` | Theme video assets; each theme ships one generated wallpaper instead |
| `aether` `cliamp` `fantasi` `flowtunes` `folio` `hype` `monologue` `omacalc` `omacut` `omaview` `omawrite` `plain` `signed` `obsidian` `libreoffice-fresh` `pinta` `localsend` `google-chrome` `superwhisper-bin` `maplemono-nf-cn-basic` | Bundled or preinstalled apps; installable through Install where a route exists |
| `pacman-contrib` `expac` `yay` `base-devel` `kernel-modules-hook` `omarchy-boot-secure` | Arch tooling, bootloader, Secure Boot (Mink has `secureboot-enroll`) |
| `docker` `docker-buildx` `docker-compose` `ufw` `ufw-docker` | Podman and firewalld from Mink |
| `omarchy-power-profiles-daemon` | Mink ships upstream `power-profiles-daemon`; Omarchy's fork adds profiles for ARM machines only |
| `asdcontrol` | Apple display control for Apple hardware; not needed on x86 PCs (Intel Macs keep `ddcutil`) |
| `mise-bin` `nvim` | Mink has `mise` and `neovim` |
| `dotnet-runtime` | Installed on demand through Mise |
| `python-poetry-core` `qemu-user-static-binfmt` `tzupdate` `wlroots0.20` | Build or Arch-specific helpers; `wlroots` comes with `sway` |
| `omarchy-nvim` | Replaced by `anarchy-nvim` |

## Default apps

| Role | Package | Status |
| --- | --- | --- |
| Terminal | `ghostty` 1.4.0 (`ferret-pkgs`), desktop ID `com.mitchellh.ghostty.desktop` | Available |
| Browser | `helium-drm` 0.23.1.1 | Already in Mink |
| Files | Flea (`thisisgm/flea`, MIT, Rust; v0.4.3 ships x86_64 release tarballs). Desktop ID `com.thisisgm.flea.desktop`; also ships `com.thisisgm.flea.FileManager1.service` and a file-chooser portal backend (`flea.portal`, `org.freedesktop.impl.portal.desktop.flea.service`); user keys in `~/.config/flea/keys.toml` | Not packaged for Fedora: Ferret build from the release tarball (Task 5) |
| Editor | `neovim` 0.12.7 in Mink; `anarchy-nvim` to be built | Build in Task 5 |

## Checks still to run with the packaged versions

- Hyprland loads `default/hypr/hyprland.lua` with `--config` (Task 7, once the Ferret build exists).
- Quickshell 0.3 provides every module the shell imports: `QtQuick`, `QtQuick.Controls`, `QtQuick.Effects`, `QtQuick.Layouts`, `QtQuick.Shapes`, `QtQuick.Window`, `QtQml.Models`, `Quickshell`, `Quickshell.Io`, `Quickshell.Wayland`, `Quickshell.Hyprland`, `Quickshell.I3`, `Quickshell.Networking`, `Quickshell.Bluetooth`, `Quickshell.Services.Pipewire`, `.UPower`, `.Mpris`, `.SystemTray`, `.Polkit`, `.Pam`, `.Notifications`, `.Greetd`.
- Image preview, archives, removable drives and printing with the shipped apps (Task 12).
