---
name: reynard
description: >
  REQUIRED for end-user customization of a Reynard desktop, and when editing ANY file in ~/.config/
  (hypr, reynard, foot, kitty, ghostty). Triggers: Hyprland, keybindings, monitors, window
  rules, gaps, borders, blur, opacity, animations, workspaces, the bar, dock and widgets, themes, fonts,
  backgrounds, terminal config, default apps (browser, terminal, editor), web apps, installing software,
  environment variables, keyboard layouts, region formats, power profiles, night light, idle, lock screen,
  screenshots, screen recording, reminders, and user-facing reynard commands. Not for Reynard source
  development (`reynard dev link`). Making a new theme, shell plugin, app, or screensaver follows
  reynard-make-theme, reynard-make-plugin, reynard-make-app, or
  reynard-make-screensaver instead, and
  reporting a bug or contributing upstream follows reynard-contribute.
---

# Reynard Skill

Manage Reynard Linux systems - an atomic Fedora-based desktop with Hyprland.

This skill is for end-user customization on installed systems.
It is not for contributing to Reynard source code.

## Topic Guides

Deeper instructions for common areas live next to this file. Read the
matching guide before starting:

- [`hyprland.md`](hyprland.md) - keybindings, monitors, window look and feel, keyboard and touchpad, window rules
- [`shell.md`](shell.md) - the Reynard shell: bar layout, dock, built-in widgets, idle behavior
- [`theming.md`](theming.md) - switching and tweaking themes, backgrounds, fonts, icons, and the boot screen
- [`apps.md`](apps.md) - default apps, web app and TUI launchers, installing and removing software
- [`system.md`](system.md) - environment variables, toggles, region, power, network, audio, security, updates
- [`hooks.md`](hooks.md) - automation hooks that run on system events
- [`capture.md`](capture.md) - screenshots, screen recordings, OCR and QR capture, and file sharing

Making something new has a skill of its own: `reynard-make-theme`, `reynard-make-plugin`, `reynard-make-app`, and `reynard-make-screensaver`. Reporting a bug or contributing a fix upstream follows `reynard-contribute`.

## Critical Safety Rules

Before any action that interrupts the session, including sleep, locking in Tiny (which signs out and closes apps), restarting the shell, or audio recovery, tell the user what will happen and wait for their go-ahead.

For privileged commands, follow the Privilege Escalation rules below: `sudo` when a terminal is available for the password prompt, `pkexec` with a reason for its dialog when it is not. Do not wrap commands that already manage privilege elevation themselves.

**For end-user customization tasks, NEVER modify anything in `/usr/share/reynard/`** - but READING is safe and encouraged.

This directory is owned by the reynard package. Any local changes will be
overwritten on the next `reynard update`.

```
/usr/share/reynard/     # READ-ONLY - NEVER EDIT (reading is OK)
├── bin/                    # Command source (run them through `reynard`)
├── config/                 # Default config templates
├── themes/                 # Stock themes
├── default/                # System defaults
├── shell/                  # Reynard shell source and defaults
└── install/                # Installation scripts
```

**Reading `/usr/share/reynard/` is SAFE and useful** - do it freely to:
- Understand how reynard commands work: `reynard theme set --help` or `cat "$REYNARD_PATH/bin/reynard-theme-set"`
- See default configs before customizing: `cat "$REYNARD_PATH/config/reynard/shell.json"`
- Check stock theme files to copy for customization
- Reference default hyprland settings: `cat /usr/share/reynard/default/hypr/*`

**Always use these safe locations instead:**
- `~/.config/` - User configuration (safe to edit)
- `~/.config/reynard/themes/<custom-name>/` - Custom themes
- `~/.config/reynard/hooks/` - Custom automation hooks

If the request is to develop Reynard itself, this skill is out of scope. Follow repository development instructions instead of this skill.

## Privilege Escalation

