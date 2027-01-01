# System: Environment, Toggles, Hardware, and Updates

Read this before setting environment variables or changing idle, power, region, network, audio, security, or update behavior.

## Environment Variables and Shell Setup

- Shell aliases, functions, and exports for terminals go in `~/.bashrc`. Updates never overwrite it.
- Variables the whole desktop should see go in a file in `~/.config/uwsm/env.d/` (e.g. `~/.config/uwsm/env.d/20-mine`, with `export NAME=value` lines). They take effect at the next login. These files run before the desktop starts, so a shell error in one sends the user back to the login screen: keep the syntax plain, and tell the user that moving the file out of `env.d` undoes it.
- Reynard's own session defaults (`TERMINAL=xdg-terminal-exec`, `EDITOR="reynard-launch-editor --inline"`, and so on) are in `$REYNARD_PATH/default/uwsm/default`; override them in `env.d` rather than editing `~/.config/uwsm/default`.

## Toggles

```bash
reynard toggle idle [stay-awake|allow-idle|status]   # Keep the machine awake (Super+Ctrl+I)
reynard toggle notification silencing                # Do not disturb
reynard toggle nightlight                            # Warm the screen now
reynard toggle screensaver                           # Screensaver on idle
reynard toggle suspend                               # Suspend in the system menu
reynard toggle crash-capture                         # "Process crashed" notifications
reynard crash mute <program> [on|off]                # ...for one program only
```

Night light keeps one warmth and one schedule for the shell, Hob and Settings: `reynard nightlight warmth 3500`, `reynard nightlight schedule 20:00 07:00`, `reynard nightlight schedule off`. While the schedule is on, `~/.config/hypr/hyprsunset.conf` is not read.

## Region and Time

```bash
reynard region formats [<code>|list|default]  # How dates, times, numbers, and units are written
reynard menu timezone              # Pick the timezone
reynard weather location --set <place>
```

## Power and Sleep

```bash
reynard powerprofiles list
reynard powerprofiles set [autodetect|ac|battery] [power-saver|balanced|performance]  # Remembered per power source
```

Idle and lock timing is in [`shell.md`](shell.md).

## Network, Bluetooth, and Audio

Network and Bluetooth panels are on Super+Ctrl+N and Super+Ctrl+B, and `nmtui` works for anything they don't cover.

```bash
reynard dns [Cloudflare|Google|DHCP|Custom]
reynard network band [auto|2.4|5|6]          # Pin the Wi-Fi band
reynard network password <interface>         # Print the Wi-Fi password
reynard network speedtest [down|up]
reynard bluetooth power <on|off|toggle>
reynard audio output switch                  # Next output, keeping mute
reynard audio input mute
reynard restart audio|bluetooth|wifi|trackpad   # When one gets stuck
```

## Security

```bash
reynard security fingerprint           # Fingerprint for sudo, polkit and the lock screen
reynard security fido2                 # Security key for sudo and polkit
reynard security sshd                  # SSH server, firewall, and an authorized key
reynard security ssh agent             # Make the TPM agent the SSH agent (TPM computers), replacing gcr
reynard security ssh key               # This computer's TPM-bound SSH public key, created on first use; none without a TPM
reynard security ssh publish           # Add that key to the user's GitHub account
reynard security ssh revoke            # Open GitHub's key page to delete this or a lost machine's key
reynard security ssh sync [GITHUB-USER] # Authorize a GitHub account's keys to log in here, dropping ones removed there
reynard security tpm unlock            # Unlock the encrypted system drive with the TPM at startup, with or without a PIN
reynard security autologin             # Sign in by itself at startup
reynard security sudoless docker
reynard security passwordless sudo    # On, or off when it is already on
reynard security password              # Change the login password, and the system disk's with it
reynard drive password                 # Change another encrypted drive's password
```

`fingerprint`, `fido2`, `sshd`, `tpm unlock`, `autologin`, `sudoless docker`, and `passwordless sudo` take `--disable` to turn them off and `--active` to check them (exit 0 when on).

`ssh agent --active` checks the TPM agent. Use `ssh agent --gcr` to check the older gcr agent and `ssh agent --disable-gcr` (or its legacy alias `--disable`) to disable it. `ssh sync --active` checks whether any GitHub accounts are managed.

These are interactive: run them in a terminal the user can see.

## Updates and Recovery

Always update with `reynard update`, which updates the bootc system image, Flatpak apps, Brew formulas, mise tools, and shell plugins together and reboots when a new image deployment is staged.

```bash
reynard update                        # Image, Flatpak, Brew, mise, and config updates
reynard update image switch <sx|gx|dx>  # Boot another edition: standard, gaming or developer (NVIDIA variant chosen from the hardware)
reynard channel set <stable|dev>      # Image-baked tree or ~/reynard/reynard in the monorepo; not an edition
reynard update firmware
sudo bootc rollback                   # Back to the previous image after a reboot (confirm with the user first)
```

## AI Agents and Dictation

- `reynard default agent <name>` picks the coding agent that `reynard agent` and the bar's agents panel use. Personal rules for every agent go in `~/.agents/AGENTS.md` (`reynard agent instructions --edit`).
- `reynard agent account list|add|use` manages Claude, Codex and Grok subscription accounts.
- `reynard agent desktop claude --account work` opens an agent's desktop app on an account, installing it first when it is missing.
- `reynard agent resume set [--agent <name>] [--provider <id>] [--session <id>|--continue] [--dir <path>] [--prompt <text>|--prompt-file <path>] [--every-login]` arms a resume that reopens the coding agent on the next login and disarms itself automatically, or on every login with `--every-login` until `off` (`status` inspects it, `off` cancels it). Pass `--session <id>` when you know your current session/conversation ID, `--continue` to rejoin the latest session in `--dir` (supported for `agy`, `claude`, `codex`, `pi`, `opencode`, and `kilo`), or omit both to open a fresh session with a concrete handoff prompt; if the agent needs another reboot, arm it again. An unattended reboot still stops at the disk unlock prompt on an encrypted disk, and at the login screen unless autologin is on (`reynard system login <user> --autologin`); never turn autologin on without the user's go-ahead.
- Dictation is Alt+Space, or hold Right Alt to talk; `reynard dictation model tiny|light|medium|high|max` trades download size for accuracy and languages, `reynard dictation device cpu|gpu` picks what High and Max run on, `reynard dictation music pause|lower|keep` says what playing music does meanwhile, `reynard dictation words add <word> [heard-as]` teaches it a name, and `reynard toggle dictation` turns it off and frees its keys.
