# Reynard update process

Reynard ships as immutable `bootc` OCI images with user-managed software alongside them, so `reynard update` coordinates both layers in one visible pipeline:

1. Staging the next OS deployment (`reynard-update-image` via `bootc upgrade`) while the current desktop keeps running cleanly.
2. Updating user-installed applications and toolchains (`reynard-update-flatpak`, `reynard-update-brew`, `reynard-update-mise`, `reynard-update-containers`). Firmware is separate: _Update > Firmware_ runs `reynard-update-firmware`.
3. Running `reynard-hook post-update`, restarting browser/services and Quickshell, printing the step summary, and prompting to reboot when a new deployment is staged.

## State and coordination files

| Path | Owner | Purpose |
| --- | --- | --- |
| `${XDG_RUNTIME_DIR}/reynard-update.lock` | user | Prevents overlapping update runs (`reynard-update-lock`; falls back to validated mode-0700 `/tmp/reynard-$UID/`). |
| `${XDG_RUNTIME_DIR}/reynard-update-stay-awake/` | user | Inhibitor coordination while `reynard-update-stay-awake` keeps the session awake during an update. |
| `~/.local/state/reynard/update.log` | user | `script(1)` transcript of `reynard update`, kept for reading after a failed update. |
| `~/.local/state/reynard/current/` | user | Active theme name, rendered theme outputs, and background symlink (checked by `reynard-theme-ensure` at login so rendered theme outputs follow the running image deployment across upgrades and rollbacks). |
| `~/.local/state/reynard/reboot-required` | user | Explicit reboot marker checked alongside `bootc status` `.status.staged != null` by `reynard-update-restart`. |
| `~/.local/state/reynard/restart-*-required` | user | Optional per-service restart markers handled by `reynard-update-restart --services-only`. |

## Update availability and channels

- `reynard-update-available` reads the booted deployment's tracked image ref from its ostree origin (no sudo) and asks the registry, via `skopeo inspect --raw`, for that image's layers: a layer missing from the local ostree repo means an update is waiting (and git upstream behind counts when `REYNARD_PATH` points to a dev checkout), so the bar's `reynard.system-update` indicator lights up only when an update is pending. If the dev checkout's fetch fails, it still reports updates already known from the remote-tracking ref. It exits `0` with the list when updates are available, `1` when Reynard is up to date, and `2` when the registry or dev fetch check failed and no update is known (stderr says so), which leaves the indicator as it was. The `reynard.system-update` shell service runs it once a session at startup, every six hours, and when NetworkManager reaches full connectivity if no check has succeeded yet or six hours have passed; the bar widget on every monitor reads that shared state.
- `reynard-channel-current` and `reynard-channel-set <stable|dev>` switch only between the image-baked `/usr/share/reynard` tree (`stable`) and the desktop source tree at `~/reynard/reynard` inside the Reynard monorepo checkout (`dev`), linked via `reynard-dev-link`. This is a source-tree mode, not an image stream.
- `reynard-update-image-current` reports the booted edition (`sx`, `gx` or `dx`), read rootlessly from the booted deployment's ostree origin; `reynard-update-image-switch <edition>` switches to that edition's image, choosing the `-nvidia` build when `reynard-hw-nvidia` finds an NVIDIA GPU, and offers a reboot. Both are also in _Update > Edition_. Changing to a dated tag still uses `sudo bootc switch <image-ref>`.

## What an update downloads

An update downloads the layers a computer doesn't have yet, so the images are made to change as little as possible:

- **The same packages and the same commit make the same image, whenever it is built.** Everything that writes a date goes by the fixed one in `images/build_files/date.sh`, and what packages write at random is put in order in `images/build_files/finish.sh`. The image's own date (`org.opencontainers.image.created`) is that of its newest package or commit. To check a change to the build, build twice, run `images/rechunk` on both and compare the digests it prints.
- **`images/rechunk` splits the image into up to 400 layers with [chunkah](https://github.com/coreos/chunkah)**, by package, so that one changed package brings few others along, and compresses each with `zstd -19`. The result is pushed as it is: `podman push` would compress it again, and less.

## Detailed flow: `reynard update`

```text
reynard-update [-y]
  ├─ script(1) transcript logging → ~/.local/state/reynard/update.log
  ├─ reynard-update-lock run ...
  ├─ reynard-update-confirm (skipped with -y)
  ├─ authorize_hooks (asks for the password only when a post-update hook calls sudo)
  ├─ reynard-update-stay-awake start
  ├─ reynard-update-image      (bootc upgrade, output straight to the terminal)
  │    └─ if image step succeeded: reynard-done mark first-update && reynard-shell -q reynard.system-update clear
  ├─ reynard-update-flatpak    (flatpak update --noninteractive for user/system remotes)
  ├─ reynard-update-brew       (brew update / upgrade by an administrator, when anything is installed with it)
  ├─ reynard-update-mise       (mise upgrade when Mise is present)
  ├─ reynard-update-containers (podman auto-update, when a container asks for it)
  ├─ reynard-hook post-update
  ├─ reynard-restart-browser --quiet
  ├─ reynard-update-restart --services-only       (consumes restart-*-required markers + restarts Quickshell)
  ├─ reynard-update-stay-awake stop
  └─ reynard-update-restart --reboot-only         (offers reboot when .status.staged != null or reboot-required is set)
```

Each step runs its tool unpiped on the terminal, so progress stays live and the tool prints its own outcome; a failed step never stops the later ones and makes `reynard update` exit non-zero.

An administrator is not asked for a password: `etc/sudoers.d/reynard-update-image` allows exactly `bootc upgrade`, which can only fetch the image already in use, and the `bootc status` query for a staged one. `bootc switch` and `bootc rollback` still ask, and a `post-update` hook that calls `sudo` has the update ask once at the start.

### Non-interactive mode (`-y`)

Passing `-y` sets `REYNARD_UPDATE_UNATTENDED=1` unless already overridden by the caller, skips the start confirmation prompt, runs each step unattended where supported, and prints the pending reboot command (`reynard-system reboot`) instead of prompting on TTY shutdown.

### Theme re-rendering across image upgrades and rollbacks

Theme rendering no longer depends on package hooks or one-shot migrations. On session startup (`default/hypr/autostart.lua`), `reynard-theme-ensure` verifies `~/.local/state/reynard/current/` against the booted `/usr/share/reynard/build-id` (and theme source checksums) and re-renders built-in theme templates automatically if an upgrade or `bootc rollback` changed the underlying image files. User customizations in `theme.name` and `~/.config/reynard/themes/` are preserved across upgrades and rollbacks.

## Rollbacks

Because `bootc upgrade` only stages a new OCI deployment without modifying the running root filesystem:

- Running `sudo bootc rollback` and rebooting switches `/usr` back to the prior deployment cleanly.
- User software installed under `$HOME` (Flatpak user apps, Mise tools, Homebrew formulae under `/home/linuxbrew`) and configuration under `~/.config/` remain untouched.