For an interactive script or command run in a visible terminal, use `sudo` for
privileged work. Reynard may grant passwordless `sudo` access to particular
commands, and the terminal is the appropriate place to request a password
when one is needed.

Use `pkexec` only when the caller cannot interact with a terminal or cannot
enter a password there, such as a command launched by an agent or a graphical
background process. Do not replace `sudo` with `pkexec` merely because a
command changes system state.

When you run `pkexec` yourself, give the password dialog a reason. Without one, the dialog shows who is asking (when it can tell) and the command, shortened once the command gets long. That tells the person what will run, but not why. Set the reason directly before `pkexec`, in the same shell command, using one array for both:

```bash
cmd=(install -d -m 0755 /etc/myapp)
reynard shell -q reynard.polkit expect "${cmd[*]}" "Claude needs a system configuration directory for MyApp"
pkexec "${cmd[@]}"
```

The reason appears only on a prompt whose command line matches the one you gave it. That is the command after `pkexec`, with each argument joined by single spaces. A bare program name also matches the full path pkexec finds for it. Keep `pkexec`'s own options out of the array (`pkexec --user postgres "${cmd[@]}"`), because they are not part of the command line. The array keeps the two in step. Typing the command twice may not match, because globs, `$` and quoting expand differently inside a string. If they don't match, nothing fails: the dialog just has no reason. The reason replaces the line that names who is asking, and it is shown on a single line, so name yourself and keep it short. Your command still appears on its own line beneath the reason, so don't repeat it. A reason is used once, by the next matching prompt within a minute, and only the latest one is kept. Give each `pkexec` its own reason, and run them one at a time.

## System Architecture

Reynard is built on:

| Component | Purpose | Config Location |
|-----------|---------|-----------------|
| **Fedora bootc** | Base OS | `/etc/`, `~/.config/` |
| **Hyprland** | Wayland compositor/WM | `~/.config/hypr/` |
| **Reynard shell** | Bar, dock, notifications, panels, OSD (Quickshell) | `~/.config/reynard/shell.json` |
| **Launcher/menus** | Quickshell menu | `~/.config/reynard/extensions/reynard-menu.jsonc` |
| **Ghostty** (default), foot, Kitty | Terminals | `~/.config/<terminal>/` |
| **UWSM** | Session and its environment | `~/.config/uwsm/env.d/` |

The default apps are Ghostty, Helium (browser), Neovim (editor), and Stash (files); [`apps.md`](apps.md) has the full list and how to change each.

## Command Discovery

Reynard ships a single `reynard` CLI that dispatches to all `reynard-*` binaries via `reynard <group> <action>`. Always use this form — it is self-documenting and stable. The `reynard-*` binaries live in `$REYNARD_PATH/bin`, which an interactive shell keeps off `PATH`, so `reynard-theme-set` typed at a prompt is not found; read their source there.

```bash
# List every documented command and its summary (--all includes hidden commands)
reynard commands

# Show the commands inside a group
reynard theme --help
reynard refresh --help
reynard restart --help

# Show help for a specific command (does not execute it)
reynard theme set --help

# Machine-readable listing (binary, route, summary, args, aliases)
reynard commands --json

# Read a command's source to understand it
cat "$REYNARD_PATH/bin/reynard-theme-set"
```

### Command Groups

Run `reynard --help` for the full list. The most common groups:

