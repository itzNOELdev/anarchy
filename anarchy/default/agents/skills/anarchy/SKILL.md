---
name: anarchy
description: >
  REQUIRED for end-user customization of an Anarchy desktop, and when editing ANY file in ~/.config/
  (hypr, anarchy, foot, kitty, ghostty). Triggers: Hyprland, keybindings, monitors, window
  rules, gaps, borders, blur, opacity, animations, workspaces, the bar, dock and widgets, themes, fonts,
  backgrounds, terminal config, default apps (browser, terminal, editor), web apps, installing software,
  environment variables, keyboard layouts, region formats, power profiles, night light, idle, lock screen,
  screenshots, screen recording, reminders, and user-facing anarchy commands. Not for Anarchy source
  development (`anarchy dev link`). Making a new theme, shell plugin, or app follows
  anarchy-make-theme, anarchy-make-plugin, or anarchy-make-app instead, and
  reporting a bug or contributing upstream follows anarchy-contribute.
---

# Anarchy Skill

Manage Anarchy Linux systems - an atomic Fedora-based desktop with Hyprland.

This skill is for end-user customization on installed systems.
It is not for contributing to Anarchy source code.

## Before editing user config

Before reading an existing config, check that it resolves to a regular file. Back it up to a private directory under `${XDG_STATE_HOME:-$HOME/.local/state}/anarchy/agent-backups/`. Stop if the backup fails. Preserve the home-relative path so files with the same name stay distinct. For a file outside your home, use a unique backup name and record the full original path. For a symlink, resolve the target once and use that same path for the backup, edit, and undo. Edit only what you need to change.

```bash
rel=.config/hypr/bindings.lua  # Use the actual path relative to your home
backup_root="${XDG_STATE_HOME:-$HOME/.local/state}/anarchy/agent-backups"
IFS= read -r -d '' target < <(realpath -ez -- "$HOME/$rel") &&
  [[ -f $target ]] &&
  mkdir -p -- "$backup_root" &&
  backup=$(mktemp -d "$backup_root/edit.XXXXXXXX") &&
  destination=$backup/$rel &&
  mkdir -p -- "${destination%/*}" &&
  cp -- "$target" "$destination" &&
  printf 'Backup: %q\nOriginal file: %q\n' "$destination" "$target"
```

Before creating a new config file, record its path and that it is absent. For a dangling symlink, resolve the missing target the same way with `realpath -mz`, record that path as absent, and create the target while preserving the symlink. Undo either creation by removing the file you created and any empty directories you created for it.

Before running a setting command or reset, read what it changes. For every file the command may create, remove, or rewrite, record whether it exists. For a symlink, record the link path and its exact target using `readlink -z` with the same NUL-delimited `read` as above, even if the target is missing. Back up existing regular files, including resolved targets. Stop if an affected path resolves to a non-regular file or a backup fails.

For a setting change, record the exact prior values and absent keys, including any legacy keys the command removes. After applying the change, record the values and absences it left. Finish with the observed result and one line giving the exact undo and any needed reload. Before undoing, read the affected settings again. If any differs from what you applied, tell the user what changed and ask before restoring it. To undo, remove files the command created, restore replaced links, and restore saved contents to the recorded paths. If a file has changed since your edit, restore only the keys or lines you changed and remove any overrides you added.

## Topic Guides

Deeper instructions for common areas live next to this file. Read the
matching guide before starting:

- [`hyprland.md`](hyprland.md) - keybindings, monitors, window look and feel, keyboard and touchpad, window rules
- [`shell.md`](shell.md) - the Anarchy shell: bar layout, dock, built-in widgets, idle behavior
- [`theming.md`](theming.md) - switching and tweaking themes, backgrounds, fonts, icons, and the boot screen
- [`apps.md`](apps.md) - default apps, web app and TUI launchers, installing and removing software
- [`system.md`](system.md) - environment variables, toggles, region, power, network, audio, security, updates
- [`hooks.md`](hooks.md) - automation hooks that run on system events
- [`capture.md`](capture.md) - screenshots, screen recordings, OCR and QR capture, and file sharing

Making something new has a skill of its own: `anarchy-make-theme`, `anarchy-make-plugin`, and `anarchy-make-app`. Reporting a bug or contributing a fix upstream follows `anarchy-contribute`.

