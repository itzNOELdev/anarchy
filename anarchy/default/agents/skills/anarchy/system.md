# System: Environment, Toggles, Hardware, and Updates

Read this before setting environment variables or changing idle, power, region, network, audio, security, or update behavior.

## Environment Variables and Shell Setup

- Shell aliases, functions, and exports for terminals go in `~/.bashrc`. Updates never overwrite it.
- Variables the whole desktop should see go in a file in `~/.config/uwsm/env.d/` (e.g. `~/.config/uwsm/env.d/20-mine`, with `export NAME=value` lines). They take effect at the next login. These files run before the desktop starts, so a shell error in one sends the user back to the login screen: keep the syntax plain, and tell the user that moving the file out of `env.d` undoes it.
- Anarchy's own session defaults (`TERMINAL=xdg-terminal-exec`, `EDITOR="anarchy-launch-editor --inline"`, and so on) are in `$ANARCHY_PATH/default/uwsm/default`; override them in `env.d` rather than editing `~/.config/uwsm/default`.

## Toggles

```bash
anarchy toggle idle [stay-awake|allow-idle|status]   # Keep the machine awake (Super+Ctrl+I)
anarchy toggle notification silencing                # Do not disturb
anarchy toggle nightlight                            # Warm the screen now
anarchy toggle screensaver                           # Screensaver on idle
anarchy toggle suspend                               # Suspend in the system menu
anarchy toggle crash-capture                         # "Process crashed" notifications
anarchy crash mute <program> [on|off]                # ...for one program only
```

A scheduled night light needs hyprsunset running from login: set the profiles in `~/.config/hypr/hyprsunset.conf`, add `o.launch_on_start("hyprsunset")` to `~/.config/hypr/autostart.lua`, then `anarchy restart hyprsunset` to start it now.

## Region and Time

```bash
anarchy region formats [<code>|list|default]  # How dates, times, numbers, and units are written
anarchy menu timezone              # Pick the timezone
anarchy weather location --set <place>
```

## Power and Sleep

```bash
anarchy powerprofiles list
anarchy powerprofiles set [autodetect|ac|battery] [power-saver|balanced|performance]  # Remembered per power source
```

Idle and lock timing is in [`shell.md`](shell.md).

## Network, Bluetooth, and Audio

Network and Bluetooth panels are on Super+Ctrl+N and Super+Ctrl+B, and `nmtui` works for anything they don't cover.

```bash
anarchy dns [Cloudflare|Google|DHCP|Custom]
anarchy network band [auto|2.4|5|6]          # Pin the Wi-Fi band
anarchy network password <interface>         # Print the Wi-Fi password
anarchy network speedtest [down|up]
anarchy bluetooth power <on|off|toggle>
anarchy audio output switch                  # Next output, keeping mute
anarchy audio input mute
anarchy restart audio                        # Restarts audio services and interrupts playback
anarchy restart bluetooth                    # Unblocks Bluetooth via rfkill
anarchy restart wifi                         # Re-enables Wi-Fi and may drop the current connection
anarchy restart trackpad                     # Rebinds supported drivers with sudo and can briefly interrupt input
```

Before restarting audio, warn the user that recovery can cancel other pending user systemd jobs, reset USB audio devices with `sudo`, or clear saved WirePlumber USB defaults and routes. These are fallbacks for a failed restart or unresponsive PipeWire. Use a terminal where the user can respond to a sudo prompt.

## Security

```bash
anarchy security fingerprint           # Fingerprint for sudo, polkit and the lock screen
anarchy security fido2                 # Security key for sudo and polkit
anarchy security sshd                  # SSH server, firewall, and an authorized key
anarchy security ssh agent             # Make the TPM agent the SSH agent (TPM computers), replacing gcr
anarchy security ssh key               # This computer's TPM-bound SSH public key, created on first use; none without a TPM
anarchy security ssh publish           # Add that key to the user's GitHub account
anarchy security ssh revoke            # Open GitHub's key page to delete this or a lost machine's key
anarchy security ssh sync [GITHUB-USER] # Authorize a GitHub account's keys to log in here, dropping ones removed there
anarchy security sudoless docker
anarchy security passwordless sudo [MINUTES|permanent]
anarchy security passwordless login [1|3|always]
anarchy security password              # Change the login password, and the system disk's with it
anarchy security secure boot           # Guide through enabling, checking, or disabling UEFI Secure Boot
anarchy drive password                 # Change another encrypted drive's password
```

`fingerprint`, `fido2`, `sshd`, `sudoless docker`, `passwordless sudo`, and `passwordless login` take `--disable` to turn them off and `--active` to check them (exit 0 when on).

`ssh agent --active` checks the TPM agent. Use `ssh agent --gcr` to check the older gcr agent and `ssh agent --disable-gcr` (or its legacy alias `--disable`) to disable it. `ssh sync --active` checks whether any GitHub accounts are managed.

These are interactive: run them in a terminal the user can see.

## Updates and Recovery

Always update with `anarchy update`, which updates the bootc system image, Flatpak apps, Brew formulas, mise tools, and shell plugins together and reboots when a new image deployment is staged.

```bash
anarchy update                        # Image, Flatpak, Brew, mise, and config updates
anarchy channel set <stable|dev>      # Which Anarchy release stream to follow
anarchy update firmware
anarchy setup factory reset           # Back to a fresh install (destructive; confirm with the user first)
```

## AI Agents and Dictation

- `anarchy default agent <name>` picks the coding agent that `anarchy agent` and the bar's agents panel use. Personal rules for every agent go in `~/.agents/AGENTS.md` (`anarchy agent instructions --edit`).
- `anarchy agent account list|add|use` manages Claude, Codex and Grok subscription accounts.
- `anarchy agent resume set [--agent <name>] [--provider <id>] [--session <id>|--continue] [--dir <path>] [--prompt <text>|--prompt-file <path>] [--every-login]` arms a resume that reopens the coding agent on the next login and disarms itself automatically, or on every login with `--every-login` until `off` (`status` inspects it, `off` cancels it). Pass `--session <id>` when you know your current session/conversation ID, `--continue` to rejoin the latest session in `--dir` (supported for `agy`, `claude`, `codex`, `pi`, `opencode`, and `kilo`), or omit both to open a fresh session with a concrete handoff prompt; if the agent needs another reboot, arm it again. An unattended reboot still stops at the disk unlock prompt on an encrypted disk, and at the login screen unless autologin is on (`anarchy system login <user> --autologin`); never turn autologin on without the user's go-ahead.
- Dictation is Alt+Space, or hold Right Alt to talk; `anarchy default dictation <voxtype|hex>` picks the backend.
