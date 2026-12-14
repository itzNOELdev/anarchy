# FAQ

Short answers to common questions, with links to the full chapters. If something is broken rather than unfamiliar, see [Troubleshooting](50-troubleshooting.md).

## First day

### How do I open the menu or start an app?

Press `Super + Space` to open the Anarchy menu (also the app launcher: start typing and hit `Enter`). `Super + Alt + Space` opens the dock/apps grid. See [windows and workspaces](08-navigation.md).

### How do I close a window?

`Super + W`. See [windows and workspaces](08-navigation.md) for tiling, moving, and resizing.

### How do I see all the hotkeys?

`Super + K` opens the interactive keybindings menu. See [hotkeys](10-hotkeys.md) for the complete reference.

### How do I install or remove software?

Open _Install_ or _Remove_ in the Anarchy menu (`Super + Space`), or use `anarchy software install <id>` / `anarchy software remove <id>`. Extra software runs via Flatpak, Mise, Homebrew, or self-contained installers without altering the OS image. See [installing and removing software](17-other-packages.md).

### How do I undo an update that went wrong?

Run `sudo bootc rollback` and reboot (or choose the previous deployment in the boot menu at startup). See [updates](47-updates.md).

### How do I change my password?

_Update > Password_ (`anarchy security password`) updates your login password and matching LUKS disk password together. See [security](49-security.md#changing-your-passwords).

## Keyboard, clock, and region

### How do I switch between keyboard layouts?

Pick layouts under _Setup > Keyboard > Keyboard Inputs_, then press `Super + I` to cycle forward and `Super + Shift + I` to cycle back. See [Keyboard, Mouse, Trackpad](35-keyboard-mouse-trackpad.md).

### How do I change the clock format to 12-hour?

Right-click the clock on the top bar to cycle formats, or set it explicitly:

```bash
anarchy bar set anarchy.clock format "dddd h:mm AP"
```

### How do I change my timezone?

Open _Setup > Region > Timezone_ in the Anarchy menu. If the clock has drifted, run _Update > Time_.

## Network and disks

### How do I change my DNS, share my Wi-Fi, or check my connection speed?

DNS lives under _Setup > Network > DNS_, Wi-Fi QR sharing under _Setup > Network > QR Code_, and speed tests under _Trigger > Speed Test > Network Speed Test_. See [networking](36-networking.md).

### How do I check how fast my disk is?

Open _Trigger > Speed Test > Disk Speed Test_ or run `anarchy disk speedtest`.

## Printers and displays

### How do I add a printer?

Printing (`cups`) is active out of the box. Open _Print Settings_ from the apps grid (`Super + Alt + Space`), choose _Add_, and select your USB or network IPP printer.

### How do I get the speakers + webcam working on my Apple Studio Display?

Connect with a compatible DisplayPort + USB-A to USB-C cable so USB audio/camera pass through alongside video; display brightness is handled by your standard brightness keys. See [monitors](34-monitors.md#apple-displays).

## Files

### How do I change where screenshots or screenrecordings are saved?

Screenshots save to `~/Pictures/Screenshots` by default. Set `SNARE_SCREENSHOT_DIR` or `ANARCHY_SCREENRECORD_DIR` inside a file under `~/.config/uwsm/env.d/` (for example `~/.config/uwsm/env.d/capture`):

```bash
export SNARE_SCREENSHOT_DIR="$HOME/Pictures/Captures"
```

Create the directory first if overriding `ANARCHY_SCREENRECORD_DIR`, then log out and back in for UWSM to pick up the new environment variable.