## Critical Safety Rules

Before any action that interrupts the session, including sleep, locking in Tiny (which signs out and closes apps), restarting the shell, or audio recovery, tell the user what will happen and wait for their go-ahead.

For privileged commands, follow the Privilege Escalation rules below: `sudo` when a terminal is available for the password prompt, `pkexec` with a reason for its dialog when it is not. Do not wrap commands that already manage privilege elevation themselves.

**For end-user customization tasks, NEVER modify anything in `/usr/share/anarchy/`** - but READING is safe and encouraged.

This directory is owned by the anarchy package. Any local changes will be
overwritten on the next `anarchy update`.

```
/usr/share/anarchy/     # READ-ONLY - NEVER EDIT (reading is OK)
├── bin/                    # Command source (run them through `anarchy`)
├── config/                 # Default config templates
├── themes/                 # Stock themes
├── default/                # System defaults
├── shell/                  # Anarchy shell source and defaults
└── install/                # Installation scripts
```

**Reading `/usr/share/anarchy/` is SAFE and useful** - do it freely to:
- Understand how anarchy commands work: `anarchy theme set --help` or `cat "$ANARCHY_PATH/bin/anarchy-theme-set"`
- See default configs before customizing: `cat "$ANARCHY_PATH/config/anarchy/shell.json"`
- Check stock theme files to copy for customization
- Reference default hyprland settings: `cat /usr/share/anarchy/default/hypr/*`

**Always use these safe locations instead:**
- `~/.config/` - User configuration (safe to edit)
- `~/.config/anarchy/themes/<custom-name>/` - Custom themes
- `~/.config/anarchy/hooks/` - Custom automation hooks

If the request is to develop Anarchy itself, this skill is out of scope. Follow repository development instructions instead of this skill.

## Privilege Escalation

For an interactive script or command run in a visible terminal, use `sudo` for
privileged work. Anarchy may grant passwordless `sudo` access to particular
commands, and the terminal is the appropriate place to request a password
when one is needed.

Use `pkexec` only when the caller cannot interact with a terminal or cannot
enter a password there, such as a command launched by an agent or a graphical
background process. Do not replace `sudo` with `pkexec` merely because a
command changes system state.

When you run `pkexec` yourself, give the password dialog a reason. Without one, the dialog shows who is asking (when it can tell) and the command, shortened once the command gets long. That tells the person what will run, but not why. Set the reason directly before `pkexec`, in the same shell command, using one array for both:

```bash
cmd=(install -d -m 0755 /etc/myapp)
anarchy shell -q anarchy.polkit expect "${cmd[*]}" "Claude needs a system configuration directory for MyApp"
pkexec "${cmd[@]}"
```

The reason appears only on a prompt whose command line matches the one you gave it. That is the command after `pkexec`, with each argument joined by single spaces. A bare program name also matches the full path pkexec finds for it. Keep `pkexec`'s own options out of the array (`pkexec --user postgres "${cmd[@]}"`), because they are not part of the command line. The array keeps the two in step. Typing the command twice may not match, because globs, `$` and quoting expand differently inside a string. If they don't match, nothing fails: the dialog just has no reason. The reason replaces the line that names who is asking, and it is shown on a single line, so name yourself and keep it short. Your command still appears on its own line beneath the reason, so don't repeat it. A reason is used once, by the next matching prompt within a minute, and only the latest one is kept. Give each `pkexec` its own reason, and run them one at a time.

## System Architecture

Anarchy is built on:

| Component | Purpose | Config Location |
|-----------|---------|-----------------|
| **Fedora bootc** | Base OS | `/etc/`, `~/.config/` |
| **Hyprland** | Wayland compositor/WM | `~/.config/hypr/` |
| **Anarchy shell** | Bar, dock, notifications, panels, OSD (Quickshell) | `~/.config/anarchy/shell.json` |
| **Launcher/menus** | Quickshell menu | `~/.config/anarchy/extensions/anarchy-menu.jsonc` |
| **foot** (default), Kitty, Ghostty | Terminals | `~/.config/<terminal>/` |
| **UWSM** | Session and its environment | `~/.config/uwsm/env.d/` |