| Group | Purpose | Example |
|-------|---------|---------|
| `reynard default` | Default browser, terminal, editor, agent | `reynard default browser firefox` |
| `reynard refresh` | Reset config to defaults (backs up first) | `reynard refresh shell` |
| `reynard restart` | Restart a service/app | `reynard restart shell` |
| `reynard toggle` | Toggle feature on/off | `reynard toggle idle` |
| `reynard theme` | Theme and background | `reynard theme set <name>` |
| `reynard font` / `icons` | Monospace font, app icon set | `reynard font set <name>` |
| `reynard bar` / `dock` | Bar and dock layout | `reynard bar position bottom` |
| `reynard hyprland` | Windows, monitors, layouts | `reynard hyprland monitor scaling --monitor DP-1 1.5` |
| `reynard display` | Text scaling everywhere | `reynard display text size 14` |
| `reynard device` | Touchpad, touchscreen, keyboard top row | `reynard device touchpad off` |
| `reynard plugin` | Manage/clone shell plugins | `reynard plugin clone reynard.clock` |
| `reynard hook` | Install automation hooks | `reynard hook install theme-set <script>` |
| `reynard software` | Optional software through Flatpak, Mise, Homebrew or upstream installers | `reynard software install firefox` |
| `reynard webapp` / `tui` | Launchers for web apps and terminal apps | `reynard webapp install` |
| `reynard launch` | Launch apps | `reynard launch browser` |
| `reynard capture` | Screenshots, recordings, OCR, QR | `reynard capture screenshot` |
| `reynard region` | Date and number formats, China edition | `reynard region formats da` |
| `reynard powerprofiles` | Power profile per power source | `reynard powerprofiles set battery power-saver` |
| `reynard setup` | Interactive setup wizards | `reynard setup hostname` |
| `reynard security` | Passwords, login, sudo, and remote access | `reynard security fingerprint` |
| `reynard agent` | Coding agents and accounts | `reynard agent account list` |
| `reynard reminder` | Desktop notification reminders | `reynard reminder 15 "Pickup Jack"` |
| `reynard update` | System image, Flatpak, mise, and Brew updates | `reynard update` |

## Configuration Locations

Hyprland config lives in `~/.config/hypr/` — see [`hyprland.md`](hyprland.md).
The Reynard shell (bar, notifications, plugins, idle) is configured in
`~/.config/reynard/shell.json` — see [`shell.md`](shell.md).

### Terminals

```
~/.config/foot/foot.ini
~/.config/kitty/kitty.conf
~/.config/ghostty/config
```

**Command:** `reynard restart terminal`

### Other Configs

| App | Location |
|-----|----------|
| btop | `~/.config/btop/btop.conf` |
| fastfetch | `/etc/fastfetch/config.jsonc` default; `~/.config/fastfetch/config.jsonc` user override |
| lazygit | `~/.config/lazygit/config.yml` |
| starship | `~/.config/starship.toml` |
| git | `~/.config/git/config` (name and email: `reynard setup git`) |
| tmux | `~/.config/tmux/tmux.conf` (`reynard restart tmux`) |
| Shell aliases and exports | `~/.bashrc` |
| Desktop environment variables | `~/.config/uwsm/env.d/` (see [`system.md`](system.md)) |
| Which app opens a file type | `~/.config/mimeapps.list` (see [`apps.md`](apps.md)) |

## Safe Customization Patterns

### Edit User Config Directly

For simple changes, edit the live path in `~/.config/`. If the config is a symlink to a regular file, write through the link and keep it in place. Before editing an existing config, record its device and inode and make a copy in a private, timestamped directory under `${XDG_STATE_HOME:-$HOME/.local/state}/reynard/agent-backups/`. If the backup fails, stop before editing.

```bash
# 1. Read and back up the current config
config="$HOME/.config/hypr/bindings.lua"
backup_root="${XDG_STATE_HOME:-$HOME/.local/state}/reynard/agent-backups"
[[ -f $config ]] &&
  original_id=$(stat -Lc '%d:%i' -- "$config") &&
  mkdir -p -- "$backup_root" &&
  backup_dir=$(mktemp -d -- "$backup_root/$(date +%Y%m%d-%H%M%S).XXXXXX") &&
  backup="$backup_dir/bindings.lua" &&
  cp -- "$config" "$backup" &&
  cat -- "$backup"

# 2. Edit the live config path only if its identity and contents still match
[[ -f $config && $(stat -Lc '%d:%i' -- "$config") == "$original_id" ]] &&
  cmp -s -- "$config" "$backup"

# 3. Apply changes
# - Hyprland: auto-reloads on save, but MUST validate with `hyprctl reload` and `hyprctl configerrors`
# - Reynard shell: shell.json and user plugin code under ~/.config/reynard/plugins/ hot-reload on save
# - Menus/launcher: ~/.config/reynard/extensions/reynard-menu.jsonc hot-reloads on save
# - Terminals: apply with `reynard restart terminal` (reloads running terminals; foot picks changes up in new windows)
```

