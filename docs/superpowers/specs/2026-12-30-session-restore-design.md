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
- Saved for each window: the app, its folder and the files it has open, workspace and monitor, place and size, floating, pinned, fullscreen, group and tab order, and which was used last. For each workspace: its layout and what that layout needs.
- **One memory for every layout**, `default/hypr/session.lua`. Atlas, Canvas and Zones are on it. Scrolling, Deck, Duo, Dwindle and Master get the same as reopening needs it.
- An app opened by hand later still goes back to where it was, as on Canvas and Zones today.
- The last few sessions are kept, so a bad save never loses a good one.
- Private windows are not saved. Neither is any command: only the program's name and, for a web app, its address without what follows a `?` or `#`. Of a title only a fingerprint is kept, and three digits for each of its words, which thousands of words share: enough to tell windows apart when a page's title is a little different the next time.
- What runs in terminals is looked up a few seconds after windows change, at most once a minute and at low priority, so a crash or a power cut loses little of it. Nothing stays running for it.

## What comes back inside the windows

| App | What comes back |
| --- | --- |
| Browsers | Their own tabs; they are asked to quit properly at logout, so that they remember every window |
| Terminals | The shell in its folder, or the terminal program that was open. Kitty has its tabs and splits back, and Ghostty its tabs, with a split as a tab of its own |
| Editors | Their own windows and projects |
| AI agents | The conversation, where it can be identified, with the account it was had with. Pi says which it has open through Anarchy's add-on for it, so several in one folder each get their own. Of the others, where more than one could have written it, a new one |
| Documents | The file, where the app was opened with one |
| Everything else | The app, opened again |

Unsaved work does not come back, and nothing here pretends it does. An app that can't be reopened reliably is left out and listed in Settings. A command left running in a terminal, such as a deletion or an upload, is not run again unless the user turned that on.

Two browser profiles open at once come back as one: a browser after Chromium has only the profile it starts with back, and the other would take a change to the user's own settings.

## Apps, not commands

- An app is started from its launcher entry. Nothing typed, scripted or bound to a key is run again, as nothing says whether it is safe to do twice, unless the user turned on what the next section describes.
- What Anarchy knows is in `default/anarchy/session-extras.json`: terminal programs, browsers, editors and agents. A user adds to it in `~/.config/anarchy/session-extras.json`. An app that isn't in it still opens.
- A terminal is any app whose entry says it is one.
- A terminal program that isn't known, and an app without an entry, are listed in Settings with a switch, and stay closed until it is on. Only the program opens, without what it was told.
- **An extra never keeps its app from opening.** Tabs, a conversation, a folder or a file that fails is left out, and an app that can't start with them is started once more without.
- A browser's settings are changed only while it is certain to be closed and the file looks as it always has: one word after a crash for those after Chromium, one line for those after Firefox. Otherwise it opens without its windows.
- One session opens at a time. Another is turned away with a notification until the first has.
- A window from a monitor that isn't there goes to one that is, in the same proportions.

## Running commands again

Off until the user turns it on, in Settings or with `anarchy session commands on`. Settings first says what can go wrong, with examples: a clean-up script deletes files made since, a sync overwrites the backup again, an import puts old data over new, a publish goes out twice.

- What is still running in a terminal is written down whole, with the folder it was typed in, and started again there. So is what an app was started with, if the command is the app's own.
- A command is written down only while this is on. Turning it off erases every one that was kept, in saved sessions too.
- Left out even then: anything run as root, commands known to delete or end things (`once` in `session-extras.json`, which users can add to), anything that looks like it has a password or a key in it, and commands joined by a pipe or sent to a file, of which only a part can be seen. What a script does can't be known, and Settings says so.
- **Daredevil** (`anarchy session commands daredevil`) is a third choice that leaves none of those out, for who wants that and was told what it means. What deletes, runs as root or has a password in it is kept as it was typed, and a pipe or a file is put back together from what the processes have open, or left out if any part of it can't be seen. What runs as root asks for the password again as `sudo` always does. These are kept apart from the others, so choosing less erases them alone, and no other choice can run them.
- What ends the session is never run again, by anyone, as it would end every session after it. A script can do so too, so a daredevil's commands stay out of the next login when a session ended within two minutes of its own.
- A rule that something never reopens still holds, and every terminal program that isn't known can be turned off by itself.
- An agent gets its conversation, never the prompt it was started with.
- An app that can't start with what it was told is started once more without. A command that fails leaves the terminal open in its folder.

## Choices

- What is kept: automatically, only what the user saves, or nothing. Without automatic saving, what is open is written down only while the session lasts, as layouts need it when the config is loaded again. It is erased at logout, or at the next login after a crash, and earlier sessions are erased as this is chosen. Sessions the user saved always stay, and the newest is the one that opens at login.
- What opens at login: always, ask first, offer it later, or never. Offering starts with an empty desktop and a notification that opens everything.
- Rules for single apps: never reopen it, or open it without waiting for it. One that never reopens isn't kept either, nor is a terminal program with that rule.
- Save this session under a name, and open it later, or pick it for every login.
- Start fresh next time: one login that opens nothing, from Settings or with Logout and Start Fresh in the menu.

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

## Picking, reopening and switching

- **Pick what comes back.** When it asks at login, a click on an app's icon, or the arrow keys and Space, leaves that app out for this time. It is dimmed, and stays in the saved session.
- **Reopen what was just closed.** `anarchy-session reopen`, on `Super + Alt + W` by default, opens the last closed window where it was, and the windows around it go back to how they stood then. The last ten are kept, in memory only, until logout. Dialogs and private apps are not among them.
- **One workspace.** `anarchy-session save --workspace [name]` saves the one in use. It opens on an empty workspace, in its own layout, beside what is open.
- **Switch sessions.** `anarchy-session switch <name>` saves what is open, closes it, and opens the other session once everything has closed. If an app stays open, to ask about unsaved work for one, nothing opens, and a notification offers to open it anyway.
- **Sessions that keep up.** `anarchy-session follow <name> on` lets a named session follow what is open while it is in use. An empty desktop never replaces it.

## Later

GTK and Qt already carry the Wayland session management protocol, which would let apps restore themselves properly. Hyprland does not have it. If it gains it, it replaces much of the guessing here.
