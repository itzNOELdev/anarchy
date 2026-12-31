# Coming From Mac or Windows

If you've spent years on macOS or Windows, your fingers know a hundred things your brain has forgotten it ever learned. This chapter is the translation layer: where those instincts go in Reynard. The features themselves are covered in depth elsewhere. This is just the map.

### Super is the center of everything

All the muscle memory you've built around Cmd or the Windows key transfers to one key: Super. That's the Windows key (or Command key on an Apple keyboard) and it's the anchor for nearly every hotkey in Reynard.

Your Spotlight or Raycast or Start-menu reflex becomes `Super + Space`. That opens the Reynard menu, which launches apps, changes settings, installs software, captures the screen, and just about everything else. Start typing to filter. `Super + Alt + Space` shows every app on one grid, the way Launchpad does. See [windows & workspaces](08-navigation.md).

### No desktop icons, and the dock stays out of the way

There are no icons to arrange on the desktop. There is a dock, but it hides once a workspace has a window, until you push the pointer to its edge of the screen (the bottom one unless you move it). See [the dock](08-navigation.md#the-dock).

Apps start from a hotkey or from the menu: `Super + Return` for the terminal, `Super + Shift + Return` for the browser, and `Super + K` for a list of everything that's mapped.

The one persistent piece of UI is [the top bar](09-the-top-bar.md), which covers what the menu bar, system tray, and Notification Center did for you before. Nearly every widget on it does something on left, right, and middle click.

### Windows place themselves

The biggest mindset shift: you don't drag windows around or snap them to screen halves. Open a window and it takes the whole screen. Open a second and they split it. You never fish a window out from under another one, because windows don't overlap.

When you genuinely need a floating window, `Super + T` toggles the active one out of the tiling (and back). And if you'd rather have a desktop that works the way you're used to, with windows that snap to halves and corners, there are [floating workspaces](08-navigation.md#floating-workspaces). But give the tiling a real chance first. It's the heart of the whole thing. [Windows & workspaces](08-navigation.md) walks you through it.

Workspaces will feel familiar: they're macOS Spaces or Windows virtual desktops, except you'll actually use them, because `Super + 1/2/3/4` jumps straight to one and `Super + Shift + 1/2/3/4` sends the active window there. No animation delay, just instant jumps.

### Copy and paste just work

On the Mac you had Cmd + C everywhere. On Windows you had Ctrl + C everywhere, except the terminal, where it kills your program. Reynard gives you `Super + C`, `Super + X`, and `Super + V`, and they work everywhere, including the terminal. No separate reflex to learn for the shell.

Windows folks: your Win + V clipboard history lives on `Super + Ctrl + V`, and it holds images as well as text. See [clipboard](11-unified-clipboard-history.md).

### The translation table

| You reach for | In Reynard |
| ------------- | ---------- |
| Spotlight / Raycast / Start menu | `Super + Space`, the Reynard menu |
| AirDrop | LocalSend, via `Super + Ctrl + S` (once installed). See [desktop apps](20-guis.md#localsend) |
| Cmd + Shift + 4 / Win + Shift + S | `Super + Ctrl + Alt + C` or `Print Screen`. See [screenshots & recording](14-screenshots-recording.md) |
| Share screen in a call | Start it from the call, then pick a screen, window, or region. See [screen sharing](14-screenshots-recording.md#sharing-your-screen-in-a-call) |
| Printers & Scanners | _Print Settings_ in the app launcher (`Super + Alt + Space`). See [how do I add a printer?](51-faq.md#how-do-i-add-a-printer) |
| Notification Center | Notification history on `Super + Shift + Alt + ,` |
| Time Machine (for the system) | Atomic `bootc` deployments with instant rollback (`sudo bootc rollback`). See [updates](47-updates.md) |
| App Store / downloading an installer | _Install_ in the menu, or `reynard software install <id>`. See [installing and removing software](17-other-packages.md) |
| System Settings / Control Panel | _Settings_ (`den`) or _Setup_ in the menu, editing `~/.config/`. See [dotfiles](44-dotfiles.md) |
| Finder / File Explorer | Stash, on `Super + Shift + F`. See [desktop apps](20-guis.md#stash-files) |
| Safari / Edge | Helium on `Super + Shift + Return`; pick another under _Setup > Default Apps_. See [browsers](18-browsers.md) |
| Preview / Photos | Stash built-in previews (and Helium for PDFs). See [desktop apps](20-guis.md) |
| TextEdit / Notepad | Neovim, on `Super + Shift + N`; pick another under _Setup > Default Apps_ |

### Some things really are different

Configuration defaults ship read-only with the image under `/usr/share/reynard/`, while your personal tweaks live as plain text files under `~/.config/`. That means you always have a clean baseline to fall back on (`reynard config reset`) and can keep your overrides in git.

Updates come through one command, _Update > Reynard_ (`reynard update`), which stages the next OS image in the background via `bootc upgrade` alongside your user Flatpak, Mise, and Homebrew updates. See [updates](47-updates.md).

Extra software comes through `reynard software` (Flatpak, Mise, Homebrew, and upstream self-contained installers) instead of random system packages. See [installing and removing software](17-other-packages.md).

And when you close a window, the app actually quits. There's no macOS limbo where the program keeps running with no windows. `Super + W` (or `Super + Q`, if that's the finger memory you arrived with) means gone.

### Give it two weeks

The instincts transfer faster than you'd think. Skim the [hotkeys](10-hotkeys.md) chapter once, and whenever you blank on a binding, hit `Super + K`. It shows you all of them. That's the only hotkey you actually have to memorize.
