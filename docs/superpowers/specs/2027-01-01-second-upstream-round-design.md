# Second upstream round

Written 2027-01-01, not started. It says what Reynard takes from the upstream commits in [`docs/porting/upstream-review.md`](../../porting/upstream-review.md), what it does its own way, and what it leaves. Nothing here is built until the user says to begin.

## Decided

| Part | Decision |
| --- | --- |
| Fixes | all 170 |
| Minimized windows, headphones, dictation, spoken commands, photo orientation | improve ours |
| Themes that change more than colors | yes, extended to our dark and light halves |
| Desktop icons | yes |
| Menu bar | no: upstream's shows the same list for every app, and apps' real menus can't be had for all of them, see below |
| Window list, screen title | no: the dock does the first, and nobody needs the second |
| Boot screen | our own rewrite in Rust, with settings; not Aquamarine |
| Theme switching, AI usage and accounts | rewrite in Rust |
| Drive password and TPM unlocking | rewrite in Rust |
| Working apps and the browser by name | into Jill |
| Virtual machine panel | yes, in DX |
| Theme-making skill | update it; no Theme Studio for now |
| Welcome tour | later |
| Glass on the window dictated into, enlarging pictures with a model, their new themes | no |
| Agents as services, the cloud desktop | no; explained below |

## 1. Fixes

Ported one by one as "Ported from Omarchy" commits, in the order of the review: first, next, small, then the other apps. A fix that Reynard's code needs in another form is written for Reynard and still names the commit. Work on Rouse's C code is limited to what matters before its rewrite.

## 2. Minimized windows

- The dock comes out while a window is minimized, also when it is off, and goes again after the last one is back.
- Alt+Tab and the overview show minimized windows, dimmed and after the others. Choosing one brings it back.
- Tiny has no dock, so its titlebars have no minimize button.

## 3. Headphones and dictation

