# The reynard Command

Reynard is usually controlled through the hotkeys and the Reynard menu (`Super + Space`). But everything they do is also a command you can type in the terminal: `reynard`, Reynard's CLI (command-line interface). This is particularly helpful for scripts, for your own hotkeys, and when you're having an AI agent work with you on customization or configuration.

You can see everything that's available by running `reynard` in the terminal.

It looks something like this:

```
~ ❯ reynard
Reynard command center

Usage:
  reynard <command> [args...]
  reynard commands [--all] [--json] [--check]
  reynard <group> --help
  reynard <group> <command> --help

Common commands:
  reynard update              Update Reynard and system packages
  reynard theme list          List available themes
  reynard theme set <name>    Apply a theme
  reynard font list           List available fonts
  reynard screenshot          Take a screenshot
  reynard debug               Print debugging information

Groups:
  agent          AI coding agents, their usage, and subscription accounts
  ascii          Text drawn as ASCII art
  audio          Audio input and output controls
  bar            Reynard shell bar layout and settings
  battery        Battery status helpers
  bluetooth      Bluetooth device controls
  branding       About and screensaver branding
  brightness     Display and keyboard brightness
  camera         Webcam relay and image tuning
  capture        Screenshots and screen recording
  channel        Reynard source-tree mode (`stable` / `dev`)
  cmd            Command and shortcut helpers
  config         Edit and reset user configuration overrides
  crash          Crash notification controls
  ...
```

And you can dive deeper on every group:

```
~ ❯ reynard capture
Capture commands — Screenshots and screen recording:
  reynard capture color              Pick a color from the screen and copy it to the clipboard
  reynard capture qr                 Decode a QR code from a screenshot region
  reynard capture screenrecording    Start or stop screen recording
  reynard capture screenshot         Take a screenshot
  reynard capture text               Extract text from a screenshot region with OCR
  reynard capture webcam resize      Resize the active webcam recording overlay
  ...
```

The real output also lists the options each command takes.

Every command takes `--help` too, whether you ask a whole group (`reynard capture --help`) or a single command (`reynard capture screenshot --help`).

### Opening the menu from the terminal

The Reynard menu is scriptable as well, which is handy for your own hotkeys. `reynard menu` opens it at the root, and you can jump straight to any point in the tree by naming it: `reynard menu summon theme` goes right to the theme picker, `reynard menu toggle system` opens the system menu and closes it again if it's already up, and `reynard menu close` puts it away.

### Diagnostics

Run `reynard debug --no-sudo --print` to print diagnostics and write `~/.local/state/reynard/debug.log` without a sudo prompt. See [troubleshooting](50-troubleshooting.md) for more.
