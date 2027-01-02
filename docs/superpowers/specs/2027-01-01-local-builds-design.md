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

## An own Containerfile

It always starts from a finished Reynard image, never from Fedora's:

| Channel | What it starts from |
| --- | --- |
| Stable | The tested image, as published, of this computer's edition and graphics card |
| Latest, Dev | The image just built from the code |

`reynard image custom` writes this, which builds as it is:

```dockerfile
# Reynard fills this in: the tested image on Stable, the one built here otherwise.
ARG REYNARD_IMAGE
FROM ${REYNARD_IMAGE}

# The repositories Reynard is built with, for this build only. Without the #, dnf
# finds their packages too; conflicts between them are yours to sort out.
# RUN cp -r /usr/share/reynard/image/repos/. /etc/

# Your changes go here.
RUN dnf -y install htop

RUN bootc container lint
```

- Moving from the list to a Containerfile is a path of its own, and goes one way. Everything added and removed so far is written into the new file, one package a line, as the same `dnf` steps the list is built with, so the first build gives the same system. It names what it carried over. Without a list, the example line is a comment.
- Nothing is ever read back from a Containerfile into the list, as it can hold anything. The list stays as it was on the day of the move, unused.
- Running `reynard image custom` again opens the file that is there, and never writes over it.
- `reynard update` looks for a newer image to start from, and builds the same changes on top of it. Nothing has to be edited for an update, a switch of edition, or a change of channel.
- The tested image's signature is checked before anything is built on it (see 1 [below](#found-before-building-it)).
- Before the result is used, it is checked to still be Reynard: the desktop's packages, its kernel and its boot files are there, and `bootc container lint` passes. A Containerfile that starts from something else, or removes part of the desktop, stops there with the reason, and the running system stays as it is.
- When a new image makes the Containerfile fail, the update says so and keeps the current system. `reynard image custom --off` goes back to the list as it was, and keeps the file for later.

### The repositories we build with

Our build deletes its extra repositories when it is done, and the installed system never has them. `finish.sh` moves the very files it used to `/usr/share/reynard/image/repos/`, where `dnf` doesn't look, instead of deleting them: `yum.repos.d/` with each repository, and `dnf/repos.override.d/` with which are on and which comes first. Nothing is written out a second time, so they can't differ from our build's. The one line in the Containerfile copies both in, for somebody who wants everything our build can reach. They are deleted again after the last layer, as in our own build. No command turns them on, and the package list never uses them.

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

## Running the desktop from a checkout

Two commands point the desktop at a checkout without building, and differ only in how long it lasts:

| Command | Lasts | Written to |
| --- | --- | --- |
| `reynard dev try <checkout>` | until the computer restarts | `/run/reynard/dev/<uid>`, which every start empties |
| `reynard dev link <checkout>` | until `reynard dev unlink` | `/etc/reynard/dev/<uid>` |

- Both are today's repoint of `REYNARD_PATH`, in one shared piece of code, and count from the next login. With both on, `try` wins, and the link is back after the restart.
- `reynard dev unlink` ends whichever are on. `reynard dev status` says which is on and where it points.
- They count only for the administrator who started them. The others, the login screen and the system's services keep the image's files.
- They cover what is found through `REYNARD_PATH`: commands, shell, themes and defaults. An app, a file in `/etc` or anything deeper takes `reynard image build`.
- A link outlives updates, so after one `reynard update` says that the desktop still runs from the checkout.

`/etc/reynard.conf` goes. So does the `sudo` rule `link` writes, if `sudo` keeping an administrator's own `PATH` proves to cover it.

## Found before building it

Looked for in our image and code on 2027-01-01.

