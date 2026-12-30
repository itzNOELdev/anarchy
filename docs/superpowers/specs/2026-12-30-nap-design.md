# Nap

Apps nobody is looking at rest, and wake when they are looked at again. A port of every feature of [`itscallssh/omarchy-nap`](https://github.com/itscallssh/omarchy-nap) (MIT, so its copyright notice comes along with any code taken), plus resting on the slower cores, which Nap does not have.

Nap is its own feature with its own settings. Game Mode ([its spec](2026-12-30-game-mode-design.md)) uses parts of it, and turning one on never turns on all of the other.

## Levels

| Level | What happens | Who gets it |
| --- | --- | --- |
| Full | Every core, normal priority | Whatever is on screen, games, calls, sound, and apps marked to always run at full speed |
| Calm | The slower cores and less priority; keeps running | Hidden apps, where the user chose Calm |
| Asleep | Frozen, no processor time at all; wakes when looked at | Hidden apps, where the user chose Asleep |

The user picks what hidden apps do (nothing, Calm or Asleep) and can set any app apart from that. On processors with one kind of core, Calm only lowers priority.

## Everything Nap does

- **Sleeps** an app once all its windows have been off screen for 5 minutes (1 to 60), with the kernel's cgroup freezer. Its windows and memory stay as they were.
- **Wakes** it the moment one of its windows shows: a workspace, a special workspace, a pinned window or a second monitor. The overview, Alt+Tab and the peek inside a workspace show live windows, so they count as looking.
- **Keeps awake** what plays sound, uses the microphone or camera, shares the screen, downloads, holds the clipboard, or serves other apps (VPNs, proxies, local servers), and the user's keep-awake list.
- **Breathes:** thaws a sleeping app briefly every few seconds, so it answers Hyprland and keeps its connections.
- **Messengers doze:** thawed every second, and longer when busy, so messages and calls arrive on time.
- **Terminals and editors** sleep only when nothing in them works: no agent, command, build, server or shared session.
- **Away mode:** everything rests while the screen is locked, dark or under the screensaver, and what is off screen while the user is idle.
- **Smart mode:** learns a wait for each app, shorter on battery, for heavy apps and during fullscreen, and can be told to forget.
- **Hands back memory** from long sleeps when memory runs short, gently.
- **Shows what it saved:** processor time, battery minutes (marked as an estimate), memory, and a 24-hour chart.
- **Never leaves an app frozen.** What it freezes is written down before it is frozen and crossed out only once it is seen running again, so a crash, a stop or a kill is always recovered from. Entries name the exact app, never one restarted in its place.
- **Commands:** status, wake, sleep now, go to, never, allow, pause, resume, settings, a check of what works here, and a measurement on the user's own apps.
- **Several of one app** are told apart, and rest separately where they are separate processes.

## Anarchy's side

- A small helper in its own folder, as Jill's is, and a panel, a bar icon and a Settings page in Anarchy's look.
- It follows events: Hyprland's socket, PipeWire, and the idle protocol. The original checks some things on a timer; each of those is replaced by an event where there is one, and otherwise runs only while an app is waiting to rest.
- One place decides an app's level. Game Mode asks it for levels rather than touching apps itself, and gives them back when it ends.
- Apps are controlled through the systemd unit each already runs in. An app without its own unit is left alone, and so is everything the desktop is made of.
- Every default can be changed, and any hotkey is only a default.

## Where it is

- **Bar:** a "zzz" icon with a count, there only while something rests. Click opens the panel, middle-click wakes everything, right-click turns Nap on or off. Not a moon, which is Night Light's.
- **Panel:** two tabs. *Apps* groups them as asleep, on the slower cores, resting soon and awake, with the reason, and buttons to wake one, rest it now or keep it at full speed. *Saved* has processor time, battery and memory, with the 24-hour chart. A gear opens the Settings page.
- **Settings:** a Nap page: what hidden apps do and after how long, what keeps them awake, and rules for single apps.
- **Menu:** a switch under Trigger > Toggle, and the panel found by searching.
- **Dock:** sleeping apps are dimmed with a small "zzz". Looking at one wakes it.
- **Commands:** `anarchy nap`, with everything the original's has.
- No default hotkey; one can be set like any other.

## Order

1. The helper: levels, waking, keeping awake, and never leaving anything frozen. Tried on test apps in a hidden desktop first.
2. Terminals and editors, messengers, away mode, smart mode and memory.
3. The panel, bar icon, Settings page and savings.
