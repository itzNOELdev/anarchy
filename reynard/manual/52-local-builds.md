# Customizing Your System Image

Reynard ships as an immutable image so updates stay reliable and rollbacks work cleanly. When you need extra Fedora packages, want to remove optional default apps, build from the newest source code, or maintain your own Containerfile, use `reynard image` instead of `rpm-ostree install`.

`rpm-ostree install` is turned off (`LockLayering=true`) because layering packages outside Reynard bypasses dependency protection, kernel-module alignment checks, and `/opt`/`/var` relocation. Every change made with `reynard image` is validated before it is staged for the next boot.

## Adding and removing packages on Stable

Adding or removing packages on Stable builds one final layer on top of the newest verified, signed Reynard release for your edition and graphics card.

1. Search Fedora's repositories (no administrator password required):

```bash
reynard image search htop
```

2. Review what you have currently added or removed:

```bash
reynard image list
```

3. Add a package or remove an allowed default app:

```bash
reynard image add htop
reynard image remove papers
```

Reynard checks the full DNF transaction before asking for your password, saves the approved draft to `/etc/reynard/image/packages.json`, and then asks whether to build now. Declining keeps your draft saved so you can build later:

```bash
reynard image build
```

4. When the build finishes, Reynard stages the new image and offers to restart. Your current desktop keeps running untouched until you reboot.

### Which apps may be removed

Packages required by the desktop are protected so removing one app cannot quietly take Hyprland or the session with it. If you ask to remove a protected package such as `hyprland`, Reynard refuses and lists the dependent packages that would be removed.

Optional default apps that may be removed are `albino`, `fcitx5-chewing`, `fcitx5-chinese-addons`, `fcitx5-hangul`, `fcitx5-mozc`, `fcitx5-table-extra`, `ghostty`, `helium-drm`, `imv`, `kde-partitionmanager`, `kitty`, `mpv`, `papers`, and `stash`. At least one terminal (`ghostty`, `kitty`, or `foot`) must stay installed. Anything you added yourself can always be removed.

### Missing packages

If a package you request is not in Fedora's repositories, `reynard image add` offers to leave it out or suggests using `reynard software`, Flathub, or a custom Containerfile. During an unattended `reynard update`, a missing saved package never replaces your deployment — Reynard keeps the current system and sends a notification.

### Updating, switching editions, and rolling back

- `reynard update` rebuilds your package list on top of the newest verified release automatically when the base image or list changes.
- `reynard update image switch <sx|gx|dx>` keeps your package list and graphics variant across the edition switch and verifies everything on the target edition.
- Clearing every addition and removal and running `reynard image build` switches you back to plain verified registry updates.
- To return to your previous deployment after a bad change, run:

```bash
sudo bootc rollback
sudo systemctl reboot
```

Each deployment keeps its own `/etc/reynard/` configuration, so rolling back brings the previous package list and channel back with it.

## Choosing a channel

Check the requested and booted channels with:

```bash
reynard image channel
```

| Channel | Source | Updates |
| --- | --- | --- |
| `stable` | Verified, signed release from `ghcr.io/reynard-linux` | Native upgrade (or final package layer if customized) |
| `latest` | Newest `main` commit built locally on the release's Fedora base | `reynard update` fetches and builds when inputs change |
| `dev` | An administrator's local monorepo checkout (including uncommitted edits) | Only `reynard image build`; never pulled or modified automatically |

Switching to `latest`:

```bash
reynard image channel latest
```

Latest follows `main` whether or not CI tests passed. Commits are fetched over HTTPS, but the commits themselves are not cryptographically signed, and building the full system uses substantial disk space and time. Reynard shows this warning and asks for confirmation before switching.

Switching to `dev`:

```bash
reynard image channel dev /path/to/reynard-checkout
```

Dev requires an administrator account and an administrator-owned checkout whose parent directories are not writable by other accounts. Entering or leaving Dev always requires an administrator. Reynard snapshots the working tree without pulling, checking out, or changing your repository.

Return to Stable at any time with:

```bash
reynard image channel stable
```

### Desktop links versus the Dev channel

Two separate commands point only your desktop's `REYNARD_PATH` (commands, shell, themes, defaults) at a checkout without rebuilding the system image:

- `reynard dev try <checkout>` lasts until you restart.
- `reynard dev link <checkout>` lasts until `reynard dev unlink`.
- `reynard dev status` shows which override is active.

These affect only the administrator who ran them; other users, the login screen, and system services stay on `/usr/share/reynard`. Changes to compiled apps, `/etc`, or packages always require `reynard image build`.

## Using your own Containerfile

When the package list cannot express a change you need, convert once to `/etc/reynard/image/Containerfile`:

```bash
reynard image custom
```

Reynard carries your current additions and removals into the starter Containerfile once using the same ordered DNF commands as list mode. After conversion:

- `reynard image add` and `reynard image remove` refuse changes and point to `/etc/reynard/image/Containerfile`.
- Running `reynard image custom` again opens the existing file in your unprivileged editor and saves reviewed edits atomically after authentication.
- Nothing is ever parsed back from a Containerfile into `packages.json`; your original list stays frozen for if you later switch back.
- Build-only repositories used to build Reynard itself are stored under `/usr/share/reynard/image/repos/`. Uncomment the optional line in the starter Containerfile to use them during a build; Reynard strips them again before validating the final image.
- Before staging, Reynard verifies that the final stage derives from the target Reynard image, keeps essential desktop packages, keeps the matching kernel and signed kernel modules, and passes `bootc container lint`.

To return to your frozen package list without deleting your recipe:

```bash
reynard image custom --off
```

Your file is saved at `/etc/reynard/image/Containerfile.off` and restored unchanged if you run `reynard image custom` again.

## Permissions and recovery

- Searching, listing, and checking status need no password.
- Updating approved inputs follows the **Update the system** permission.
- Switching between `stable` and `latest` or changing editions follows the **Switch the edition** permission.
- Editing the package list or custom Containerfile requires an administrator's password.
- Selecting or leaving `dev`, running `reynard dev try`/`link`/`unlink`, and starting standalone builds require an administrator.

If a build fails or is interrupted by low disk space or a power cut, your running desktop and boot menu entries stay intact. Free space or fix the error and re-run `reynard image build`; Reynard reconciles `bootc` state first and cleans only its own stale build artifacts under `/var/lib/reynard-build/containers`.
