# Backstage

Where you see what every app uses, and decide what it may use. Apps nobody is looking at wait backstage, and are back the moment they are looked at. Any app can also be given its own cores, a processor limit, a memory limit or a priority, and whole cores can be parked.

It is a port of every feature of [`itscallssh/omarchy-nap`](https://github.com/itscallssh/omarchy-nap) (MIT, so its copyright notice comes along with any code taken), with what macOS, Windows, Android and GNOME do well added, and control over cores and limits that none of them have. "Nap" below is that project; the feature here is Backstage.

Backstage is its own feature with its own settings. Game Mode ([its spec](2026-12-30-game-mode-design.md)) runs on the same engine, and turning one on never turns on the other.

## Levels

| Level | What happens | Who gets it |
| --- | --- | --- |
| Full | Every core that is not parked, normal priority | Whatever is on screen, games, calls, sound, and apps marked to always run at full speed |
| Slowed | The slower cores and less priority; keeps running | Hidden apps, from 10 seconds after they are hidden |
| Paused | Frozen, no processor time at all; wakes when looked at | Hidden apps that have been slowed for a while, where pausing is on |

On processors with one kind of core, Slowed only lowers the priority.

**Defaults.** Plugged in, hidden apps are slowed and never paused: nothing stops working, and nobody has to know this exists. On battery, they are slowed, then paused after 5 minutes. Both can be changed, to leaving them alone as well.

## Sleeping apps: everything Nap does

- **Pauses** an app once all its windows have been off screen for 5 minutes (1 to 60), with the kernel's cgroup freezer. Its windows and memory stay as they were.
- **Wakes** it the moment one of its windows shows: a workspace, a special workspace, a pinned window or a second monitor. The overview, Alt+Tab and the peek inside a workspace show live windows, so they count as looking.
- **Keeps awake** what plays sound, uses the microphone or camera, shares the screen, downloads, holds the clipboard, or serves other apps (VPNs, proxies, local servers). Each of these is its own switch. So is the user's keep-awake list, which starts with Steam, OBS, Kdenlive, Blender and virtual machines.
- **Breathes:** thaws a paused app for a moment every few seconds, so it answers Hyprland and keeps its connections. If Hyprland still finds one not responding, everything wakes, and it breathes longer for ten minutes.
- **Messengers doze:** thawed every second, and longer when busy, so messages and calls arrive on time. Web apps of the same services count.
- **Terminals and editors** pause only when nothing in them works: no agent, command, build, server, shared session or recent output.
- **Away mode**, on battery by default, always, or never: everything pauses a minute after the screen is locked, dark or under the screensaver, and what is off screen after two minutes without input. Coming back wakes what is on screen at once.
- **Smart mode:** learns a wait for each app: up to four times longer for one that is often come back to, half for one left for hours, shorter on battery, for heavy apps and during fullscreen, and never under a minute. It says when and why a wait changed, and can forget one app or all.
- **Hands back memory** from long sleeps: when memory runs short (the default), always, or never. A tenth at a time, and never below half of what the app had.
- **Shows what it saved:** processor time, battery minutes (marked as an estimate), memory, how often, what was saved while away, and a 24-hour chart.
- **Never leaves an app frozen.** What it freezes is written down before it is frozen and crossed out only once it is seen running again, so a crash, a stop or a kill is always recovered from. Entries name the exact app, never one restarted in its place. If Hyprland can't be asked what is on screen, everything wakes.
- **Several of one app** are told apart, and pause separately where they are separate processes. A browser split over several units pauses as a whole.
- **Commands** for all of it, listed below.

## Sleeping apps: what others do that Nap does not

| Feature | Seen in | Default |
| --- | --- | --- |
| Slowed, a step between running and paused | Windows' Efficiency mode, macOS' App Nap | On |
| Different behaviour plugged in and on battery | Android, Windows | On |
| Follows the power profile: Power Saver counts as on battery | Windows' Energy saver | On |
| An app that asks the system not to sleep is left running (inhibitors) | macOS | On |
| Paused apps breathe less often the longer they are left | Android's Doze | On, messengers excepted |
| Apps running with no window are listed, and can be closed there | GNOME | Shown, never paused by themselves |
| One notice when a hidden app has used a lot for ten minutes, offering to send it backstage | Android, macOS | On, once a day for each app |
| Pause the window in use, by command or a hotkey of the user's choice, until it is looked at anew | `hyprfreeze` | No hotkey set |
| A paused app is marked where it is seen: dimmed in the dock, with the symbol | Edge's sleeping tabs | On |

Things that must wake a paused app, because a user would call anything else broken: clicking its notification or tray icon, the media keys, opening a link or file with it, dropping something on it, and pasting what it copied.

Everything is woken before a logout, a restart, a shutdown and the computer's own sleep, so every app gets to save and quit properly.

## Cores

The *Processor* tab shows every core as a tile that fills with its load, fast ones and slower ones apart, with the apps using most beside them.

- **Park cores.** A parked core is given to no app. Parking the fast ones makes a laptop cool and quiet. Clicking a tile parks one, clicking the heading parks a kind. Two cores always stay open.
- **Ready-made choices:** All cores, Quiet (fast cores parked), and Focus (the app in use has the fast cores to itself, and every other app shares the rest).
- **Park by itself on battery** is a switch, off by default.
- **Cores for one app:** any, fast ones, slower ones, or chosen from the same tiles.
- Fast and slower cores are told apart by what the kernel says of each, so it holds for Intel's P and E cores, AMD's compact cores, and the half with more cache on AMD's X3D. Two threads of one core are shown as one tile.

Parking is done by leaving a core out of what apps may use, and an unused core goes to its deepest sleep by itself. Switching one off entirely needs an administrator, gains little on top, and is not done. The desktop itself, sound and system services stay free to use any core, so nothing done here can lock anyone out of undoing it.

## Limits for one app

| Control | Choices | State |
| --- | --- | --- |
| When hidden | As the others, keep at full speed, slow down, pause | |
| Cores | Any, fast, slower, chosen | |
| Priority | Lower, normal, higher | |
| Processor limit | None, or a share of the whole processor | |
| Memory limit | None, or an amount | Experimental |

- Each is set for this time only, or for always.
- **The memory limit is soft.** An app over it has its least used memory compressed and gets slower, but is never closed for it. The smallest amount offered is a little more than half of what the app uses at that moment, and one that is slowed badly by its limit for a minute is told about, with a button that lifts it.
- What is set holds whether the app is hidden or not. Being hidden can only take more away.
- No limits can be set for the desktop's own parts.

## With Game Mode

Game Mode is built on this engine and has none of its own.

| Game Mode needs | Backstage gives |
| --- | --- |
| The game on the fast cores, alone | Focus, held on the game |
| Background apps out of the way | The Slowed level, for every app but those marked for full speed |
| Voice chat and recorders untouched | The same "always full speed" list |
| The game asked first for processor and memory | Priority, and protected memory |
| Everything back as it was | Holds: a layer over the user's own choices, which ends with Game Mode or with a crash of it |

One place decides an app's level and cores. The user's own rule for an app wins over a hold.

## How it is built

- A small helper in its own folder, as Jill's is, and a panel, a bar icon and a Settings page in Anarchy's look. It runs only while Backstage, a limit or Game Mode needs it.
- It follows events: Hyprland's socket, PipeWire, UPower, and the idle protocol. The original checks some things on a timer; each of those is replaced by an event where there is one, and otherwise runs only while an app is waiting to pause. Live numbers are read only while the panel is open.
- Apps are controlled through the systemd unit each already runs in, with settings that are gone after a restart. An app without its own unit is left alone, and so is everything the desktop is made of.
- Rules are kept in one file, are put back at login, and Backstage off means every app is let go at once.
- Every default can be changed, and any hotkey is only a default.

Tried on 2026-12-30 with throwaway programs, on an i9-14900HX, with no password asked for: one app held to the slower cores and to chosen ones, a whole group kept off the fast cores, a 25% processor limit, a program that wanted 300 MB held to 149 MB and still running, 50 MB handed back on request, and a frozen program let go in about a millisecond.

## Where it is

- **Symbol:** its own, drawn for `anarchy.ttf`: a window slipping out of sight behind an edge.
- **Bar:** the symbol with a count, there only while something is paused, slowed or parked. Click opens the panel, middle-click brings everything back, right-click turns Backstage on or off.
- **Panel:** three tabs. *Apps* groups them as paused, slowed down, running, and without a window, each with the reason, what it uses and, where it will be paused soon, when, and buttons to bring one back, send it backstage now, go to it, or keep it at full speed. Clicking a row opens its limits in place. *Processor* has the cores. *Saved* has processor time, battery and memory, with the 24-hour chart. It works from the keyboard as well. A gear opens the Settings page.
- **Settings:** a Backstage page: what hidden apps do plugged in and on battery, after how long, what keeps them running, memory, cores, and rules for single apps.
- **Menu:** a switch under Trigger > Toggle, a pause for an hour, and the panel found by searching.
- **Dock:** paused apps are dimmed and carry the small symbol. Looking at one brings it back. The right-click menu has "Send backstage" and "Always full speed".
- App icons are the ones the dock shows: the icon set in use, in the theme's colors, changing with both.
- No default hotkey; one can be set like any other.

## Commands

`anarchy backstage` with: `status [--json]`, `wake [app|all]`, `now <app>`, `go <app>`, `full <app>`, `allow <app>`, `pause [minutes]`, `resume`, `on`, `off`, `toggle`, `limit <app> [--cores fast|slow|0-7] [--processor 25%] [--memory 2G] [--priority low] [--once]`, `park [fast|slow|0-7|none]`, `rules [--json]` (every app that was given something of its own), `reset <app>` (like every other app again), `set <setting> <value>`, `forget [app]`, `check` (what works on this computer), `measure [seconds]` (the real use of every app, before and after) and `recover`. One of several copies is named as in Nap: `kitty#2`, `kitty@3` for the one on workspace 3, `@3` for all of them there.

## Left out

- Closing apps that slept for long and opening them again later: unsaved work can be lost.
- Limits on the network and the graphics card for one app: both need an administrator today.
- Priority for the disk: it does nothing on NVMe drives as Fedora sets them up. A limit in MB a second is possible, and is worth trying later.
- Nap's own install, update and old-version steps, as this is part of the image, and its Persian texts, as Anarchy speaks English.

## Order

1. The engine: levels, waking, keeping awake, never leaving anything frozen, holds, cores and limits. Tried on test apps in a hidden desktop first.
2. Terminals and editors, messengers, away mode, smart mode and memory.
3. The panel with its three tabs, bar icon, dock, Settings page and savings.

Each step gets random rounds, as session restore did: apps opened, hidden, limited, woken and killed in any order, with the helper killed at any moment, after which nothing may be left frozen, limited or parked that should not be.
