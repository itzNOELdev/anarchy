# Boot splash and login screen

Anarchy draws the drive-unlock prompt at boot with `rouse` (a native DRM/KMS daemon), and the login screen after it with Quickshell: the same centered five-band Anarchy wordmark and password field. The boot splash replaces Plymouth in the image's dracut initramfs; the login screen replaces SDDM and runs under greetd.

## The boot splash

The dracut module `90anarchy-splash` (in the image's `system_files/shared/usr/lib/dracut/modules.d/`) builds it into every kernel's initramfs when `images/build_files/initramfs.sh` runs dracut with `--add 'ostree anarchy-splash' --omit plymouth`. It installs `/usr/lib/anarchy-splash/rouse` (shipped by the `rouse` package) and `systemd-reply-password`, the `session`, `stop`, `answer`, `power-button` and `layouts` scripts from `default/splash/`, the Noto Sans Mono font, the XKB data, compose tables and libinput quirks, early keyboard, touchpad, HID, I2C and TPM drivers, and its own units. It depends on dracut's `drm`, `systemd-initrd` and `crypt` modules, so unlocking stays systemd-cryptsetup's.

The module's generator turns the splash on when `splash` or `rhgb` is on the kernel command line, and off with `plymouth.enable=0`, `rd.plymouth=0` or `rd.anarchy.splash=0`. Either way it masks Plymouth's boot units for the real root, leaving its shutdown units to `anarchy-shutdown-splash`. With the splash on, it masks the console and Plymouth password agents and enables three units:

- `anarchy-splash.service` starts `session` in the background before `cryptsetup-pre.target`, and survives the initramfs' final kill so the splash stays up through switch-root.
- `anarchy-splash-ask-password.path` watches `/run/systemd/ask-password`. Its service hands each request to the splash: it writes the prompt and a request the splash shows, and `reply-luks` sends the typed passphrase to systemd-cryptsetup's socket through `systemd-reply-password`, then reports a wrong passphrase when the same cryptsetup process asks again. A request that arrives while the splash is not up, or after it was dismissed, goes to `systemd-tty-ask-password-agent` on the console.
- `anarchy-splash-switch-root.service` runs just before switch-root (below).

`session` does what it did under Plymouth's hook:

- It waits up to 8 seconds for a GPU's own KMS driver with a `connected` output, as plymouthd does, then settles for the firmware framebuffer (simpledrm), or any native GPU if no firmware framebuffer remains. Once a native connector is connected, the splash draws on every native GPU with display connectors, the firmware's boot display first.
- It keeps those GPUs out of runtime power management while the splash is up, since amdgpu powers a GPU with no display connected down, and it then misses a display plugged in.
- It exports `rouse`'s XKB settings from what `layouts` made of `/etc/vconsole.conf` when dracut built the image (`/usr/lib/anarchy-splash/vconsole.conf`): its XKB settings with a plain US among the machine's layouts where they lack one, and without layout shortcuts (`grp:` and `grp_led:` options), or libxkbcommon's defaults (US) when it names none. A first layout that types no Latin letters starts in US instead. The image is built once for every machine, so this is the image's console layout, not the machine's.
- It runs `/usr/lib/anarchy-splash/rouse` directly on the selected DRM devices (`ANARCHY_SPLASH_DRM_DEVICES`). `rouse` watches DRM udev `remove` events and modeset errors, so when the firmware framebuffer goes away under it (the GPU's own driver bound late), it exits with status `2` and `session` starts it again on that GPU.

In the prompt:

- The field shows dots, or the password itself when toggled with the eye inside its right edge or Tab (automatically hiding again after 15 seconds of inactivity, on submit or when the field hides), or while Alt+F8 is held. Control characters never go into the password, since a shown password can't show them.
- Where the layout is other than plain US, a keyboard in the bottom-right corner names the layout being typed in, and a click, tap or Shift+Tab switches to the next.
- Escape, or the splash ending, dismisses it, and the waiting request moves to the console agent, which prompts on the TTY.

### Unlocking with the TPM

`anarchy-security-tpm-unlock` adds a `systemd-tpm2` token to the LUKS2 header with `systemd-cryptenroll`, sealed to PCR 7 and optionally a PIN. Nothing else has to know: with no `tpm2-device=` option, systemd-cryptsetup tries the header's tokens before it asks for a passphrase, and the initramfs carries the TPM drivers and the token plugin. A token with a PIN asks for it through the same password request, so the splash shows it like any other, and one that can't be unsealed (another PCR 7, a cleared TPM) is followed by the passphrase prompt.

Only root can read the header, so `anarchy-tpm-unlock-status.service` notes at boot whether there is such a token in `/run/anarchy/tpm-unlock`, which Settings reads through `anarchy security tpm unlock --status`.

With no prompt up within half a second, as when the TPM unlocks the drive, `rouse` rolls the wordmark's bars until the login screen or the desktop takes over.

### Into the real root

Before switch-root, `switch-root-handoff` writes `anarchy-splash-stop.service` into `/run/systemd/system`, wanted by the emergency, rescue, multi-user and graphical targets and ordered after `anarchy-splash-hold.service` and before the login screen and the console login, plus an `emergency.service` drop-in that stops the splash first. When `/sysroot/etc/crypttab` still has a volume that will ask for a passphrase in the real root, the splash stops there. Otherwise it stays up: the handoff keeps `anarchy-splash.service` known to the real root's systemd and enables `anarchy-splash-hold.service`, which holds the display until the login screen takes it.

With autologin, `anarchy-splash-stop.service` leaves the splash running and the login takes it down, so the wordmark's bars keep rolling while the system and the user's services come up: the image's `/etc/pam.d/greetd` runs `default/splash/stop --login` after `pam_systemd`, just before the compositor starts. `/etc/pam.d/greetd-greeter` does the same for an autologin that failed, and `anarchy-splash-hold.service` takes the splash down when no login comes. On an NVIDIA card there is no picture to hold (see below), so the holder ends at once, leaves the splash rolling, and `anarchy-splash-stop.service` takes it down just before the login screen.

The splash's output goes to the kernel log (`journalctl -b -k`).

### Updating the boot image

The initramfs is part of the image: every image build runs dracut with the splash module for each kernel, so a new `rouse`, a change to `default/splash/` or to the module reaches machines with the next image, and nothing on the machine rebuilds it.

### Colors

The boot splash draws in the theme's splash colors, copied into the initramfs at startup from `anarchy/splash-colors` on the ESP — the one place readable before the disk is unlocked, since the initramfs is the same for every machine and carries no per-machine settings. `anarchy-theme-set-splash-colors` publishes there on every theme change; where it cannot (no ESP mounted, or before the first theme write), the splash keeps `rouse`'s built-in Tokyo Night colors.

### Scales

The boot splash's layout is defined in logical units (framebuffer divided by the scale), and the login screen's window logical size is the mode divided by the monitor's scale. The two only agree when rouse's scale is the monitor's, so the monitors' saved scales are published to the ESP as `anarchy/splash-scale` (one `<mode> <scale>` line per monitor, mode in `WxH` form, or `*` for a monitor with a saved scale but no chosen mode), by `anarchy-theme-set-splash-scale` from the monitor settings state. A user `.path` unit on that state file republishes whenever a panel save changes it — and once at login, to heal a missing or stale ESP copy — replacing the file atomically and only when its contents change; with no saved scales it removes the ESP file instead. The writer runs under a passwordless sudoers rule for `wheel`; where it cannot publish (no ESP mounted, a user outside `wheel`), the splash keeps its built-in scale rule. Scales set only in `hypr/monitors.lua` are not tracked: the panel's saved settings are the source, and at the splash a `*` entry still gives a panel-saved scale at whatever mode `monitors.lua` picks. The initramfs start script copies that file into `/run/anarchy-splash/scale`, which `rouse` reads to pick each output's scale (exact mode first, then the wildcard), falling back to its built-in rule where no entry matches. The start script reads the files from the ESP's mountpoint when the ESP is already mounted, and otherwise waits briefly for the block devices to appear, then mounts the ESP partition read-only.

### Multiple GPUs

`rouse` opens every DRM card listed in `ANARCHY_SPLASH_DRM_DEVICES`, allocates double-buffered dumb framebuffers on each connected output, and draws directly into each GPU's dumb buffers without needing Mesa, DMA-BUF imports, or a Wayland compositor.

## The login screen

greetd runs `default/splash/greeter` as the `greeter` user: Hyprland with `default/splash/greeter.lua`, which runs Quickshell on `ui/greeter.qml`. It runs Hyprland itself, not `start-hyprland`, whose restart after a crash comes up in safe mode without the greeter; greetd starts a new greeter instead. `ui/greeter.qml` draws the splash's window for one user, the eye, Alt+F8 and Tab, and the layout keyboard and Shift+Tab included, sends the password to greetd, which checks it through PAM, and asks greetd to start `default/splash/login-session` (Anarchy's Hyprland under uwsm, with its output in the journal) before Hyprland exits.

The keyboard layouts come from `layouts`, as at the boot splash (`greeter` exports them), and the layout keyboard switches them with `hyprctl switchxkblayout`. Left Alt + Right Alt, which switched a non-Latin layout at SDDM's greeter, switches only on the desktop now. As at the boot splash, the pointer shows only once it moves with the field up.

`anarchy-system-login` writes all of `/etc/greetd/config.toml`: the user the login screen signs in, and autologin (greetd's `initial_session`, run once a boot). Both kinds of session run under greetd's PAM service, which the image's `/etc/pam.d/greetd` extends: it sets `XDG_SESSION_TYPE=wayland` and `XDG_SESSION_DESKTOP=Hyprland` (`default/splash/login-session.env`) before Fedora's stack runs `pam_systemd`, since greetd sets neither and logind would record a `tty` session, whose idle state it takes from the VT. greetd removes `XDG_SESSION_CLASS` after PAM, so `default/splash/login-session` restores `XDG_SESSION_CLASS=user` for uwsm to pass to the systemd user manager. A password login unlocks oo7 through `pam_oo7`; autologin has no password to unlock it with, so its session (`login-session --passwordless`) runs GNOME Keyring with a passwordless keyring instead.

Before greetd starts, `anarchy-system-wait-drm` (`etc/systemd/system/greetd.service.d/10-anarchy-wait-drm.conf`) waits for a GPU's own driver to replace simpledrm where it binds late, so neither kind of session starts Hyprland on a card that goes away under it.

After sleep, `anarchy-system-login-recover` (from drop-ins on systemd's sleep services) restarts the display manager when no session holds a local seat: a greeter or autologin that couldn't start while the sleep froze `user.slice` leaves greetd failed once systemd stops restarting it; SDDM stayed up without either (#19271).

## The handoff to the desktop

From the drive unlock to the desktop, the screen goes from the splash's last frame to the shell's in-process startup cover (`shell/services/BackgroundIntro.qml`), which draws the theme's splash background and centered five-band Anarchy logo. Without autologin, the splash hands over to the login screen's window the same way, and the holder keeps the picture across the login screen into the desktop.

### Reveal

After Enter, `rouse` hides the password field and leaves the centered Anarchy wordmark on the theme's splash background. Once the shell's desktop and wallpaper (or the held opening frame of a login intro) are ready, the cover first fades out the logo (160 ms), pauses briefly on the splash background (40 ms), and then releases the held intro (`intro-play`) as the background fades out (280 ms). Bar widget registration pauses during the reveal so the fade stays smooth.

### The picture

- **The console stays in graphics mode.** `rouse` pre-opens `/run` before `switch_root` so on shutdown it checks `anarchy-splash-hold/adopt` via `faccessat`. When `anarchy-splash-hold` created `adopt` for a graphical handoff, `rouse` leaves the VT in `KD_GRAPHICS` mode with its keyboard off (instead of restoring `KD_TEXT`), and releases each active scanout framebuffer via `DRM_IOCTL_MODE_CLOSEFB` so closing the DRM fd does not disable the scanning-out plane. With `text_mode = false` in `[terminal]`, which `anarchy-system-login` writes, Anarchy's greetd leaves the console in that mode for the greeter and every session instead of switching it to text (a greetd without the key ignores it). It still clears the console, so whatever shows of it is blank, and the greeter's output goes to the journal (`anarchy-greeter`), as the session's does, rather than onto it. A console login (`getty`) and the emergency shell reset the console through `TTYReset=yes`; the greeter's and the desktop's Hyprland take it through logind.
- **The display stays lit.** The last close of a DRM device puts the kernel console's picture back (`drm_lastclose`), and the stop closes the splash's. `anarchy-splash-hold.service` (`default/splash/hold`), which the late hook pulls in from `graphical.target` alone, opens every non-NVIDIA card `rouse` (or a legacy sway) has open just before the stop, drops DRM master if its own open made it the master, and lets go once logind holds them all for a desktop session, whose compositor keeps them open from there. It keeps holding across the login screen — its files stay open when the greeter's Hyprland exits, so `drm_lastclose` never puts the blank console back before the desktop session starts — and lets go 20 seconds after the stop, or after the login screen lets go, if no desktop session has taken them by then, and at once when the display manager stops or isn't there (`BindsTo=display-manager.service`). It skips NVIDIA DRM devices so the splash's exit runs `drm_lastclose` cleanly before Hyprland modesets; a console login, rescue or emergency boot doesn't start it. It logs to the journal as `anarchy-splash-hold`.
- **Hyprland takes over the last frame without a modeset.** This bullet and the next two need an aquamarine and a Hyprland with Omarchy's splash patches, which Anarchy does not ship (see Limits); the stock ones ignore the variable, and the options are set only where they exist. A patched aquamarine, with `AQ_SPLASH_ADOPT=1` in the compositor's environment, adopts a display that is already lit in the mode Hyprland wants, picture and all. It also sends no empty (SDR) HDR metadata where the kernel holds none, as Hyprland commits on displays that support HDR, since i915 and amdgpu modeset for it. It adopts whatever is lit, so the variable is set, for the greeter's Hyprland and for the desktop session, only while the holder still holds, when the picture is the splash's: `/run/anarchy-splash-hold/adopt` exists from the stop until a desktop session takes a display, and `greeter` and uwsm's `env.d/10-anarchy` set the variable only while it does, so the splash's last frame goes to the login screen and the login screen's last frame to the desktop. A session started from the login screen gets it too, while the holder still holds. The first login after first-boot setup gets it too, for the picture setup paints (above).
- **Hyprland keeps it until the next window is up.** On a display it adopted, Hyprland holds the adopted picture until a layer with the namespace `misc:startup_hold_layer` names is opaque, for 5 seconds at most: the startup cover's (`overlay:anarchy-background`, `default/hypr/looknfeel.lua`) in the desktop session, the greeter's window (`overlay:anarchy-splash`, `greeter.lua`) at the login screen. Displays it didn't adopt start as usual.
- **No cursor.** Hyprland shows its own cursor as soon as it starts, over the held picture, so the desktop session sets `cursor:hide_at_startup`: no cursor until the client under the pointer sets one or the pointer moves. The startup cover sets a blank one before its window shows (Quickshell's `WlrLayershell.cursorShape`), so the cursor first shows on the desktop. The greeter starts with `cursor:invisible` instead.
- **No zoom.** Hyprland's `monitorAdded` animation would zoom a display's first frames in over the held picture, so the desktop session turns it off, for displays plugged in later too; the greeter has no animations.

## Limits

- **A short black gap before the login screen or the desktop.** With the stock aquamarine and Hyprland that Anarchy ships, the compositor's first, empty frame replaces the splash's last one, so the display is black until the next window draws (about 0.7 seconds before the desktop in an autologin VM).
- **The splash's root.** After switch_root the splash's processes keep the deleted initramfs as their root until the stop, and with it `rouse` and its libraries in memory. The console-free handoff relies on that, so it stays as it is for now; giving the splash the real root needs the console's mode handled another way first.
- **From the login screen to the desktop.** When the greeter's Hyprland exits, logind switches the console back to text mode and the kernel's console takes the display, before greetd starts the session, so a blank console shows between the two. The holder covers only the splash's handoff, to the desktop or to the login screen.
- **10-bit and wide-gamut monitor rules.** `rouse` draws 8-bit SDR dumb buffers, so it leaves `max bpc` at 8 and the colorspace at its default. A monitor rule with `bitdepth = 10` or `cm = "wide"` changes them, which the kernel applies only with a modeset, so that display goes black once at the handoff.
- **A key file that can't be read.** systemd-cryptsetup asks for the passphrase on the console when a volume's key file can't be read (a USB stick that isn't plugged in), and the late hook can't foresee that, so the prompt is hidden under the splash and the boot waits there; Escape doesn't help in the real root, where the console keeps its keyboard off. Plymouth showed such prompts. A boot-only drop-in that orders `anarchy-splash-stop.service` before `systemd-ask-password-console.service` and pulls it in, with `TTYReset=yes` as `emergency.service` has, would fix it, once tested on hardware.

## Colors

All three surfaces take only their colors from the theme. `anarchy-theme-set` runs `anarchy-theme-set-splash`, which resolves `splash_background`, `splash_foreground`, `splash_accent` and `splash_error` from `colors.toml` (falling back to `background`, `foreground`, `accent` and `red`) and hands them to `anarchy-theme-set-splash-colors`. That runs as root under a passwordless sudoers rule for `wheel` and exactly four six-digit hex arguments (`etc/sudoers.d/anarchy-theme-splash`), and writes `/var/lib/anarchy/login/shutdown.png` (rendered by `anarchy-theme-set-splash-icon` as the 1080×1080 Anarchy mark shaded in five horizontal bands from the accent on black), then `/var/lib/anarchy/login/colors` for the login screen, and the same colors to `anarchy/splash-colors` on the ESP for the boot splash (above). `anarchy-theme-set-splash` skips the write when that file already holds the colors and the shutdown icon is in place, so the writer adds a line to `colors` when the shutdown icon did not take them, and the next theme change tries again. A user outside `wheel` changes none of them. `anarchy-provision-first-run` writes the theme's colors at the first login.

## Where Plymouth still runs

Plymouth draws the shutdown splash, the Anarchy icon on black shaded from the theme's `splash_accent` (`/var/lib/anarchy/login/shutdown.png`, falling back to `default/plymouth/shutdown.png`), from its own shutdown units: they start it as the login screen stops, it takes the display once the desktop session lets go of it, and it follows the shutdown into the initramfs. `shell/services/ShutdownCover.qml` fades into that same file before handing displays over so the transition to Plymouth has no color shift or icon jump.

