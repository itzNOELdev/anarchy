# Inventory: Mink bases and Omarchy runtime packages

Recorded 2026-12-11 for Tasks 5 and 6. Package queries ran inside the standard base with `ferret-pkgs` (key imported) and negativo17 multimedia enabled, as the Reynard build will have them.

## Bases

| Image | Digest | Built |
| --- | --- | --- |
| `ghcr.io/ferret-linux/mink-os` | `sha256:0c533e5d6b783ffffcabb37ee7a08657db31be82b2efe74f877f0bea017f185e` | 2026-12-11 08:45 UTC |
| `ghcr.io/ferret-linux/mink-os-nvidia` | `sha256:07bf76a009cca704b0c9682778f9197df6a79fa8822a97e6ca7893f5722ff2f0` | 2026-12-11 08:46 UTC |

- Fedora 45 (`VERSION_ID=45`, `NAME="MinkOS"`), kernel `7.3.8-300.fc45`, bootc 1.17.1.
- 1343 packages in the standard image, 1377 in the NVIDIA image.
- NVIDIA image adds: `kmod-nvidia` and `nvidia-driver` 620.85.02, `nvidia-driver-cuda(-libs)`, `nvidia-settings`, `nvidia-persistenced`, `nvidia-modprobe`, `nvidia-xconfig`, `libva-nvidia-driver`, `libnvidia-fbc`, `egl-gbm`, `egl-wayland2`, `egl-x11`, the container toolkit, `prime-run`, and an Xorg server (`xorg-x11-server-Xorg`, `xorg-x11-nvidia`, `xorg-x11-drv-libinput`). Nothing is only in the standard image.
- `nvidia-drm` `modeset` defaults to 1 in driver 620 and no base file changes it, so `reynard-nvidia` needs no modprobe file. Kernel arguments (both images): `modprobe.blacklist=nouveau,nova_core`, `rd.driver.blacklist=nouveau,nova_core`, plus Mink's latency set.
- Plymouth theme `zomac`. Helium DRM 0.23.1.1 is already installed (`/opt` relocated via `99-optfix-helium.conf`).
- `/etc/skel`: `.bash_logout`, `.bash_profile`, `.bashrc`, `.zprofile`, `.zshrc`, `.config/topgrade.toml`. Reynard adds nothing.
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

How `ferret-linux/packages` works: one directory per package or group, each with a `build.sh` that CI runs in `quay.io/fedora/fedora-bootc:latest`. A script either republishes RPMs downloaded from a COPR or Terra (`wm-noctalia`, `gui-cli`, `helium-drm`) or builds from source by writing a spec and running `rpmbuild -bb` (`pods`, `incus-ui`, `extension-manager`). The same script answers `--print-nvr` with the exact RPM file names it will produce; CI builds only unpublished names, signs every RPM with the Ferret key, uploads them to the `pkgs-rpm` release and regenerates the `ferret-pkgs` repodata on `ferret-linux.github.io`. A published name-version-release is never rebuilt. `ferret-pkgs` (priority 60) outranks Fedora, so a package placed there replaces Fedora's copy in every Ferret image that installs it; none of the names below is installed by Mink or Norix (Norix's `noctalia` 5.7 comes from Fedora and needs no Quickshell).

Checked against Fedora 45 on 2026-12-11.

#### Republish (no build)

| Packages | Source | Versions |
| --- | --- | --- |
| `hyprland` `hyprutils` `hyprlang` `hyprcursor` `hyprgraphics` `aquamarine` `hyprtoolkit` `hyprland-guiutils` `xdg-desktop-portal-hyprland` `hyprpicker` `hyprsunset` | COPR `lionheartp/Hyprland` (already used by `wm-noctalia`) | Hyprland 0.57.2, the version Omarchy runs; Fedora 45 has only hyprutils 0.7.1, hyprlang 0.6.4 and no Hyprland |
| `uwsm` | same COPR | 0.27.2 (Terra has 0.27.3) |
| `quickshell` | same COPR (also `errornointernet/quickshell`) | 0.3.2; Fedora 45 has a 0.2.1 snapshot |
| `gpu-screen-recorder` | same COPR | 6.2.1 |
| `jetbrainsmono-nerd-fonts` | Terra, beside the `hack-nerd-fonts` that `gui-cli` already republishes | 3.5.1, the release Omarchy's `ttf-jetbrains-mono-nerd-basic` packages |

One new directory, `wm-hyprland`, downloads the COPR set the way `wm-noctalia` does. `hyprwayland-scanner` and `glaze` are build-only and are not republished. Task 5 Step 3 checks that the set installs into the Mink base from Fedora and `ferret-pkgs` alone.

#### Build from this repository (soft forks)

Reynard never patches an Omarchy project. Each one it depends on is soft-forked: upstream is mirrored untouched as `itzNOELdev/<upstream-name>-fork`, so GitHub shows how far behind Reynard's copy is, and the code lives in this repository under its Reynard name, renamed and built there. Each `build.sh` in `ferret-linux/packages` builds from its folder here, the way `zutils-rs` builds from the Otter monorepo. Every one was built and its tests run in a Fedora 45 container when it was imported.