- AirPods get their listening modes and the battery of each bud and the case in the sound panel. They are known by their product number, not by their name.
- Dictation in Settings gains: pause or lower music while speaking (Voxtype's own settings), and a list of names and words to get right.
- Text appearing while the user speaks comes later, once it is as accurate as today's.
- `reynard transcribe <file>` writes the text or subtitles of a sound or video file with the dictation model already installed.

## 4. Jill

She has files, commands, jobs, undo, memory, a look at the screen, and the mouse and keyboard. She aims by coordinates in a picture, on the user's own screen. New:

- **Controls by name.** She reads a window's buttons and fields from its accessibility tree and presses or fills them by name. The picture and the pointer remain for apps that publish none.
- **A desktop of her own.** A hidden workspace where she works while the user goes on. A button on her card shows it.
- **A browser of her own.** The user's default browser with a separate profile: open, list, press, fill, read, download. The user's own tabs, sign-ins and passwords are out of her reach.
- **Spoken commands.** The user writes phrases and what they run in a file, or adds them in Settings. They skip the model, and still pass her rules.
- Her rules do not loosen. Sending, deleting, signing up and anything she can't judge is asked first, each time.
- Left out until the user asks: buying things, saved cards, and reading mail for sign-up codes.

## 5. Themes that set more than colors

Everything is optional. A theme without it looks as it does today.

- `look.toml`, beside `dark.toml` and `light.toml`, holds what both halves share. The same section in `dark.toml` or `light.toml` wins for that half, so a light half can have soft shadows and a dark one none. Upstream has one file for this with per-mode overrides; ours keeps the two palettes readable on their own.
- What it can set: corners, gaps, borders, gradients, shadows, blur, animations; terminal transparency and font; the shell's edges and shadows; icon set, cursor, fonts, screensaver, About picture; place and look of the bar, dock and desktop icons; notification and volume display corner; lock screen layout; boot, login and shutdown screens; titlebar and window frame pictures; a startup sound.
- **The user's own settings always win.** A theme only fills in what the user never set. One switch in Settings, "Let themes change the layout", covers the bar, dock, icons and lock screen. Everything returns with the next theme.
- Switching halves or themes morphs corners, gaps and colors in place, within the motion rules.
- The lock screen layouts (field, clock, corner, boot screen) keep faces, fingerprints, avatars and Switch User working in each.
- Startup sounds are off until turned on.
- A theme from the internet still can't run anything. Each value is checked against a list, and pictures and sounds have size limits.
- Our 25 themes stay as they are at first. Which of them get a look of their own is decided one by one with the user.

**Theme browser.** The theme picker gains a page of themes to install, from our own list, each shown in both halves with a search. Fonts to download appear in the menu's font list.

**Theme skill.** `reynard-make-theme` learns `look.toml`, asks whether to make both halves, and shows the drawn preview after every change. That covers most of Theme Studio, which adds a window beside the chat where colors are clicked and changed.

## 6. Desktop icons

- Off by default. In the menu under Appearance, and in Settings.
- Home, Documents, Disk, Network, Browser, Terminal, Settings and Trash; the user picks which, their order and the side.
- Beyond upstream: any app can be added by dragging it from the app grid, plugged-in drives can show while they are in, and Trash shows when it is full. Icons are dragged into place and stay there on each monitor.
- Double-click opens, arrow keys move, and the right-click menu is Stash's.
- Our own icons, in both sets. Nothing runs while no icon changes.
- Files and folders in `~/Desktop` can show as well, as on Windows. This is a choice of its own, off by default.

## 7. The boot screen in Rust

Rouse keeps its name and everything it does: graphics card hand-over, several screens, scale, touch, keyboard layouts, showing the password, rolling logo bars, and the flicker-free hand-over to the desktop.

**Rewrite**

- It talks to the kernel's display interface directly, as now. Aquamarine is C++ and would add libraries to the boot image.
- `unsafe` is denied for the whole program except one small file for the few kernel calls no safe library offers. Each use there says why it is sound.
- Taken from upstream's version: the first frame is shown before input is opened, only what changed is redrawn, and an output that refuses its first frame is tried again, then in another mode.
- Passwords are wiped from memory after use and never logged.
- The C version stays the one that ships until the Rust one draws the same pictures, pixel for pixel, for every size, scale and state, and has unlocked encrypted drives in a VM with one and two screens, wrong passwords, a TPM, a hot-swapped graphics driver and a crash. If it ever stops, the plain text prompt takes over: nobody may be locked out of their drive by a picture.

**What the user can change**

| Part | Choices |
| --- | --- |
| Background | theme color, a color, the current wallpaper, or a picture; blur and dimming |
| Logo | Reynard, a picture, ASCII art, or none; size and color |
| Unlock animation | rolling bars, a soft pulse, or none |
| Password field | middle, left, right or bottom; width; dots, blocks or nothing shown |
| Clock and date | on or off, place, size, 12 or 24 hours |
| Text | the computer's name, and a note such as "Found this? Please call…" |
| Picture | the user's avatar, on a computer with one person |
| Shown beside the field | keyboard layout, Caps Lock, battery, restart and shut down buttons; each on or off |
| Lettering | font, size and color of all text |

**The keyboard layout must be fixed first.** The boot screen reads its layouts from `/etc/vconsole.conf` as it was when the image was built (`module-setup.sh`), so by the code nobody's own layout reaches it: someone with a German keyboard types their drive password as if it were the image's. The chosen layouts are to be stored on the boot partition with the colors, by the system whenever they change. The active layout's name shows whenever there is more than one, and by default whenever it isn't the user's own. To be confirmed in a VM with a second layout before the fix.

**What works before the drive is open**

| Reliability | What |
| --- | --- |
| Always | anything stored on the boot partition beforehand: art, pictures, text, fonts, colors, placement, layouts; Caps Lock; restart and shut down |
| Nearly always | clock and date (wrong if the computer's own clock is); battery (its driver is part of Fedora's kernel) |
| Short and small only | an animated logo, as a few pictures with a size limit |
| Not at all | Wi-Fi, weather, notifications, Bluetooth keyboards, video, sound, anything from the home folder, and content that changes by itself |

The files on the boot partition can be changed by anyone who holds the drive, so every value, picture and font is checked and limited in size, and none can stop the prompt from showing.

- Settings > Startup has the choices with a preview drawn by Rouse itself, so it can't differ from the real screen. A few ready-made looks come first; every single choice is behind "Customize". Reset brings today's look back.
- Boot, login and shutdown screens share the look, so nothing jumps between them.
- The settings travel the way the colors already do: a small file on the boot partition, so the image's boot files are never rebuilt. A picture is scaled and stored there once, with a size limit.
- The prompt never waits for a picture. It comes up on the plain color as fast as today, and the picture fades in. A broken setting or picture falls back to today's look.
- The boot partition isn't encrypted. Settings says plainly that whoever turns the computer on sees the picture, name and note. The avatar, name and note are off by default.
- The clock reads the computer's own clock with the saved time zone, and allows for Windows keeping it in local time.

## 8. Scripts into Rust

Upstream moved these to Go and gives no reason beyond the speed it measured. Reynard uses Rust: seven of its apps are in it already, it checks more before the program runs, and one language is easier to keep than two. For these jobs both are about equally fast.

| Part | Ours now | Upstream's own figures |
| --- | --- | --- |
| Theme switch, until the command returns | 0.25 to 0.36 s | 0.285 s in scripts, 0.051 s in Go |
| Theme switch, until every app has its colors | about 0.6 s | not given |
| Refresh of all AI usage, no accounts signed in | about 0.95 s | 0.8 to 1.1 s in Python, 0.01 to 0.034 s in Go |

Ours were measured in the Reynard image on the user's PC with six cores; upstream's on their machine, so the two columns don't compare exactly.

- One program each, in new folders with their own licence, notice, package and pin. The commands keep their names, arguments and output. Collectors the user adds still work.
- Every theme and every collector must give the same files as today before the old scripts go.
- **Drive password and TPM unlocking** (about 650 lines) spend their time waiting for the drive, so speed won't change. The gain is safety: a failed step is undone every time, and passwords are wiped from memory. It comes last. The rest of upstream's boot tools handle Arch's boot loader, kernels and snapshots, which bootc does for us.

## 9. Virtual machines in DX

- A bar panel for the machines libvirt knows: name, state, start, stop, pause, open its screen. It listens for libvirt's own events and runs nothing while closed.
- "New machine" opens virt-manager, which DX has. Only DX carries the panel.
- Upstream's panel drives Omamox, their tool for throwaway copies of Omarchy. A throwaway Reynard is possible later.

## 10. The small rest

| Part | Proposed |
| --- | --- |
| Agents' desktop apps on the account picked, pinned to the dock; Claude's two sign-ins explained; how much memory a model is short | yes |
| Showing shortcuts while recording; the menu opening at its button, as a choice | yes |
| Quake console: agent or terminal | yes, in Settings |
| Google's web apps as one bundle; Mistral's icon | yes |
| X11 support starting when needed | when Hyprland has it |
| Encryption work queues, lowest processor speed | measure on an average PC first |
| `/tmp` on the drive | no: ours follows Fedora |
| Titlebar buttons from pictures | with the themes |
| Screen readers in Stash | yes |

**Agents as services** keep Claude Code, Codex or Antigravity running from boot, also when nobody is signed in, so a phone or another computer can give this one work. It helps people who are away from their PC and do that. It also leaves an account able to run commands here all the time. Decided: no.

**The cloud desktop** is a light Omarchy for a rented server with no screen or graphics card, reached over the network. It gives nothing to someone who sits at their computer. Decided: no.

## Order

1. Fixes, with minimized windows.
2. Headphones, dictation, the small rest.
3. Rust: theme switching first, since themes build on it, then AI usage.
4. Themes, theme browser and skill.
5. Desktop icons.
6. Boot screen: the same thing in Rust first, shipped alone; the settings after it.
7. Jill.
8. The virtual machine panel.
9. Drive password and TPM.

Each piece is its own commit with tests for its logic. What can be seen goes live for the user to try before it is committed. Nothing is pushed without being told.

## Why no menu bar with apps' real menus

The user wanted it if it were easy for all apps, and otherwise not. It isn't:

- On Wayland an app has to tell the compositor where its menu is. KDE has its own protocol for that; Hyprland 0.57 has none, so a plugin of ours would have to add it.
- Even in KDE it is patchy: Qt apps work, native GTK apps mostly don't, and browsers and Electron apps vary.
- Many of the apps here have no menu at all: terminals, Reynard's own apps, and most new GTK apps.

Worth another look if Hyprland gains the protocol.