The default apps are foot, Helium (browser), Neovim (editor), and Stash (files); [`apps.md`](apps.md) has the full list and how to change each.

## Command Discovery

Anarchy ships a single `anarchy` CLI that dispatches to all `anarchy-*` binaries via `anarchy <group> <action>`. Always use this form — it is self-documenting and stable. The `anarchy-*` binaries live in `$ANARCHY_PATH/bin`, which an interactive shell keeps off `PATH`, so `anarchy-theme-set` typed at a prompt is not found; read their source there.

```bash
# List every documented command and its summary (--all includes hidden commands)
anarchy commands

# Show the commands inside a group
anarchy theme --help
anarchy refresh --help
anarchy restart --help

# Show help for a specific command (does not execute it)
anarchy theme set --help

# Machine-readable listing (binary, route, summary, args, aliases)
anarchy commands --json

# Read a command's source to understand it
cat "$ANARCHY_PATH/bin/anarchy-theme-set"
```

### Command Groups

Run `anarchy --help` for the full list. The most common groups:

| Group | Purpose | Example |
|-------|---------|---------|
| `anarchy default` | Default browser, terminal, editor, dictation, agent | `anarchy default browser firefox` |
| `anarchy refresh` | Reset config to defaults (backs up first) | `anarchy refresh shell` |
| `anarchy restart` | Restart a service/app | `anarchy restart shell` |
| `anarchy toggle` | Toggle feature on/off | `anarchy toggle idle` |
| `anarchy theme` | Theme and background | `anarchy theme set <name>` |
| `anarchy font` / `icons` | Monospace font, app icon set | `anarchy font set <name>` |
| `anarchy bar` / `dock` | Bar and dock layout | `anarchy bar position bottom` |
| `anarchy hyprland` | Windows, monitors, layouts | `anarchy hyprland monitor scaling --monitor DP-1 1.5` |
| `anarchy display` | Text scaling everywhere | `anarchy display text size 14` |
| `anarchy device` | Touchpad, touchscreen, keyboard top row | `anarchy device touchpad off` |
| `anarchy plugin` | Manage/clone shell plugins | `anarchy plugin clone anarchy.clock` |
| `anarchy hook` | Install automation hooks | `anarchy hook install theme-set <script>` |
| `anarchy software` | Optional software through Flatpak, Mise, Homebrew or upstream installers | `anarchy software install firefox` |
| `anarchy webapp` / `tui` | Launchers for web apps and terminal apps | `anarchy webapp install` |
| `anarchy launch` | Launch apps | `anarchy launch browser` |
| `anarchy capture` | Screenshots, recordings, OCR, QR | `anarchy capture screenshot` |
| `anarchy region` | Date and number formats, China edition | `anarchy region formats da` |
| `anarchy powerprofiles` | Power profile per power source | `anarchy powerprofiles set battery power-saver` |
| `anarchy setup` | Interactive setup wizards | `anarchy setup hostname` |
| `anarchy security` | Passwords, login, sudo, remote access, and Secure Boot | `anarchy security fingerprint` |
| `anarchy agent` | Coding agents and accounts | `anarchy agent account list` |
| `anarchy reminder` | Desktop notification reminders | `anarchy reminder 15 "Pickup Jack"` |
| `anarchy update` | System image, Flatpak, mise, and Brew updates | `anarchy update` |

## Configuration Locations

Hyprland config lives in `~/.config/hypr/` — see [`hyprland.md`](hyprland.md).
The Anarchy shell (bar, notifications, plugins, idle) is configured in
`~/.config/anarchy/shell.json` — see [`shell.md`](shell.md).

### Terminals

```
~/.config/foot/foot.ini
~/.config/kitty/kitty.conf
~/.config/ghostty/config
```

**Command:** `anarchy restart terminal`

### Other Configs

| App | Location |
|-----|----------|
| btop | `~/.config/btop/btop.conf` |
| fastfetch | `/etc/fastfetch/config.jsonc` default; `~/.config/fastfetch/config.jsonc` user override |
| lazygit | `~/.config/lazygit/config.yml` |
| starship | `~/.config/starship.toml` |
| git | `~/.config/git/config` (name and email: `anarchy setup git`) |
| tmux | `~/.config/tmux/tmux.conf` (`anarchy restart tmux`) |
| Shell aliases and exports | `~/.bashrc` |
| Desktop environment variables | `~/.config/uwsm/env.d/` (see [`system.md`](system.md)) |
| Which app opens a file type | `~/.config/mimeapps.list` (see [`apps.md`](apps.md)) |

