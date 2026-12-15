# Installer system setup and hardware fixes

Omarchy's installer (`install/`, removed in Task 2) ran system steps that an image has to do at build time instead, and about a hundred machine-specific hardware fixes. This records where each goes. Every file named here is readable after the removal with `git show d2558ba4f:<path>`.

## System steps (`install/config/`, `install/login/`, `install/post-install/`)

| Step | What it did | Anarchy |
| --- | --- | --- |
| `enable-services.sh` | Enabled cups, avahi, resolved, NetworkManager, power-profiles-daemon, oomd, docker, `omarchy-shutdown-ramfs.timer`; masked `NetworkManager-wait-online` | Mink already enables all but docker (Podman instead) and the shutdown timer; the image enables what the desktop adds (greetd, user presets) in Task 6/7. `NetworkManager-wait-online` stays as Mink has it |
| `theme-system.sh` | Chromium/Chrome `initial_preferences` with the system color scheme | Helium policy and initial preferences (Task 12) |
| `browser-policy.sh` | Created writable managed-policy dirs for Chrome and Chromium | Helium policy dir from the image (Task 12); the helper moved to `default/helpers/browser-policy.sh` |
| `increase-lockout-limit.sh` | `pam_faillock` deny=10, unlock_time=120 | `/etc/security/faillock.conf` in the image (Task 7) |
| `lockscreen-pam.sh` | `omarchy-apply-lock` (lock screen PAM stack) | PAM file shipped in the image (Task 7) |
| `ssh-command-path.sh` | `PATH` default in `pam_env.conf` so SSH commands see agent, Mise and user bins | The sshd PAM session reads `/etc/security/anarchy-ssh-env.conf` and supplies the Anarchy paths to remote commands (Task 9). |
| `ssh-keepalive.sh` | `ServerAliveInterval 15`, `ServerAliveCountMax 3` | `/usr/etc/ssh/ssh_config.d/20-anarchy-keepalive.conf` in the image (Task 6) |
| `ntsync.sh` | `modules-load.d/ntsync.conf` | Check Mink's kernel loads ntsync on demand; else `/usr/lib/modules-load.d/` (Task 6) |
| `language.sh`, `locale.sh`, `region.sh` | Locale generation, `/etc/locale.conf`, region environment | Fedora ships all locales as langpacks; language and region become user actions on first login (configuration.md) |
| `login/greetd.sh` | `omarchy-system-login --reset`, enable greetd | Task 7 |
| `post-install/udev.sh` | Shure MV7+ udev rule | `/usr/lib/udev/rules.d/` in the image (Task 6) |
| `pacman-keyring.sh`, `post-install/pacman.sh`, `docker.sh`, `firewall.sh`, `snapper.sh` | Arch keyring, pacman config, Docker, ufw rules, Snapper | Dropped: Fedora, Podman, firewalld and bootc rollbacks replace them |

## Hardware fixes (`install/hardware/`)

The spec gives hardware support to Mink, so Anarchy does not carry these. The x86 ones are worth offering to Mink, where every Ferret image gains them; that is the project owner's call, made with the Mink maintainers.

Tied to Anarchy's own desktop features, revisit in Task 8:

- `speaker-tuning.sh` (LV2 plugins for the shipped speaker tunings, used by the audio tuning feature) and the per-machine speaker tunings it serves.
- `razer.sh` (OpenRazer, so Razer keyboard lighting follows the theme).
- `low-memory.sh` and `gpu-memory.sh` (memory profiles for local AI). `gpu-memory.sh` called `omarchy-apply-gpu-memory`, removed with the boot tools (`git show 0bb5a6770:bin/omarchy-apply-gpu-memory`); it set `ttm.pages_limit` on unified-memory AMD and Intel GPUs through the bootloader, which on bootc is `rpm-ostree kargs` or a DMI-matched `kargs.d` entry.
- `framework/qmk-hid.sh` (Framework 16 keyboard lighting from the theme).

Generic x86 support, candidates for Mink. The Cam Link, MT7925, Zenbook A16, HP ZBook, ASUS mixer and Intel LPMD fixes were removed from Anarchy in 974894746 and deliberately not ported: hardware support comes from Fedora's kernel, firmware and packages as they ship, with no per-model workarounds:

- Intel: `thermald.sh`, `lpmd.sh`, `sof-firmware.sh`, `video-acceleration.sh`, `ipu7-camera.sh`, `fred.sh`, `fix-wifi7-eht.sh`.
- AMD: `rocm.sh` (btop GPU panel).
- Wireless and Bluetooth: `bluetooth.sh`, `bluetooth-privacy.sh`, `set-wireless-regdom.sh`, `fix-bcm43xx.sh`, `fix-ath12k-board-data.sh`, `fix-mt7925-bluetooth.sh`, `xbox-controllers.sh` (Mink ships xpadneo already).
- Input and devices: `fix-synaptic-touchpad.sh`, `fix-surface-keyboard.sh`, `surface.sh`, `dell-xps-touchpad-haptics.sh`, `fix-elgato-camlink-4k.sh`, `fix-yt6801-ethernet-adapter.sh`, `framework16.sh`, `asus-rog.sh`.
- Intel Macs: `apple/fix-t2.sh`, `fix-spi-keyboard.sh`, `fix-suspend-nvme.sh`, `fix-facetimehd.sh`, `fix-mbp16-1-gpu-order.sh`.
- Single models (kernel arguments, quirks, firmware): the `acer/`, `asus/`, `hp/`, `lenovo/`, `intel/` and `anduril/` boot, display, sleep, touchpad, camera and speaker fixes. Kernel arguments in an image apply to every machine, so model-specific ones need Mink's mechanism (or a DMI-matched udev or systemd unit) rather than `kargs.d`.

ARM-only fixes (`qualcomm/`, `raspberrypi/`, `radxa/`, `n1x.sh`, `gb10/`, `fix-n1x-gpu-memory.sh`, the Snapdragon Lenovo, Microsoft and Samsung models, `nvidia/dgx-spark-boot.sh`) are out of scope with the other non-x86 code.