| Ferret package | Folder | Upstream (imported version), license | Build | Installs |
| --- | --- | --- | --- | --- |
| `collar` | `collar/` | `omacom/omarchy-hyprland-titlebars` 0.7.4, BSD-3-Clause/MIT | CMake against `hyprland-devel`. A Hyprland plugin must match its Hyprland build exactly, so it is built inside `wm-hyprland` and moves with it | `/usr/lib64/collar/collar.so` |
| `perk` | `perk/` | Reynard's own; its effects are adapted from `VirtCode/hypr-dynamic-cursors`, MIT | CMake against `hyprland-devel`, built for one exact Hyprland and moved with it, as `collar` is | `/usr/lib64/perk/perk.so` |
| `roam` | `roam/` | Reynard's own | CMake against `hyprland-devel`, built for one exact Hyprland and moved with it, as `collar` is |
| `snare` | `snare/` | `omacom/omasnap` 1.27.0, MIT/OFL-1.1 | CMake, Qt 6, layer-shell-qt, libdeflate; runtime `tesseract` and `tesseract-langpack-eng` (its OCR check fails without the English data) | `/usr/bin/snare` |
| `pelt` | `pelt/` | `omacom/owe` 0.2.21, MIT (declared in `meson.build`; upstream ships no license text) | Meson; mpv and ffmpeg (negativo17 multimedia in the build container); its QML plugin with CMake and Qt 6 | `pelt`, `peltd`, `pelt-render`; `peltd.service` as a user unit; the theme-set hook at `/usr/share/pelt/10-pelt-sync` |
| Bundled in `burrow` | `dook/` | `omacom/ttfx` 0.5.1, MIT | Cargo, as a Burrow dependency | linked into the Burrow executable |
| `burrow` | `burrow/` | `omacom/omarchy-screensaver` 1.3.1, MIT | Cargo, with `dook` as a path dependency; wayland-devel, libxkbcommon-devel | `/usr/bin/burrow` |
| `kit` (three RPMs) | `kit/background`, `kit/launcher`, `kit/status` | `omacom/omarchy-tiny-background` 0.1.0, `-launcher` 0.1.2, `-status` 0.1.2, MIT | make; wayland-protocols, freetype, pixman, fontconfig | `kit-background`, `kit-launcher`, `kit-status` |
| `warren` | `warren/` | `omacom/gliff` 0.5.1, MIT/BSD-2-Clause | Cargo; gtk4, libadwaita, libva, libdrm, vulkan-loader, nasm | `warren`, `warren-server`, `warren-probe` |
| `stash` | `stash/` | `omacom/folio` 0.8.7, MIT | CMake, Qt 6 | `/usr/bin/stash`, its desktop files, FileManager1 service and file-chooser portal backend |
| `albino` | `albino/` | `omacom/aether` 4.33.0, MIT | Go with Wails (webkit2gtk-4.1) and an npm-built frontend; `packageUpdateCommand` set to `reynard-update` | `/usr/bin/albino` |
| `den` | `den/` | `ipkalid/omarchy-settings` 1.7.0, MIT | qmake, Qt 6 | `/usr/bin/den` |
| `rouse` | `rouse/` | `omacom/omarchy-splashd` 0.1.2, MIT | make; libdrm, freetype, libinput, libxkbcommon, libudev | `/usr/lib/reynard-splash/rouse` |

#### Build from upstream releases (not forked)

Software Omarchy doesn't own is packaged from its own releases, unforked.

