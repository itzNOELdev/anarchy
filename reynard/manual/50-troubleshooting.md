# Troubleshooting

This chapter covers common problems and recovery paths. For quick "how do I..." questions, see [the FAQ](51-faq.md).

If your issue isn't listed here, run `reynard debug` in a terminal (`reynard debug --no-sudo --print` for a non-interactive log in `~/.local/state/reynard/debug.log`), then attach it to [an issue](https://github.com/reynard-linux/reynard/issues).

## Starting up and updates

### I can't type the LUKS disk password at startup

Full-disk unlock runs in the initramfs (`rouse`) before Bluetooth starts. Use the built-in laptop keyboard, a wired USB keyboard, or a keyboard on a 2.4 GHz dongle.

### An update broke my system

Roll back cleanly to the previous bootc image deployment:

```bash
sudo bootc rollback
sudo systemctl reboot
```

If the broken deployment won't reach a terminal, select the previous boot entry in the boot menu at startup, log in, and run `sudo bootc rollback`. If the issue is caused by a personal config change under `~/.config/` rather than the OS image, see [resetting to the defaults](44-dotfiles.md#resetting-to-the-defaults).

## Logging in

### My password is rejected at login or sudo

Check `Caps Lock` and the keyboard layout first: a password with symbols in it reads differently on another layout. Wrong attempts never lock the account, they only make the next prompt wait two seconds. If the password is forgotten, another administrator on the computer can set a new one with `sudo passwd <your-username>`.

### My password is accepted, but I return to the login screen

A broken session environment file under `~/.config/uwsm/env.d/` or a broken startup config can exit the Hyprland session immediately.

Press `Ctrl + Alt + F2`, sign in at the text console, and check the current boot's user logs:

```bash
journalctl --user -b -t uwsm_env-preloader --no-pager
```

If an environment file failed (for example `99-custom`), move it out of `env.d/`:

```bash
mkdir -p ~/.config/uwsm/disabled
mv -i ~/.config/uwsm/env.d/99-custom ~/.config/uwsm/disabled/
```

Remember that `bootc rollback` restores `/usr`, not `~/.config/`, so user configuration errors must be fixed or reset (`reynard config reset <surface>`) inside `$HOME`.

### The desktop won't start, or the machine has too little memory for it

Tiny mode strips Hyprland down to a minimal bar (`Super + Space` launcher + workspaces/clock/battery) without the full Quickshell desktop, animations, or panels.

To boot into Tiny mode once from the boot menu:

1. Stop at the boot menu during startup (`Shift` or `Esc` on GRUB/BLS).
2. Press `e` to edit the boot entry and append `reynard.tiny` to the kernel command line (`linux ...`), then boot.

To switch persistently between full desktop and Tiny mode:

- Enable: **System -> Reboot into Tiny** (`Ctrl` held in the System menu) or `reynard system tiny on`
- Disable: `reynard system tiny off`
- Check status: `reynard system tiny status`

In Tiny mode, locking signs out to the greeter, Wi-Fi uses `nmtui`, Bluetooth uses `reynard bluetooth`, and themes switch with `reynard theme set <name>`.

## Keyboard and display

### All my Super hotkeys stopped working

On some ASUS ROG and TUF laptops, `Fn + Super` toggles a hardware Windows-key lock with no on-screen indicator. Press `Fn + Super` once to unlock it.

### Some apps are huge on my display

GTK and X11 apps default cleanly when scaled per display, or pick `1x` scaling for a display in the display panel (`Super + Ctrl + D`) and restart oversized apps. See [monitors](34-monitors.md#when-some-apps-come-out-oversized).

## Hardware

### Is all my hardware working?

Run `reynard rollcall` in a terminal to check Wi-Fi, Bluetooth, audio input/output, display backlight, touchpad, GPU rendering, battery, and failed systemd units:

```bash
reynard rollcall
```

You can narrow it to specific checks such as `reynard rollcall wifi bluetooth`. No `sudo` is required and no personal data is printed.

### Wi-Fi, Bluetooth, audio, or the trackpad stopped working

Open _Update > Troubleshooting_ in the Reynard menu (`Super + Space`) to restart Audio, Wi-Fi, Bluetooth, or the Trackpad module without rebooting. A notification says how it went.

### My external speakers aren't playing

Click the speaker icon on the right side of the top bar (`Super + Ctrl + A`) and choose the desired output sink and per-app stream routing.

### My laptop speakers sound off

On supported laptops, Reynard applies speaker frequency tuning automatically. Check or disable it with `reynard audio tuning status` and `reynard audio tuning off`.

### Suspend doesn't work reliably

Hide suspend from the system menu with `reynard toggle suspend`. Run it again to restore suspend. See [power & sleep](37-system-sleep.md).
