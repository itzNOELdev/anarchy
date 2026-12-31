# Updates

One menu entry keeps everything current: _Update > Reynard_ in the Reynard menu (`Super + Space`), or `reynard update` in the terminal. It stages the next OS image in the background via `bootc` and updates your user-installed software without touching your home directory.

When a new update is waiting, an update indicator appears beside the clock on the top bar.

![The update icon next to the clock in the top bar](images/update-available.webp)

### What an update does

Because Reynard ships as immutable OCI images rather than packages updated one by one, an update:

1. Downloads and stages the next Reynard image deployment (`sudo bootc upgrade --quiet`) while your current desktop continues running normally.
2. Updates your user Flatpaks (`flatpak update`), Mise tools (`mise upgrade`) and Homebrew packages (`brew upgrade`), and re-renders your active theme when rebooting into the new deployment.
3. Prompts you to reboot into the staged image when finished.

It doesn't ask for your password, unless a [`post-update` hook](44-dotfiles.md) of yours uses `sudo`; then it asks once at the start. Your personal files and overrides under `~/.config/` are left untouched.

### Rolling back bad updates

If anything misbehaves after booting into a new image, return to your previous deployment:

```bash
sudo bootc rollback
sudo systemctl reboot
```

You can also pick the previous boot entry directly at startup if the desktop fails to start. User software under `$HOME` and `/var` stays intact across rollbacks.

If the problem comes from an edit in `~/.config/` rather than the OS image, see [resetting to the defaults](44-dotfiles.md#resetting-to-the-defaults).

### Firmware updates

Firmware is not part of `reynard update`. Many laptops and peripherals receive BIOS, SSD, and dock firmware through the Linux Vendor Firmware Service (`fwupd`). Run _Update > Firmware_ (`reynard update firmware`) to refresh and apply available firmware updates.

When you need to enter UEFI settings directly, hold `Alt` in the system menu (`Super + Escape`) so _Reboot_ becomes _Reboot to BIOS_, or run `reynard system firmware`.

### Editions

_Update > Edition_ switches which Reynard image you boot: Standard (`sx`), Gaming (`gx`) or Developer (`dx`). Reynard picks the `-nvidia` build by itself when it detects an NVIDIA GPU. Your files and user-installed software stay where they are, but the machine reboots into the new image. From a terminal, run `reynard update image switch <sx|gx|dx>`, and check the current one with `reynard update image current`.

For a pinned dated tag or a custom registry, use `sudo bootc switch <image-ref>` yourself.

### Channels

Reynard also has two channels via _Update > Channel_ (`reynard channel set <stable|dev>`). A channel is **not** an edition: any of the images above can run in either mode.

| Channel | What it does | Who it's for |
| --- | --- | --- |
| `stable` | Uses the read-only `/usr/share/reynard` tree shipped inside your bootc image | Everyone |
| `dev` | Links `REYNARD_PATH` to the desktop source tree at `~/reynard/reynard` inside the monorepo checkout, so local edits take effect across reboots | Contributors testing changes to Reynard itself |

Check which mode you are in with `reynard channel current`. Switching to `dev` needs a local git checkout and a reboot; it does not change the OS image.