## Safe Customization Patterns

### Edit User Config Directly

Review the diff, then validate and apply the saved edit. Use `hyprctl reload` followed by `hyprctl configerrors` for Hyprland Lua. Shell and menu configs hot-reload. Use `anarchy restart terminal` to reload Alacritty, Kitty, and Ghostty. Foot reads changes in new windows.

### Reset to Defaults -- ALWAYS SEEK USER CONFIRMATION BEFORE RUNNING

When customizations go wrong:

```bash
anarchy refresh config hypr/bindings.lua  # Reset one file and print its backup if changed
anarchy refresh shell                    # Reset shell.json and bar defaults, then restart the shell
anarchy refresh hyprland                 # Reset the shipped Hyprland configs
```

Follow the [backup and undo steps above](#before-editing-user-config) before running a reset.

Back up existing files whose originals the reset may discard. Before `anarchy refresh shell`, save `~/.config/anarchy/shell.json` even if it matches the shipped default. The refresh can discard its own backup before bar defaults rewrite the file. Record whether `bar-glassy.lua` and `dock-glassy.lua` exist under `${XDG_STATE_HOME:-$HOME/.local/state}/anarchy/toggles/hypr/` and save each one that exists. The bar reset and shell restart can change these toggles. Before `anarchy refresh hyprland`, save `~/.local/state/anarchy/toggles/hypr/flags.lua` if present, since the refresh overwrites it. Keep the backup paths printed by the refresh command for undo.

## Verify Desktop Changes

- Read the running value or observe the requested behavior in the desktop.
- Read the saved setting and check that it matches the running state and the user's request.
- Report any mismatch or check you could not make.

## System Commands

```bash
anarchy update                  # Full system update
anarchy version                 # Show Anarchy version
anarchy debug --no-sudo --print # Debug info (ALWAYS use these flags)
anarchy system lock             # Lock screen, or log out when run inside a Tiny session
anarchy system shutdown         # Shutdown
anarchy system reboot           # Reboot
anarchy system logout           # Log out
anarchy system firmware         # Reboot into the BIOS/UEFI setup
anarchy system tiny status      # Read whether Tiny is active or armed
anarchy system tiny on          # Enable Tiny and reboot immediately
anarchy system tiny off         # Disarm Tiny for future logins and reboot if Tiny is active
```

**IMPORTANT:** Always run `anarchy debug` with `--no-sudo --print` flags to avoid interactive sudo prompts that will hang the terminal.

## Troubleshooting

```bash
# Get debug information (ALWAYS use these flags to avoid interactive prompts)
anarchy debug --no-sudo --print

# Reset specific config to defaults
anarchy refresh <app>

# Refresh specific config file
# config-file path is relative to ~/.config/
# eg. `anarchy refresh config hypr/hyprland.lua` will refresh ~/.config/hypr/hyprland.lua
anarchy refresh config <config-file>

# Reset every Anarchy config in $HOME to defaults (destructive)
anarchy reinstall configs

# Reinstall all Anarchy packages and reset every config (nuclear option;
# interactive, needs sudo and a visible terminal, offers a reboot)
anarchy reinstall
```

Both reinstalls wipe customizations: confirm with the user before running either.

## Decision Framework

When user requests system changes:

1. **Is it a stock anarchy command?** Use it directly
2. **Is it a config edit?** Edit in `~/.config/`, never `/usr/share/anarchy/`
3. **Is it a theme customization?** Follow [`theming.md`](theming.md); overlay or fork into `~/.config/anarchy/themes/`, never edit a stock theme
4. **Is it automation?** Follow [`hooks.md`](hooks.md); use `anarchy hook install` and the hook `.d` directories
5. **Is it a software install?** Use `anarchy software install <id>` when the catalog has it (`anarchy software list`), else Flatpak for desktop apps, Homebrew for command-line tools or Mise for runtimes. The system image is read-only, so never `dnf install`; see [`apps.md`](apps.md)
6. **Is it which app opens something?** Use `anarchy default ...` or `xdg-mime`; see [`apps.md`](apps.md)
7. **Is it an environment variable?** `~/.bashrc` for terminals, `~/.config/uwsm/env.d/` for the desktop; see [`system.md`](system.md)
8. **Is it built-in shell/plugin code?** Follow [`shell.md`](shell.md); clone it with `anarchy plugin clone`, never edit the packaged copy
9. **Unsure if command exists?** Run `anarchy commands` (or `anarchy <group> --help` for one group)

### Reminder Requests

When the user asks to set a reminder, use `anarchy reminder <minutes> [message]` directly. Convert natural language durations to minutes and title-case short reminder labels when appropriate.

```bash
anarchy reminder 15 "Pickup Jack"
anarchy reminder 60 "Check laundry"
anarchy reminder show
anarchy reminder clear
```

## Out of Scope

This skill intentionally does not cover Anarchy source development. Do not use this skill for:
- Editing files in `/usr/share/anarchy/` (`bin/`, `config/`, `default/`, `shell/`, `themes/`, etc.)
- Running `anarchy dev ...` commands

## Example Requests

- "Change my theme to catppuccin" -> `anarchy theme set catppuccin`
- "Add a keybinding for Super+E to open file manager" -> Check existing bindings first, then use `o.rebind` to replace one or `o.bind` to add one in `~/.config/hypr/bindings.lua`
- "Configure my external monitor" -> `anarchy hyprland monitor scaling|resolution|rotate --monitor <name> ...`; edit `~/.config/hypr/monitors.lua` only for the extras in hyprland.md (disabled outputs, 10-bit, VRR, unlisted modes)
- "Make the window gaps smaller" -> Edit `~/.config/hypr/looknfeel.lua` (`anarchy hyprland window gaps toggle` turns them off entirely)
- "Make windows square" -> `anarchy hyprland corners sharp`
- "Turn on night light" -> `anarchy toggle nightlight` (for a schedule, see `system.md`: hyprsunset must also be started from `autostart.lua`)
- "Make Firefox my default browser" -> `anarchy default browser firefox` (installs it first if it's missing)
- "Use Ghostty instead of foot" -> `anarchy default terminal ghostty` (Ghostty is part of the image)
- "Open PDFs in another app" -> `xdg-mime default <app>.desktop application/pdf`
- "Add YouTube as an app" -> `anarchy webapp install "YouTube" https://youtube.com <icon-url>`
- "Show a 12-hour clock" -> `anarchy bar set anarchy.clock format "h:mm AP"`
- "Move the bar to the bottom" -> `anarchy bar position bottom`
- "Keep my laptop awake" -> `anarchy toggle idle stay-awake`
- "Add a Danish keyboard layout" -> `kb_layout = "us,dk"` in `~/.config/hypr/input.lua` (or `anarchy setup keyboard`)
- "Set an environment variable for all apps" -> A file in `~/.config/uwsm/env.d/`, applied at next login
- "Make text bigger everywhere" -> `anarchy display text size <9-20>`
- "Set a reminder to pickup jack in 15 minutes" -> `anarchy reminder 15 "Pickup Jack"`
- "Show my reminders" -> `anarchy reminder show`
- "Clear all reminders" -> `anarchy reminder clear`
- "Customize the catppuccin theme colors" -> Overlay: put an edited `colors.toml` in `~/.config/anarchy/themes/catppuccin/`, then re-apply the theme (see `theming.md`)
- "Run a script every time I change themes" -> Install it with `anarchy hook install theme-set <script>`
- "Change how workspace labels are rendered" -> Clone `anarchy.workspaces`, which switches the bar to `<username>.workspaces`, then edit the clone
- "Lock after ten minutes" -> Set `idle.lock` to `600` in `~/.config/anarchy/shell.json`
- "Reset shell/bar to defaults" -> `anarchy refresh shell`
- "Record my screen" -> `anarchy screenrecord --fullscreen`, then `anarchy screenrecord --stop-recording` (see `capture.md`)
- "Report this bug to Anarchy" -> Follow the anarchy-contribute skill
