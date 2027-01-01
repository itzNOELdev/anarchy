# The next round: upstream, atomic fixes and Rust

Final plan, 2027-01-01. Begun: atomic bugs 1, 2, 5, 6 and 7, the small extras and dictation are in. What is left is the numbered list under [To do](#to-do), paused while the Quickshell lint warnings are cleared. Each item starts only when the user says to begin it. The upstream commits it draws on are listed in [`docs/porting/upstream-review.md`](../../porting/upstream-review.md).

## The whole of it

| Area | What changes |
| --- | --- |
| Image | accounts and groups after updates, keyboard layout at boot and login, a test that updates a computer, the virtual machine panel's parts in DX |
| Desktop (`reynard/`) | 134 upstream fixes, minimized windows, headphones, dictation, themes that set more than colors, theme browser, desktop icons, small extras |
| Rouse (boot screen) | rewritten in Rust, then made customizable |
| New Rust programs | theme switching, AI usage and accounts, drive password and TPM |
| Jill | presses controls by name, a desktop and browser of her own, the user's own spoken commands |
| Den (Settings) | pages and rows for all of the above |
| Other apps | 36 upstream commits in albino, stash, warren, lure, collar, burrow, snare and pelt |
| Packages, manual, website | new recipes and pins; manual text with its area; pictures and website last |

Left out, by the user's decision: menu bar, window list, screen title, glass on the dictated window, enlarging pictures with a model, upstream's new themes, an animated boot logo, agents as always-on services, the cloud desktop. Later: the welcome tour and a Theme Studio.

## 1. Bugs from being atomic

Omarchy assumes a system that is changed in place. Ours is replaced whole: `/usr` is read-only, every file in it is dated 1970, `/etc` keeps the computer's own version of any file changed there, and the boot files are made once for everyone. Each row was looked for in our code or tried in our image.

| # | Bug | How sure | Fix |
| --- | --- | --- | --- |
| 1 | **An update's new accounts and groups are never made on installed computers.** `systemd-sysusers` runs only when `/usr` is newer than `/etc`, and both always say 1970. It hits everyone who moves from SX to DX (docker, libvirt, incus) or gets an app that needs an account. `images/build_files/services.sh` wrongly says it runs at every boot. | Skipped at the last boot of an installed computer, by its log; our image has the same unit | Run it at every boot; it changes nothing when nothing is missing |
| 2 | **`usermod -aG` says it worked and does nothing** for dialout, input, video, audio, lp, disk and about 40 other groups. They are only in the read-only `/usr/lib/group`; `usermod` writes a stray line to `/etc/gshadow` and exits 0. | Tried in our image | At boot, before people are added to groups, copy the groups people join from `/usr/lib/group` into `/etc/group`, with the same numbers, where missing. Adding and removing then both work: tried in our image |
| 3 | **Nobody's keyboard layout reaches the drive password prompt.** The boot files hold no layout, so it is always US. | The files are absent from the built image | Keep the layouts on the boot partition beside the colors |
| 4 | **Layouts chosen in Settings don't reach the login screen**, which reads `/etc/vconsole.conf` from the installation | Read in the code | One "keyboard" setting for desktop, login and boot |
| 5 | Turning on fingerprint, face or security key sign-in edits `/etc/pam.d/sudo` and makes a copy of polkit's file, so later fixes to those files never arrive while it is on | Read in the code | The image's files include one small file of ours, and only that changes |
| 6 | Choosing a DNS provider replaces all of `/etc/systemd/resolved.conf` | Read in the code | A file of its own in `resolved.conf.d` |
| 7 | Thumbnails are remembered by size and date, and an image's dates never change, so a replaced wallpaper of the same size keeps its old thumbnail | Read in the code; rare | Add the image's build number to what is compared |

**Checked and fine:** the desktop running old interface code after an update (Qt compares the contents; tried), theme files after an update, the shell's startup cache, apps in `/opt`, files under `/var`, removed services.

**A test that would have caught these.** The release checks only boot a fresh image. New: install the last release in a VM, add a second person, choose a German keyboard, turn on fingerprint sign-in's files and a DNS provider, update to the new image, and compare: every group and account exists, group changes work, the layout is right in all three places, and no file of ours in `/etc` has fallen behind without a reason. The same once from SX to DX.

For fixing at the source: `usermod` reporting success is a fault of shadow-utils, and the skipped step one of systemd with ostree. Both are to be looked up in their trackers; reporting needs the user's yes.

## 2. Upstream fixes

- 134 for the desktop, one by one as "Ported from Omarchy" commits: the lock screen and password prompts behind it, monitors and their workspaces, Wi-Fi, notifications, sound, recording, wallpaper, clock and battery, then the small ones.
- 36 commits for the other apps. Rouse's only where they matter before its rewrite; Pelt's limit on restarting a crashing wallpaper; Albino loses its `albino://` web links.
- The five about minimizing are replaced by section 3. AI usage fixes go into the Rust program, except those needed at once.
- Each is tested where it holds logic. A fix ours needs in another form is written for ours and names the commit.

## 3. Desktop

- **Minimized windows.** The dock comes out while one exists, also when it is off, and Alt+Tab and the overview show them dimmed, after the others. Tiny has no minimize button.
- **Headphones.** AirPods' listening modes and the battery of each bud and the case, in the sound panel, known by product number.
- **Dictation.** Pause or lower music while speaking and a list of names to get right, in Settings. `reynard transcribe <file>` makes text or subtitles with the model already there. Text while speaking comes later.
- **Desktop icons.** Off by default. Home, Documents, Disk, Network, Browser, Terminal, Settings, Trash, any app dragged from the app grid, and plugged-in drives. A second choice, also off, shows the files in `~/Desktop`. Icons stay where they are put on each monitor; keyboard and right-click work. Our own drawings in both icon sets. Nothing runs while nothing changes.
- **Small extras.** Pressed shortcuts shown while recording; the menu opening at its button, as a choice; agent or terminal in the Quake console; the agents' desktop apps on the account picked, and pinned to the dock; Claude's two sign-ins explained; how much memory a model is short; Google's web apps as one bundle; Mistral's icon; fonts to download in the menu's list; upright phone photos after converting.
- **When Hyprland has it:** X11 support that starts when an app needs it.
- **Measured first, on the hardware of an average PC:** encryption work queues and the lowest processor speed. `/tmp` stays in memory, as Fedora has it.

## 4. Themes that set more than colors

- `look.toml`, beside `dark.toml` and `light.toml`, holds what both halves share; a section in either half wins for that half. A theme without any of it looks as today.
- It can set corners, gaps, borders, gradients, shadows, blur and animations; terminal transparency and font; the shell's edges; icons, cursor, fonts, screensaver, About picture; where the bar, dock, icons, notifications and volume display go; the lock screen's layout; boot, login and shutdown screens; pictures for titlebars and window frames; a startup sound, off until turned on.
- The user's own settings always win. "Let themes change the layout" in Settings turns off the moving of things. All returns with the next theme.
- Lock layouts keep faces, fingerprints, avatars and Switch User.
- A theme from the internet can't run anything: values are checked against a list, and pictures, fonts and sounds have size limits.
- Changes morph in place, within the motion rules.
- **Theme browser** in the theme picker: our own list, both halves shown, with a search. The list lives in a repository of ours; creating it needs the user's word.
- **`reynard-make-theme`** learns `look.toml`, asks whether to make both halves and shows the preview after each change.
- Our 25 themes stay as they are until the user picks which get a look of their own.

## 5. Rouse in Rust

**Step one, the same thing.** Everything Rouse does now, drawn the same to the pixel at every size, scale and state.

- Libraries, all current: `drm` for the screen, `input` and `xkbcommon` for keys, touch and layouts (over the same system libraries as now), `fontdue` for letters as in Burrow, `png`, `toml`, `zeroize` for passwords. Not Aquamarine, which is C++ and brings more into the boot files.
- `unsafe` is denied everywhere but one small file, for kernel calls the libraries lack, such as the flicker-free hand-over and taking the console. Each use says why it is sound. The libraries have unsafe code of their own inside.
- Better than now: the first frame comes before input is opened, only what changed is drawn, and a screen that refuses its first frame is tried again and then in another mode. Both versions are timed; Rust must be no slower to the prompt and use no more processor while waiting.
- The C version ships until the new one has unlocked encrypted drives in a VM with one and two screens, wrong passwords, a TPM, a replaced graphics driver and a forced crash, and then on the user's own PC, with their agreement and the previous image kept to go back to. If it ever fails, the plain text prompt takes over.

**Step two, the layouts** (bug 3), with the active one's name on screen.

**Step three, the user's choices.**

| Part | Choices |
| --- | --- |
| Art | Reynard's logo, a picture, ASCII art, or none; size and color |
| Background | theme color, any color, the current wallpaper or a picture; blur and dimming |
| Text | font, size, color; the computer's name; a note such as "Found this? Please call…" |
| Password field | middle, left, right or bottom; width; dots, blocks or nothing shown |
| Beside it | keyboard layout, Caps Lock, restart and shut down buttons |
| Clock and date | on or off, place, size, 12 or 24 hours |
| Battery | on laptops |
| Unlocking | rolling bars, or still |

- On by default: the layout's name when it isn't the user's usual one, and Caps Lock. All else is off.
- Settings > Startup has a few ready-made looks, "Customize" for each choice, a preview drawn by Rouse itself, and Reset. Boot, login and shutdown share the look.
- It is kept in a small file on the boot partition, as the colors are; pictures are scaled once and limited in size. The prompt never waits for them. Whatever is broken is left out.
- That partition isn't encrypted: Settings says that whoever turns the computer on sees the picture and note. Since anyone holding the drive can change those files, each is checked before use.
- The clock follows the computer's own, with the saved time zone, and allows for Windows keeping it in local time.
- Not possible there: Wi-Fi, weather, notifications, Bluetooth keyboards, video, sound, anything in the home folder.

## 6. Scripts into Rust

Upstream chose Go without giving a reason; it reports only the speed. Reynard has seven apps in Rust already, and Rust checks more before a program runs.

| Program (working name) | Replaces | Ours now | Upstream after its rewrite |
| --- | --- | --- | --- |
| `brush` | choosing, building and applying themes | 0.25 to 0.36 s until the command returns, about 0.6 s until all is colored | 0.05 s, from 0.285 s |
| `tally` | AI usage and accounts, about 19,000 lines of Python | about 0.95 s for a refresh | 0.01 to 0.034 s, from 0.8 to 1.1 s |
| `latch` | drive password and TPM unlocking, 650 lines | mostly waiting for the drive | not comparable |

The figures come from different computers. Commands keep their names, arguments and output, and collectors the user adds still work. Old and new must give the same files for every theme and every collector before the scripts go. `latch` is for safety, not speed: a failed step is always undone and passwords are wiped. It comes last. Upstream's other boot tools are for Arch's boot loader and snapshots, which bootc does for us.

## 7. Jill

- Reads a window's buttons and fields by name through the accessibility service, and presses or fills them; picture and pointer remain for apps that publish none.
- A hidden workspace where she works while the user goes on, shown by a button on her card.
- The user's default browser with a profile of her own: open, press, fill, read, download. The user's tabs, sign-ins and passwords stay out of reach.
- Spoken commands of the user's own, from a file or Settings. They skip the model, not her rules.
- Sending, deleting, signing up and whatever she can't judge is asked each time. Buying, saved cards and reading mail are left out.

## 8. Virtual machines, in DX

A bar panel listing libvirt's machines: state, start, pause, stop, open the screen. It follows libvirt's events and runs nothing while closed. "New machine" opens virt-manager.

## 9. Packages, Settings, manual

- `brush`, `tally` and `latch` get folders with `LICENSE`, `NOTICE`, a recipe and a pin; GPL-3.0. Rouse's recipe turns to Rust. The desktop's image build takes them like the other apps.
- Den gains: the boot screen's looks, one keyboard setting, desktop icons, "Let themes change the layout", dictation's music and names, Jill's commands, the console's choice. All in existing pages.
- Every new hotkey is a default the user can change. Every new string is in the catalog.
- Manual text goes in with each area; `docs/boot-splash.md` and `docs/theming.md` too. Pictures, with wallpapers 1 and 2 only, and the website come last.

## To do

In this order; the number is what the user names to start one.

Two plans come before the list: [what each user may do](2027-01-01-user-permissions-design.md), then [local builds](2027-01-01-local-builds-design.md).

| # | What | Size | Section |
| --- | --- | --- | --- |
| 1 | The 37 most important upstream fixes | medium | 2 |
| 2 | The keyboard layout at boot and login, in the C version of Rouse (bugs 3 and 4) | medium | 1 |
| 3 | The test that updates an installed computer | medium | 1 |
| 4 | The 36 upstream commits for the other apps | medium | 2 |
| 5 | AirPods and headphones: listening modes, battery | medium | 3 |
| 6 | Virtual machine panel, in DX | medium | 8 |
| 7 | Minimized windows | heavy | 3 |
| 8 | The other 97 upstream fixes | heavy | 2 |
| 9 | Desktop icons | heavy | 3 |
| 10 | Jill's upgrades | heavy | 7 |
| 11 | `brush`: theme switching in Rust | major | 6 |
| 12 | `look.toml` and the theme skill; needs 11 | major | 4 |
| 13 | Theme browser; needs 11 | heavy | 4 |
| 14 | Rouse in Rust, the same as today | major | 5 |
| 15 | The boot screen's choices, with the user's own art; needs 14 | heavy | 5 |
| 16 | `tally`: AI usage in Rust | major | 6 |
| 17 | `latch`: drive password and TPM in Rust, tried only in a VM | major | 6 |
| 18 | Manual pictures, once everything visible is in | heavy | 9 |
| 19 | Website | major | 9 |

## Rules while building

- One finished piece, one commit, on `main`, not pushed without being told: a push is a release.
- What can be seen is put live for the user to try first; new looks come with renders.
- Tests for real logic; anything touching sign-in, encryption or booting is tried in a VM before it goes near a real computer.
- No timers that poll, and speed is judged against 8 GB of memory, a 9th-generation i5 and a SATA drive.