| Ferret package | Upstream (version), license | Build | Installs as |
| --- | --- | --- | --- |
| `lure` | Reynard's `lure/`, soft fork of `WhySoBad/hyprland-preview-share-picker` 0.3.1, MIT | Cargo; gtk4, gtk4-layer-shell | `lure`, obsoleting `hyprland-preview-share-picker` |
| `moult`, `moult-qt5` | Reynard's `moult/`, soft fork of `kossLAN/qtengine` 0.2.4, BSD-2-Clause | CMake, Qt 5 and 6, KF5 and KF6 config/colorscheme/iconthemes | the `qtengine` platform theme and style, obsoleting `qtengine` and `qtengine-qt5` |
| `herdr` | `herdrdev/herdr` 0.9.5, Apache-2.0 | Cargo plus Zig (Fedora has both) | upstream name |
| `reynard-nvim` | LazyVim starter, as Omarchy's `omarchy-nvim` 2026.9.21 does it | Fetch the starter and plugins at build time (nodejs, tree-sitter-cli), install under `/usr/share/reynard-nvim` | see Task 5 Step 2 |
| `usage` | `jdx/usage`, latest release | Cargo (`usage-cli`) | `/usr/bin/usage` |
| `playwright-cli` | npm `@playwright/cli` 0.1.26 | The npm package installed under `/usr/lib/node_modules` at build time, with a `/usr/bin` link; requires `nodejs` | `/usr/bin/playwright-cli` |
| `disktree` | `tobi/disktree` 0.11.0 | Repackage the x86_64 release binary, checked against its checksum | `/usr/bin/disktree` |
| `try` | `tobi/try` 1.10.1 | One Ruby script; requires `ruby` | `/usr/bin/try` |
| `ssh-tpm-agent` | `Foxboron/ssh-tpm-agent`, latest release | Go from source (Fedora's `golang`); not in Fedora 45 | upstream name |

A bootc image takes its software from RPMs only, so none of these goes through Mise or npm at runtime.

`rouse` is packaged now; building it into the initramfs waits for Task 17.

### Dropped

| Packages | Reason |
| --- | --- |
| `omarchy-themes-intros` `omarchy-themes-loops` | Theme video assets. Reynard ships the still wallpapers in each theme alongside its generated backgrounds. |
| `cliamp` `fantasi` `flowtunes` `hype` `monologue` `omacalc` `omacut` `omaview` `omawrite` `plain` `signed` `obsidian` `libreoffice-fresh` `pinta` `localsend` `google-chrome` `superwhisper-bin` `maplemono-nf-cn-basic` | Bundled or preinstalled apps; installable through Install where a route exists |
| `pacman-contrib` `expac` `yay` `base-devel` `kernel-modules-hook` `omarchy-boot-secure` | Arch tooling, bootloader, Secure Boot (Mink has `secureboot-enroll`) |
| `docker` `docker-buildx` `docker-compose` `ufw` `ufw-docker` | Podman and firewalld from Mink |
| `omarchy-power-profiles-daemon` | Mink ships upstream `power-profiles-daemon`; Omarchy's fork adds profiles for ARM machines only |
| `asdcontrol` | Apple display control for Apple hardware; not needed on x86 PCs (Intel Macs keep `ddcutil`) |
| `mise-bin` `nvim` | Mink has `mise` and `neovim` |
| `dotnet-runtime` | Installed on demand through Mise |
| `python-poetry-core` `qemu-user-static-binfmt` `tzupdate` `wlroots0.20` | Build or Arch-specific helpers; `wlroots` comes with `sway` |
| `omarchy-nvim` | Replaced by `reynard-nvim` |

## Default apps

| Role | Package | Status |
| --- | --- | --- |
| Terminal | `ghostty` 1.4.0 (`ferret-pkgs`), desktop ID `com.mitchellh.ghostty.desktop` | Available |
| Browser | `helium-drm` 0.23.1.1 | Already in Mink |
| Files | `stash`, soft-forked from Omarchy's Folio. Desktop ID `stash.desktop`; also ships `org.reynard.stash.FileManager1.service` and a file-chooser portal backend (`stash.portal`, `org.freedesktop.impl.portal.desktop.stash.service`) | Build in Task 5 |
| Editor | `neovim` 0.12.7 in Mink; `reynard-nvim` to be built | Build in Task 5 |

## Checks still to run with the packaged versions

- Hyprland loads `default/hypr/hyprland.lua` with `--config` (Task 7, once the Ferret build exists).
- Quickshell 0.3 provides every module the shell imports: `QtQuick`, `QtQuick.Controls`, `QtQuick.Effects`, `QtQuick.Layouts`, `QtQuick.Shapes`, `QtQuick.Window`, `QtQml.Models`, `Quickshell`, `Quickshell.Io`, `Quickshell.Wayland`, `Quickshell.Hyprland`, `Quickshell.I3`, `Quickshell.Networking`, `Quickshell.Bluetooth`, `Quickshell.Services.Pipewire`, `.UPower`, `.Mpris`, `.SystemTray`, `.Polkit`, `.Pam`, `.Notifications`, `.Greetd`.
- Default-app gap check (Task 12):
  - **Image preview**: `stash` renders Qt-supported formats (`qt6-qtimageformats`) and PDFs (`pdftoppm`) natively, and uses `ffmpegthumbnailer` for video; added `libheif-tools` (`heif-thumbnailer`) because `/usr/share/thumbnailers/heif.thumbnailer` lacked its binary, and added `vips-tools` (`vipsthumbnail`) because Fedora's `vips` ships only shared libraries (`reynard-menu-images` calls `vipsthumbnail`). Direct `xdg-open` on images falls back to `helium.desktop` for PNG/JPEG/GIF/WebP when `omaview` is absent.
  - **Archives**: `stash` requires `bsdtar` to list, extract, and compress archives; Fedora separates `bsdtar` from `libarchive`, so `bsdtar` was added to `packages.sh`.
  - **Removable drives**: `udisks2` (`udisks2.service` enabled) and `gvfs` / `gvfs-mtp` / `gvfs-smb` / `gvfs-nfs` are present in the image and used directly by `stash`.
  - **Printing**: `cups` (`cups.socket` and `cups.path` enabled), `cups-filters`, `cups-pk-helper`, and `system-config-printer` are installed.
  - **PDF / Helium**: `org.gnome.Papers.desktop` is not in the base image (installable later), so `xdg-open` on `.pdf` falls back to `helium.desktop`. Helium reads `/etc/chromium/policies/managed/` (populated with `reynard.json`) and ignores `chromium-flags.conf`.
