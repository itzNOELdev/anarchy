# Building the system on your own computer

Decided 2027-01-01, not begun. It starts only when the user says to begin, after [permissions](2027-01-01-user-permissions-design.md), and needs the first release published at the new address.

## Three ways to get the system

| Channel | Where the system comes from | Updates |
| --- | --- | --- |
| **Stable** (default) | The tested image, downloaded | `reynard update` downloads the next one |
| **Latest, built here** | The newest `main`, built on this computer | `reynard update` gets the newest code and builds it when something changed |
| **Dev** | Your own checkout | Only `reynard image build`; the checkout is never pulled or changed |

Latest follows `main` whether or not its tests have passed, and says so when it is chosen.

On any of them you can add or remove packages. On Stable that is one layer on top of the tested image, built here, so nothing else has to be.

## Packages

- `reynard image search <words>`: looks in Fedora's packages through DNF
- `reynard image add|remove <package>…`: writes them to the list, then asks "Build now?"
- `reynard image list`: what you added and removed
- `reynard image build`: builds and makes it the next start
- `reynard image custom`: starts an own Containerfile, for whatever the list can't do

The list is JSON. Once there is an own Containerfile, `add` and `remove` change nothing and say where to edit it; no command ever edits a Containerfile. Removing something the desktop needs is refused, naming what would go with it. `rpm-ostree install` is turned off with `LockLayering=true` and points here.

## Files

| Path | What |
| --- | --- |
| `/etc/reynard/channel` | The channel, and the checkout's path for Dev |
| `/etc/reynard/image/packages.json` | Packages added and removed |
| `/etc/reynard/image/Containerfile` | Your own, if there is one |
| `/etc/reynard/source` | Latest's code, the newest commit only (about 120 MB) |

They are in `/etc` because they are an administrator's settings, and because each version of the system keeps its own `/etc`: going back to the previous one brings its list and code back too.

## Building

1. Get the code (Latest), or read the checkout as it is, uncommitted changes included (Dev).
2. Build the apps whose folder differs from their published package, with the same recipes our packages use; take the rest as published.
3. Build the image with Podman from `images/Containerfile`, from the Fedora base the last release used, so the published signed kernel modules fit.
4. Add the package list, or the own Containerfile, as the last layer. The image's own packages stay locked at their versions.
5. `bootc switch --transport containers-storage`, then offer to restart.

Skipped here: rechunking and the strongest compression, which only make downloads smaller. Podman's layers are kept, so a later build redoes only what changed. Free space is checked first. A failed or stopped build changes nothing, and the previous system stays in the boot menu.

The recipe runner moves from `reynard-linux/packages` into this repository, and both use it.

## Trying a change without building

`reynard dev try` puts your changes over the running system until the next restart:

1. It builds the apps you changed, as above.
2. It opens bootc's temporary layer over `/usr` (`bootc usr-overlay`), once per start.
3. It installs the new app packages and copies the changed desktop files into the layer.
4. It restarts the shell, and names whatever else has to be opened again.

Run it again after the next change. Restarting the computer removes all of it: the image, and the next start, are never touched.

- The layer is kept in memory, at most half of it, so the size is checked first.
- It covers `/usr` only. Changes to `/etc`, the kernel, the boot files or the image's build steps need `reynard image build`, and it says so when it finds any.
- While a trial is on, `reynard dev try --status` lists what was replaced.
- The shell is not restarted while the screen is locked.

`reynard dev link` and `unlink` are removed.

## Who may

| | Administrator | Standard account |
| --- | --- | --- |
| Search and list | yes | yes |
| Rebuild what was already approved, during `reynard update` | yes | as "Update the system" is set |
| Switch the channel between Stable and Latest | password | as "Switch the edition or channel" is set |
| Change the package list or Containerfile | password | an administrator types theirs |
| Dev builds and `reynard dev try` | password | no |

A Dev checkout has to belong to an administrator, and nobody else may be able to write in it or the folders above it, as its code becomes the system.

## Checks

- Tests for the list (add, remove, both at once, an own Containerfile, a damaged file), the choice of apps to build, and the checkout's ownership.
- In a VM: each channel from Stable and back, an update with a package list, a failed and a stopped build, going back a version, a full disk, and `dev try` with an app, the shell and a Hyprland plugin, then a restart.
- Once with SELinux on.
- Build times measured on the average user's computer before the manual names one.
- A manual chapter, and Settings > General > Updates shows the channel and the added packages.
