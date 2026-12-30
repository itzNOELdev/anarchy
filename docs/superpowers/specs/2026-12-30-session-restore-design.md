# Session restore

Log in, and the desktop is already as it was left: the same apps, on their workspaces, in their places. [`asmyshlyaev177/omarchy-last-session`](https://github.com/asmyshlyaev177/omarchy-last-session) (MIT, so its copyright notice comes along with any code taken) shows how apps can be reopened; how the desktop appears is Anarchy's own.

## The rule

**Nothing pops in.** The desktop is not shown until it is ready. Windows never open one after another in front of the user.

## At login

1. The startup cover, which already keeps the splash's logo up until the bar and wallpaper are ready, now waits for the apps too.
2. It shows a progress bar and one line: "Opening Visual Studio Code, 3 of 5". Both arrive only when there is something to wait for, so a login with nothing to open is as fast as today.
3. Behind it, each app opens and goes to its workspace, place and size. Nothing takes focus until the end, when the window used last gets it.
4. An app counts as ready once its windows have shown their first picture and are where they belong.
5. The cover fades as it does now.

- Progress follows apps that are really ready. It is never a made-up timer.
- **No timer ends the wait.** The bottom of the cover says "Space or Enter: Show the desktop now" for as long as it is up, and only those keys, or a click on that line, skip it. Other keys do nothing, so typing left over from the login does not skip by accident.
- When one app holds up the rest, the cover names it ("Still opening Steam") and the line to skip gets brighter.
- An app that closes or fails counts as done at once, so the wait only ever goes on for one that is really still opening.
- The 10 seconds after which today's cover gives up on the bar and wallpaper stays for those alone. It no longer applies once there are apps to wait for.
- An app that is late still goes to its own place, on its workspace, without taking focus. One that fails is named in one notification with a button to try again.
- Startup apps, both Settings' own and `~/.config/autostart`, load behind the same cover. One that is also in the session opens once.
- The lock screen, where used, stays above everything.

## While the PC is used

- It is saved when something changes, a moment after, and at once when logging out, before the windows are closed. Nothing polls.
- Saved for each window: the app and how to open it again, workspace and monitor, place and size, floating, pinned, fullscreen, group and tab order, and which was used last. For each workspace: its layout and what that layout needs.
- **One memory for every layout.** Canvas and Zones each keep a file of their own today (`canvas-memory.lua`, `zones-memory.lua`). Both are replaced by this, and Atlas, Scrolling, Deck, Duo, Dwindle and Master get the same.
- An app opened by hand later still goes back to where it was, as on Canvas and Zones today.
- The last few sessions are kept, so a bad save never loses a good one.
- Private windows are not saved, and command lines are kept in a file only the user can read.

## What comes back inside the windows

| App | What comes back |
| --- | --- |
| Browsers | Their own tabs; they are asked to quit properly at logout, so that they remember every window |
| Terminals | The shell in its folder, or the terminal program that was open |
| Editors | Their own windows and projects |
| AI agents | The conversation, where it can be identified |
| Documents | The file, where the app was opened with one |
| Everything else | The app, opened again |

Unsaved work does not come back, and nothing here pretends it does. An app that can't be reopened reliably is left out and listed in Settings. A command left running in a terminal, such as a deletion or an upload, is never run again.

## Choices

- Always, ask at login, or never.
- Rules for single apps: never reopen it, or open it without waiting for it.
- Save this session under a name, and open it later.

Ask shows on the cover, before anything opens.

## Where it is

- **Login:** the cover. The logo stays where the splash had it. Under it are the icons of the apps, lit as each is ready, then the progress bar, the app being opened and the count.
- **Settings:** a Startup page, which replaces Login Items under Apps: the last session, apps that always open, rules for single apps, and saved sessions.
- **Menu:** save what is open as a session, and open a saved one, under System.
- Nothing in the bar.
- App icons are the ones the dock shows: the icon set in use, in the theme's colors. The cover is up before the shell has read the set, so they are looked up ahead and saved with the session.

## Order

1. Saving, and Canvas and Zones moved onto it, with nothing visibly different.
2. Reopening apps into their places, started by hand in a hidden desktop.
3. The cover: progress, skipping, late and failed apps, and startup apps.
4. Settings, named sessions, and the apps that need special care.

Each step is tried in a hidden desktop and then an installed image before it reaches anyone's login, and a restore that fails twice in a row turns itself off for the next login, so it can never keep someone out of their desktop.

## Later

GTK and Qt already carry the Wayland session management protocol, which would let apps restore themselves properly. Hyprland does not have it. If it gains it, it replaces much of the guessing here.