| # | What goes wrong | Seen | What is done |
| --- | --- | --- | --- |
| 1 | Releases are signed, but no computer checks the signature. `bootc` checks what the image's `policy.json` asks for, and ours accepts anything | With the key and a rule in place, our published image is accepted and a wrong key is refused after 3 seconds, before anything is downloaded | The image carries `cosign.pub` and a rule for `ghcr.io/reynard-linux`. The pull itself checks, so there is no step beside it, and it is always the very image that gets installed. Images built here come from this computer's own storage, which has no rule. Done first, as a change of its own |
| 2 | Removing one package takes the desktop along without a word. The version locks don't stop it: they hold versions, not packages | `dnf remove hyprland` offers to remove 19, six of our apps among them | The image's packages can't be removed, except for a short list in the repository of apps that are fine to go, such as Helium. What somebody added they can always remove. The same packages are protected in DNF, so an own Containerfile gets the refusal too; whoever really means it can lift that there |
| 3 | A package that installs into `/opt` or `/var` loses those files, as an update never carries them over | `/opt` leads to `/var/opt`; `finish.sh` handles this once, before the added packages | The same steps run again after the last layer, from one shared script |
| 4 | A package needs newer versions than an older image has, and every package of the image is locked | 14,778 lines of locks | A build always starts from the newest image of its channel, so adding a package also updates |
| 5 | A package isn't in the repositories, when it is added or at a later update | `dnf` stops at a name it can't find, and the whole build with it | `add` looks it up at once. If it isn't there, it offers to leave it out, or points to an own Containerfile. An update asks the same; with nobody to ask, it keeps the current system and notifies |
| 6 | The update check, and the edition Settings shows, read the name of the image the system came from, which is a local one after a build | `reynard-update-available`, `reynard-update-image-current` | A build records the edition and the image it started from, and both read that |
| 7 | Old builds fill the drive | Every build leaves layers behind | Our builds have a storage of their own, apart from the user's Podman images, which are never touched. Only the last build is kept, with the layers the next one reuses. To be tried: `bootc` taking an image from there |
| 8 | Steam, HandBrake and others aren't found | The repositories we build with are deleted at the end of our build, which leaves Fedora's. One of them, negativo17's multimedia, has both | That stays so: `search` and `add` know only the repositories the image has, and point to `reynard software`, Flathub or an own Containerfile. Ours are offered only in an own Containerfile ([above](#the-repositories-we-build-with)), as mixing them takes care with conflicts and with which one comes first |
| 9 | Another kernel would be left without our signed modules | Modules are built for one exact kernel | The list refuses kernels; the check after a build refuses a kernel without them |
| 10 | A package changes what starts the computer, and the boot files don't have it | `initramfs.sh` runs before the added packages | The boot files are made again when something they are made from has changed |
| 11 | Two builds, or a build and an update, at once; a laptop that sleeps in the middle | The update has a lock, a build would not | The build takes the update's lock, and the computer is kept awake. After a power cut, the next build goes on from the last finished step |

Latest's code comes from GitHub over an encrypted connection, but the commits themselves aren't signed, so it is trusted as far as the repository is. Choosing Latest says so.

## Order of work

Each step is committed by itself, with its tests passing. Nothing is pushed until the user says so, as a push is a release.

It is done in two parts, with a stop between them for the user to try the first. Part one, steps 1 to 5, is complete on its own: packages added to and removed from the tested image, which is what most people need. Part two, steps 6 to 9, builds the whole system.

1. The signature check (1), tried on the published image: ours is accepted, an unsigned one and one with another key are refused.
2. The one thing not proven yet: an installed system, in a VM, switches to an image built on it, from our builds' own storage, restarts into it, and goes back (7). If `bootc` can't read from there, the builds go into the computer's ordinary root storage instead, under a name of their own. Nothing that follows is built before this works.
3. `reynard dev try` and `link`.
4. The package list: `search`, `add`, `remove`, `list`, with the allowed removals and the protected packages (2, 5, 8, 9).
5. `reynard image build` on Stable, and `reynard update` with a list (3, 4, 6, 10, 11).
6. Building changed apps, then Latest and Dev.
7. `reynard image custom`, with our build's repositories.
8. Settings, after its pictures are approved.
9. The checks below in a VM, then the manual.

The list of apps that may be removed, until the user changes it: Helium, Ghostty, Kitty, imv, mpv, Papers, KDE Partition Manager, Stash, Albino and the extra input methods. Each comes out without taking another of our packages along. Ghostty, Kitty and Foot can't all go, since one terminal has to stay.

### Size

An estimate from permissions for each user, which took about 750 lines, 40 files and 3 commits: this is about three times that, 2,000 to 2,500 lines with tests and documents, 60 files, 12 to 15 commits.

| Step | Size | What is hard |
| --- | --- | --- |
| 1. Signature check | small | Written, not tried; kept in `git stash` |
| 2. Proof in a VM | small, slow to run | May change where builds are stored |
| 3. `dev try` and `link` | medium | `/etc/reynard.conf` goes everywhere |
| 4. Package list | medium | What may be removed |
| 5. Build and update | largest | Failed builds, disk space, going back |
| 6. Latest and Dev | large | Building the apps on the user's computer |
| 7. Own Containerfile | small | Carrying the list over |
| 8. Settings | medium | Pictures first |
| 9. VM checks, manual | slow to run | Each channel, there and back |

On a computer, adding packages on Stable is one layer on the tested image. Latest and Dev build the whole system, which is about 12 GB unpacked for SX, and check first that there is room for it.

## Who may

| | Administrator | Standard account |
| --- | --- | --- |
| Search and list | yes | yes |
| Rebuild what was already approved, during `reynard update` | yes | as "Update the system" is set |
| Switch the channel between Stable and Latest | password | as "Switch the edition or channel" is set |
| Change the package list or Containerfile | password | an administrator types theirs |
| Dev builds, `reynard dev try` and `link` | password | no |

A Dev checkout has to belong to an administrator, and nobody else may be able to write in it or the folders above it, as its code becomes the system.

## Checks

- Tests for the list (add, remove, both at once, moving to an own Containerfile with the same packages before and after, a damaged file), the choice of apps to build, and the checkout's ownership.
- In a VM: each channel from Stable and back, an update with a package list, a failed and a stopped build, going back a version, a full disk, `dev try` gone after a restart, `dev link` still there, and neither reaching another user.
- Once with SELinux on.
- Build times measured on the average user's computer before the manual names one.
- A manual chapter, and Settings > General > Updates shows the channel and the added packages.
