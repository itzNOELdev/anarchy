# The anarchy Command

Anarchy is usually controlled through the hotkeys and the Anarchy menu (`Super + Space`). But everything they do is also a command you can type in the terminal: `anarchy`, Anarchy's CLI (command-line interface). This is particularly helpful for scripts, for your own hotkeys, and when you're having an AI agent work with you on customization or configuration.

You can see everything that's available by running `anarchy` in the terminal.

It looks something like this:

```
~ ❯ anarchy
Anarchy command center

Usage:
  anarchy <command> [args...]
  anarchy commands [--all] [--json] [--check]
  anarchy <group> --help
  anarchy <group> <command> --help

Common commands:
  anarchy update              Update Anarchy and system packages
  anarchy theme list          List available themes
  anarchy theme set <name>    Apply a theme
  anarchy font list           List available fonts
  anarchy screenshot          Take a screenshot
  anarchy debug               Print debugging information

Groups:
  agent          AI coding agents, their usage, and subscription accounts
  ascii          Text drawn as ASCII art
  audio          Audio input and output controls
  bar            Anarchy shell bar layout and settings
  battery        Battery status helpers
  bluetooth      Bluetooth device controls
  branding       About and screensaver branding
  brightness     Display and keyboard brightness
  camera         Webcam relay and image tuning
  capture        Screenshots and screen recording
  channel        Anarchy channel management (`stable` / `dev`)
  cmd            Command and shortcut helpers
  config         Edit and reset user configuration overrides
  crash          Crash notification controls
  ...
```

And you can dive deeper on every group:

```
~ ❯ anarchy capture
Capture commands — Screenshots and screen recording:
  anarchy capture color              Pick a color from the screen and copy it to the clipboard
  anarchy capture qr                 Decode a QR code from a screenshot region
  anarchy capture screenrecording    Start or stop screen recording
  anarchy capture screenshot         Take a screenshot
  anarchy capture text               Extract text from a screenshot region with OCR
  anarchy capture webcam resize      Resize the active webcam recording overlay
  ...
```

The real output also lists the options each command takes.

Every command takes `--help` too, whether you ask a whole group (`anarchy capture --help`) or a single command (`anarchy capture screenshot --help`).

### Opening the menu from the terminal

The Anarchy menu is scriptable as well, which is handy for your own hotkeys. `anarchy menu` opens it at the root, and you can jump straight to any point in the tree by naming it: `anarchy menu summon appearance.theme` goes right to the theme picker, `anarchy menu toggle system` opens the system menu and closes it again if it's already up, and `anarchy menu close` puts it away.

### Diagnostics

Run `anarchy debug --no-sudo --print` to print diagnostics and write `/tmp/anarchy-debug.log` without a sudo prompt. See [troubleshooting](50-troubleshooting.md) for more.
