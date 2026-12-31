# Anarchy update process

Anarchy ships as immutable `bootc` OCI images with user-managed software alongside them, so `anarchy update` coordinates both layers in one visible pipeline:

1. Staging the next OS deployment (`anarchy-update-image` via `bootc upgrade`) while the current desktop keeps running cleanly.
2. Updating user-installed applications and toolchains (`anarchy-update-flatpak`, `anarchy-update-brew`, `anarchy-update-mise`, `anarchy-update-containers`). Firmware is separate: _Update > Firmware_ runs `anarchy-update-firmware`.
3. Running `anarchy-hook post-update`, restarting browser/services and Quickshell, printing the step summary, and prompting to reboot when a new deployment is staged.

## State and coordination files

| Path | Owner | Purpose |
| --- | --- | --- |
| `${XDG_RUNTIME_DIR}/anarchy-update.lock` | user | Prevents overlapping update runs (`anarchy-update-lock`; falls back to validated mode-0700 `/tmp/anarchy-$UID/`). |
| `${XDG_RUNTIME_DIR}/anarchy-update-stay-awake/` | user | Inhibitor coordination while `anarchy-update-stay-awake` keeps the session awake during an update. |
| `~/.local/state/anarchy/update.log` | user | `script(1)` transcript of `anarchy update`, kept for reading after a failed update. |
| `~/.local/state/anarchy/current/` | user | Active theme name, rendered theme outputs, and background symlink (checked by `anarchy-theme-ensure` at login so rendered theme outputs follow the running image deployment across upgrades and rollbacks). |
| `~/.local/state/anarchy/reboot-required` | user | Explicit reboot marker checked alongside `bootc status` `.status.staged != null` by `anarchy-update-restart`. |
| `~/.local/state/anarchy/restart-*-required` | user | Optional per-service restart markers handled by `anarchy-update-restart --services-only`. |

## Update availability and channels

- `anarchy-update-available` reads the booted deployment's tracked image ref from its ostree origin (no sudo) and asks the registry, via `skopeo inspect --raw`, for that image's layers: a layer missing from the local ostree repo means an update is waiting (and git upstream behind counts when `ANARCHY_PATH` points to a dev checkout), so the bar's `anarchy.system-update` indicator lights up only when an update is pending. If the dev checkout's fetch fails, it still reports updates already known from the remote-tracking ref. It exits `0` with the list when updates are available, `1` when Anarchy is up to date, and `2` when the registry or dev fetch check failed and no update is known (stderr says so), which leaves the indicator as it was. The `anarchy.system-update` shell service runs it once a session at startup, every six hours, and when NetworkManager reaches full connectivity if no check has succeeded yet or six hours have passed; the bar widget on every monitor reads that shared state.
- `anarchy-channel-current` and `anarchy-channel-set <stable|dev>` switch only between the image-baked `/usr/share/anarchy` tree (`stable`) and the desktop source tree at `~/anarchy/anarchy` inside the Anarchy monorepo checkout (`dev`), linked via `anarchy-dev-link`. This is a source-tree mode, not an image stream.
- `anarchy-update-image-current` reports the booted edition (`sx`, `gx` or `dx`), read rootlessly from the booted deployment's ostree origin; `anarchy-update-image-switch <edition>` switches to that edition's image, choosing the `-nvidia` build when `anarchy-hw-nvidia` finds an NVIDIA GPU, and offers a reboot. Both are also in _Update > Edition_. Changing to a dated tag still uses `sudo bootc switch <image-ref>`.

## What an update downloads

An update downloads the layers a computer doesn't have yet, so the images are made to change as little as possible:

- **The same packages and the same commit make the same image, whenever it is built.** Everything that writes a date goes by the fixed one in `images/build_files/date.sh`, and what packages write at random is put in order in `images/build_files/finish.sh`. The image's own date (`org.opencontainers.image.created`) is that of its newest package or commit. To check a change to the build, build twice, run `images/rechunk` on both and compare the digests it prints.
- **`images/rechunk` splits the image into up to 400 layers with [chunkah](https://github.com/coreos/chunkah)**, by package, so that one changed package brings few others along, and compresses each with `zstd -19`. The result is pushed as it is: `podman push` would compress it again, and less.

## Detailed flow: `anarchy update`

```text
anarchy-update [-y]
  ├─ script(1) transcript logging → ~/.local/state/anarchy/update.log
  ├─ anarchy-update-lock run ...
  ├─ anarchy-update-confirm (skipped with -y)
  ├─ authorize_hooks (asks for the password only when a post-update hook calls sudo)
  ├─ anarchy-update-stay-awake start
  ├─ anarchy-update-image      (bootc upgrade, output straight to the terminal)
  │    └─ if image step succeeded: anarchy-done mark first-update && anarchy-shell -q anarchy.system-update clear
  ├─ anarchy-update-flatpak    (flatpak update --noninteractive for user/system remotes)
  ├─ anarchy-update-brew       (brew update / upgrade by an administrator, when anything is installed with it)
  ├─ anarchy-update-mise       (mise upgrade when Mise is present)
  ├─ anarchy-update-containers (podman auto-update, when a container asks for it)
  ├─ anarchy-hook post-update
  ├─ anarchy-restart-browser --quiet
  ├─ anarchy-update-restart --services-only       (consumes restart-*-required markers + restarts Quickshell)
  ├─ anarchy-update-stay-awake stop
  └─ anarchy-update-restart --reboot-only         (offers reboot when .status.staged != null or reboot-required is set)
```

Each step runs its tool unpiped on the terminal, so progress stays live and the tool prints its own outcome; a failed step never stops the later ones and makes `anarchy update` exit non-zero.

An administrator is not asked for a password: `etc/sudoers.d/anarchy-update-image` allows exactly `bootc upgrade`, which can only fetch the image already in use, and the `bootc status` query for a staged one. `bootc switch` and `bootc rollback` still ask, and a `post-update` hook that calls `sudo` has the update ask once at the start.

### Non-interactive mode (`-y`)

Passing `-y` sets `ANARCHY_UPDATE_UNATTENDED=1` unless already overridden by the caller, skips the start confirmation prompt, runs each step unattended where supported, and prints the pending reboot command (`anarchy-system reboot`) instead of prompting on TTY shutdown.

### Theme re-rendering across image upgrades and rollbacks

Theme rendering no longer depends on package hooks or one-shot migrations. On session startup (`default/hypr/autostart.lua`), `anarchy-theme-ensure` verifies `~/.local/state/anarchy/current/` against the booted `/usr/share/anarchy/build-id` (and theme source checksums) and re-renders built-in theme templates automatically if an upgrade or `bootc rollback` changed the underlying image files. User customizations in `theme.name` and `~/.config/anarchy/themes/` are preserved across upgrades and rollbacks.

## Rollbacks

Because `bootc upgrade` only stages a new OCI deployment without modifying the running root filesystem:

- Running `sudo bootc rollback` and rebooting switches `/usr` back to the prior deployment cleanly.
- User software installed under `$HOME` (Flatpak user apps, Mise tools, Homebrew formulae under `/home/linuxbrew`) and configuration under `~/.config/` remain untouched.