After applying the edit, record the output of `stat -Lc '%d:%i' -- "$config"` as `edited_id` and the full output of `sha256sum < "$config"`, including the trailing `  -`, as `edited_checksum`. When giving the user the command below, include assignments for both recorded values and the two absolute paths, quoting each value so the command works in a new shell. Restore only when requested. If the guard fails, show what the restore would replace and ask before proceeding.

```bash
[[ -f $config && $(stat -Lc '%d:%i' -- "$config") == "$edited_id" &&
  $(sha256sum < "$config") == "$edited_checksum" ]] &&
  cp -- "$backup" "$config"
```

### Reset to Defaults -- ALWAYS SEEK USER CONFIRMATION BEFORE RUNNING

When customizations go wrong:

```bash
# Reset specific config (creates backup automatically)
reynard refresh shell
reynard refresh hyprland

# The refresh command:
# 1. Backs up current config with timestamp
# 2. Copies default from $REYNARD_PATH/config/
# 3. Restarts the component where the refresh needs it (e.g. `refresh shell`)
```

## Verify Desktop Changes

- Read the running value or observe the requested behavior in the desktop.
- Read the saved setting and check that it matches the running state and the user's request.
- Report any mismatch or check you could not make.

## System Commands

```bash
reynard update                  # Full system update
reynard version                 # Show Reynard version
reynard debug --no-sudo --print # Debug info (ALWAYS use these flags)
reynard system lock             # Lock screen, or log out when run inside a Tiny session
reynard system shutdown         # Shutdown
reynard system reboot           # Reboot
reynard system logout           # Log out
reynard system firmware         # Reboot into the BIOS/UEFI setup
reynard system tiny status      # Read whether Tiny is active or armed
reynard system tiny on          # Enable Tiny and reboot immediately
reynard system tiny off         # Disarm Tiny for future logins and reboot if Tiny is active
```

**IMPORTANT:** Always run `reynard debug` with `--no-sudo --print` flags to avoid interactive sudo prompts that will hang the terminal.

## Troubleshooting

```bash
# Get debug information (ALWAYS use these flags to avoid interactive prompts)
reynard debug --no-sudo --print

# Reset specific config to defaults
reynard refresh <app>

# Refresh specific config file
# config-file path is relative to ~/.config/
# eg. `reynard refresh config hypr/hyprland.lua` will refresh ~/.config/hypr/hyprland.lua
reynard refresh config <config-file>

# Set aside every Hyprland override in $HOME, so the image's defaults apply
reynard config reset hyprland

# Go back to the previous system image (needs a reboot; ~/.config stays as it is)
sudo bootc rollback
```

Both undo things the user may want to keep: confirm with the user before running either.

## Decision Framework

When user requests system changes:

1. **Is it a stock reynard command?** Use it directly
2. **Is it a config edit?** Edit in `~/.config/`, never `/usr/share/reynard/`
3. **Is it a theme customization?** Follow [`theming.md`](theming.md); overlay or fork into `~/.config/reynard/themes/`, never edit a stock theme
4. **Is it automation?** Follow [`hooks.md`](hooks.md); use `reynard hook install` and the hook `.d` directories
5. **Is it a software install?** Use `reynard software install <id>` when the catalog has it (`reynard software list`), else Flatpak for desktop apps, Homebrew for command-line tools or Mise for runtimes. The system image is read-only, so never `dnf install`; see [`apps.md`](apps.md)
6. **Is it which app opens something?** Use `reynard default ...` or `xdg-mime`; see [`apps.md`](apps.md)
7. **Is it an environment variable?** `~/.bashrc` for terminals, `~/.config/uwsm/env.d/` for the desktop; see [`system.md`](system.md)
8. **Is it built-in shell/plugin code?** Follow [`shell.md`](shell.md); clone it with `reynard plugin clone`, never edit the packaged copy
9. **Unsure if command exists?** Run `reynard commands` (or `reynard <group> --help` for one group)

