# Toggles, Idle & the Screensaver

A lot of what you change day to day isn't really a setting. It's a mode you flip on for an hour and off again: night light while you're working late, do not disturb while you're presenting, stay awake while you're watching something. Anarchy calls those toggles, and they all work the same way: a hotkey, a menu entry, and a command, all hitting the same switch.

This chapter also covers what happens when you step away: the screensaver, the idle lock, and the lock screen.

### The toggle menu

`Super + Ctrl + O` opens _Trigger > Toggle_ directly, or you can walk there from the Anarchy menu (`Super + Space`). Switches for how the desktop looks sit next to it, under _Appearance_.

From the terminal, the same switches are `anarchy toggle <thing>`. Run `anarchy toggle` on its own to see the whole group.

| Toggle | Hotkey | Command |
| ------ | ------ | ------- |
| Night light | — | `anarchy toggle nightlight` |
| Silence notifications | `Super + Ctrl + Alt + ,` | `anarchy toggle notification silencing` |
| Stay awake (no idle lock) | `Super + Ctrl + I` | `anarchy toggle idle` |
| Dictation and its keys | — | `anarchy toggle dictation` |
| Crash capture | — | `anarchy toggle crash-capture` |
| Screensaver | — | `anarchy toggle screensaver` |
| [Herdr](https://herdr.dev) theme sync | — | `anarchy toggle theme sync` |
| Top bar | `Super + Shift + Space` | `anarchy toggle bar` |
| Full screen desktop (no bar, no gaps) | `Super + Ctrl + Alt + F` | `anarchy toggle fullscreen desktop` |
| Animations | — | `anarchy toggle animations` |
| Blur behind see-through windows and the bar | — | `anarchy toggle blur` |
| Touchpad | `Touchpad Toggle` key | `anarchy device touchpad` |
| Touchscreen | — | `anarchy device touchscreen` |
| Suspend | — | `anarchy toggle suspend` |
| Hybrid GPU | — | `anarchy device gpu hybrid` |

The touchpad, touchscreen, and hybrid GPU switches live under _Trigger > Hardware_ (`Super + Ctrl + H`) rather than under Toggle, since they only show up when you actually have that hardware. A touchpad or touchscreen you turn off stays off after a restart.

_Appearance_ shows and hides the menu bar and the dock and turns animations on and off. Next to them are the default workspace layout and, under _Windows_, window gaps (`Super + Shift + Backspace`) and window opacity. The battery percentage has its switch in Settings, under _Bar_, and the 1-window square aspect (`Super + Ctrl + Backspace`) has one under _Dock & Launcher_.

When the desktop has no GPU to draw with and has to draw on the CPU instead, as in most virtual machines, or when a graphics driver fails to load, Anarchy turns off animations, blur and shadows for that session and tells you so once with a notification. In Settings, _Appearance_ has a switch for each that turns it back on, and Anarchy remembers that for later sessions too.

To check a toggle from a script, use `anarchy toggle enabled`, which answers with its exit code:

```bash
anarchy toggle enabled screensaver-off && echo "screensaver is off"
```

Most toggles are a flag file under `~/.local/state/anarchy/toggles/`. The flags are named for the off state (`screensaver-off`, `suspend-off`, `bar-off`), so their presence means the feature is disabled.

### Indicators in the top bar

When a mode is on, you get a small glyph in the middle of the top bar next to the clock. Click it to turn the mode back off. See [indicators](09-the-top-bar.md#indicators) for what each one means and how to keep them always visible.

### Night light

Night light warms the screen to 4000K, and toggling it again puts it back to 6500K. Flip it from the toggle menu (`Super + Ctrl + O`) or with `anarchy toggle nightlight`. It's driven by a program called hyprsunset, which the toggle starts for you if it isn't already running.

By default, the screen stays untouched until you ask for warmth. If you'd rather have it switch by the clock, open _Setup > Config > Hyprsunset_ and replace the profile with a time profile:

```
profile {
    time = 20:00
    temperature = 4000
}
```

Then start hyprsunset at login by adding `o.launch_on_start("hyprsunset")` to `~/.config/hypr/autostart.lua`. The 4000K/6500K pair used by the toggle is fixed, so _Setup > Config > Hyprsunset_ is also where you go if you want a different temperature.

### Do not disturb

`Super + Ctrl + Alt + ,` silences notifications, and the crossed-out bell indicator sits in the top bar while it's on. Nothing is lost: silenced notifications are held back, and `Super + Shift + Alt + ,` puts the last few back on screen. See [silencing notifications](12-notices.md#silencing-notifications) for what still gets through.

### Idle

When you stop using the machine, the screensaver starts after two and a half minutes and the screen locks after five. The timings are a top-level `idle` block in `~/.config/anarchy/shell.json`:

```json
{
  "version": 1,
  "idle": {
    "screensaver": 150,
    "lock": 300
  }
}
```

Both numbers are seconds counted from the moment you went idle, not from each other. So with the defaults, the lock screen takes over at five minutes, whether or not the screensaver ran. Save the file and the shell picks up the new timings right away.

If you dismiss the screensaver before the lock deadline, that counts as activity and the pending lock is cancelled. You don't get locked out for glancing at your machine.

To stop locking on idle entirely, `Super + Ctrl + I` (or `anarchy toggle idle`) flips stay awake on, and the coffee cup indicator appears in the top bar. That's the one to hit before a long presentation or a build you want to watch. Hit it again to go back to normal. `anarchy toggle idle status` prints the current state as JSON if you need it from a script.

This is about locking and the screensaver, not power. Suspend has its own setup in [power & sleep](37-system-sleep.md).

### The screensaver

Anarchy's screensaver is ASCII art running through random text effects, one instance per monitor. Any key, click, scroll or mouse movement closes it.

You can start it on demand from _System > Screensaver_ (`Super + Esc` opens the System menu), which forces it up even if you've turned the idle screensaver off. It has no hotkey of its own by default.

`anarchy toggle screensaver` is what turns the idle one off, if you'd rather go straight from working to locked.

The logo it draws is yours to change, in Settings, under _Lock Screen_. Choose a png or svg and Anarchy converts it to ASCII. See [branding](42-branding.md).

That one is called Terminal Effects, and it's the default, but it isn't the only one. Pick _Medusa_ in the same place for translucent jellyfish swimming toward the light, in your theme's colors. Picking one shows it straight away.

_Screensavers You Added_ below it adds one from a git repository (`anarchy screensaver install <url>`), and updates or removes the ones you have. Or have your agent make one from scratch: ask for flying toasters, a starfield, or whatever you remember fondly, and the anarchy-make-screensaver skill takes it from there. A screensaver someone else made is code running on your machine, like a [plugin](46-shell-plugins.md), so install from people you trust. On a machine with no GPU to draw with, like most virtual machines, Anarchy shows Terminal Effects whatever you picked.

### The lock screen

`Super + Ctrl + L` locks the machine. That runs the lock screen from the Anarchy shell, blanks the display, resets your keyboard layout to the first one so you're not typing your password in the wrong alphabet, and, if you have it running, locks 1Password on the way out.

The lock screen takes a password, and it'll take a fingerprint too once you've set one up. That, and the other ways to authenticate, are covered in [hardware authentication](38-hardware-authentication.md).