### Reminder Requests

When the user asks to set a reminder, use `reynard reminder <minutes> [message]` directly. Convert natural language durations to minutes and title-case short reminder labels when appropriate.

```bash
reynard reminder 15 "Pickup Jack"
reynard reminder 60 "Check laundry"
reynard reminder show
reynard reminder clear
```

## Out of Scope

This skill intentionally does not cover Reynard source development. Do not use this skill for:
- Editing files in `/usr/share/reynard/` (`bin/`, `config/`, `default/`, `shell/`, `themes/`, etc.)
- Running `reynard dev ...` commands

## Example Requests

- "Change my theme to catppuccin" -> `reynard theme set catppuccin`
- "Add a keybinding for Super+E to open file manager" -> Check existing bindings first, then use `o.rebind` to replace one or `o.bind` to add one in `~/.config/hypr/bindings.lua`
- "Configure my external monitor" -> `reynard hyprland monitor scaling|resolution|rotate --monitor <name> ...`; edit `~/.config/hypr/monitors.lua` only for the extras in hyprland.md (disabled outputs, 10-bit, VRR, unlisted modes)
- "Make the window gaps smaller" -> Edit `~/.config/hypr/looknfeel.lua` (`reynard hyprland window gaps toggle` turns them off entirely)
- "Make windows square" -> `reynard hyprland corners sharp`
- "Turn on night light" -> `reynard toggle nightlight` (for a schedule, see `system.md`: hyprsunset must also be started from `autostart.lua`)
- "Make Firefox my default browser" -> `reynard default browser firefox` (installs it first if it's missing)
- "Use Kitty instead of Ghostty" -> `reynard default terminal kitty` (Kitty is part of the image)
- "Open PDFs in another app" -> `xdg-mime default <app>.desktop application/pdf`
- "Add YouTube as an app" -> `reynard webapp install "YouTube" https://youtube.com <icon-url>`
- "Show a 12-hour clock" -> `reynard bar set reynard.clock format "h:mm AP"`
- "Move the bar to the bottom" -> `reynard bar position bottom`
- "Keep my laptop awake" -> `reynard toggle idle stay-awake`
- "Add a Danish keyboard layout" -> `kb_layout = "us,dk"` in `~/.config/hypr/input.lua` (or `reynard setup keyboard`)
- "Set an environment variable for all apps" -> A file in `~/.config/uwsm/env.d/`, applied at next login
- "Make text bigger everywhere" -> `reynard display text size <9-20>`
- "Set a reminder to pickup jack in 15 minutes" -> `reynard reminder 15 "Pickup Jack"`
- "Show my reminders" -> `reynard reminder show`
- "Clear all reminders" -> `reynard reminder clear`
- "Customize the catppuccin theme colors" -> Overlay: put an edited `dark.toml` or `light.toml` in `~/.config/reynard/themes/catppuccin/`, then re-apply the theme (see `theming.md`)
- "Run a script every time I change themes" -> Install it with `reynard hook install theme-set <script>`
- "Change how workspace labels are rendered" -> Clone `reynard.workspaces`, which switches the bar to `<username>.workspaces`, then edit the clone
- "Lock after ten minutes" -> Set `idle.lock` to `600` in `~/.config/reynard/shell.json`
- "Reset shell/bar to defaults" -> `reynard refresh shell`
- "Record my screen" -> `reynard screenrecord --fullscreen`, then `reynard screenrecord --stop-recording` (see `capture.md`)
- "Report this bug to Reynard" -> Follow the reynard-contribute skill
