# Windows & Workspaces

Anarchy is a tiling desktop: windows arrange themselves to fill the screen instead of overlapping, and you move between them, and between workspaces (virtual desktops), from the keyboard. Everything in Anarchy happens via the keyboard. _EVERYTHING!_

When the system first starts, you get an empty workspace with the top bar and the dock, and you can click an app in the dock or the Anarchy logo in the top bar. But the fast way is to hit `Super + Space` to reveal the Anarchy menu, and from here you can do just about everything.

![An empty workspace with the top bar above and the dock of pinned apps and the trash below](images/navigation-dock.webp)

But the Anarchy menu is not even intended to be the main way to operate the system most of the time. You can get faster than that! All the most important apps are bound directly to individual hotkeys. You start the terminal with `Super + Return` and a browser with `Super + Shift + Return`. Try doing one after the other, and you'll see the magic of Hyprland's tiling in action:

![A browser and a terminal tiled side by side](images/navigation-browser-terminal.webp)

You can then hit `Super + J` to stack them on top of each other instead of side by side:

![The browser stacked on top of the terminal](images/navigation-stacked.webp)

Hit `Super + J` again to return them to their side-by-side positions. Then try `Super + Shift + Arrow Right` while in the browser to swap the windows.

Now try `Super + Shift + T` to start the Activity Monitor. That will appear as a floating window, with a titlebar to drag it by and buttons to minimize, maximize, tile, and close it. Every floating window gets one, wherever it is. You can tile it using its tile button or `Super + T` (and hit that again to make it floating again, since a tiled window has no titlebar). Now press `Super + Shift + F` to open the file manager. You'll have a neat four-way setup:

![Four tiled windows: browser, terminal, activity monitor, and file manager](images/navigation-fourway-tiling.webp)

### Moving around

These are the hotkeys you'll use all day. The full list is in [hotkeys](10-hotkeys.md), and `Super + K` shows it on screen.

| Hotkey | Function |
| --- | --- |
| `Super + Arrow` | Move focus to the window in that direction. The cursor moves to the center of it, and at the edge of a screen, focus carries on to the monitor on that side |
| `Super + Shift + Arrow` | Swap the window with the one in that direction |
| `Super + 2` | Go to the second workspace |
| `Super + Shift + 2` | Move the focused window to the second workspace (`Super + Shift + 1` moves it back) |
| `Super + Shift + Alt + 2` | Move the focused window to the second workspace without switching to it |
| `Super + W` or `Super + Q` | Close the window |
| `Ctrl + Alt + Delete` | Close all windows |
| `Super + F` | Full screen |
| `Super + Alt + F` | Full width, keeping the top bar |
| `Super + Ctrl + F` | Full screen within the window (good for YouTube!) |

If you hold down `Super` and use the mouse to click on a window, you'll be able to rearrange where it sits. If you hold `Super` and use the right button on the mouse, you can freely resize the window.

### More than one monitor

With more than one monitor, every monitor has workspaces 1 through 10 of its own, and each monitor's top bar shows its own workspaces and the one it's showing.

- `Super + 2` goes to the second workspace of the monitor you're on.
- `Super + Tab` cycles through the workspaces on the monitor you're on.
- `Super + Shift + Ctrl + Arrows` moves the window you're on to the monitor in that direction, onto the workspace it's showing.
- `Super + Shift + Alt + Arrows` moves the workspace you're on over to the monitor in that direction, where it takes the same number if it's free.

A monitor keeps its workspaces when you unplug it: they join another screen's, numbered after the ones it already has, and go back under their old numbers when the monitor returns.

### Workspace layouts

Anarchy's default layout is called dwindle. It keeps all the windows you open on a single workspace visible at all times, even if it has to shrink them down.

![The dwindle layout with three windows sharing one workspace](images/navigation-dwindle-layout.webp)

But you can also choose to turn a workspace into the scrolling layout where windows are lined up side-by-side, beyond the visible edge of the display. Or you can make it floating, where windows overlap freely and you place them yourself.

![The scrolling layout with two full-height windows and a notice that the workspace layout is set to scrolling](images/navigation-scrolling-layout.webp)

The orbit layout keeps one large window in the center and puts the others around it. The second window opens on the left, the third on the right, the fourth below, and the fifth above, and any after that go around again.

![The orbit layout with a large file manager in the center and four terminals around it](images/navigation-orbit-layout.webp)

- `Super + J` swaps the window you're on with the one in the center. Press it again to swap them back.
- Drag the gap between two windows to resize them, or hold `Super` and drag with the right mouse button. Each workspace remembers its sizes. Double-click the gap to undo a resize.
- If you close the window in the center, the next one takes its place.

The grid layout gives every window the same share of the screen: four windows make two rows of two, and six make two rows of three. It's good for several terminals at once.

![The grid layout with four windows of the same size](images/navigation-grid-layout.webp)

In both, hold `Super` and drag a window onto another one to swap them.

Pressing `Super + L` shows every layout. Keep holding `Super` and go through them with `L`, the arrows or the mouse, and your windows take on each one as you pause on it. Let go of `Super` to keep it, press a layout's number or click it to choose it at once, or press `Esc` to go back to the one you had.

The top bar marks the workspace you're on with its layout: three tiles for tiling, a circle for floating, a square for scrolling, a star for orbit, four squares for grid, a compass for atlas, a drop of paint for canvas, and a spade for deck. Clicking that mark cycles the layout too, and so does the display key on laptops that have one.

The choice is per workspace, and it sticks. So you can keep workspace 1 on dwindle for browsing and workspace 2 on scrolling for code, and they'll come back that way after a restart.

A window that floats anyway (one you popped out with `Super + T`, or an app that always opens floating) keeps floating when the workspace goes back to tiling.

### The app launcher

`Super + Alt + Space`, the dock's apps button and _Apps_ in the Anarchy menu open the launcher. Type to narrow the apps down, move with the arrow keys, and press `Enter` to open one. Right-click an app to keep it in the dock or uninstall it, or drag it onto the dock.

![The app launcher as a compact grid, with the apps opened last in a row above the rest](images/navigation-apps-grid.webp)

It comes in five styles, which you pick under _Dock & Launcher > App Launcher_ in Settings or with `anarchy launcher style`:

| Style | What it is | From a terminal |
| --- | --- | --- |
| _Compact grid_ | A small grid that starts with the apps you opened last. This is the usual one | `anarchy launcher style compact` |
| _Large grid_ | A large grid of every app | `anarchy launcher style grid` |
| _List_ | One app to a line, like the Anarchy menu | `anarchy launcher style list` |
| _List with details_ | A list with the selected app beside it: its open windows, which a click goes to, and what else it can do | `anarchy launcher style details` |
| _Dock drawer_ | A grid that rises from the dock, with the apps sorted into work, media, games and system. `Tab` goes through them | `anarchy launcher style drawer` |

![The dock drawer style, rising from the dock with its categories beside the search](images/navigation-launcher-drawer.webp)

![The list with details, showing the windows Files has open and its actions](images/navigation-launcher-details.webp)

Each style can be changed further:

| Setting | What it does | From a terminal |
| --- | --- | --- |
| _Icon size_ | Sets how large the icons are, from 50 to 200 percent | `anarchy launcher icon-size 125` |
| _Apps in a row_ | Sets how many apps a grid has in a row, from 3 to 10 | `anarchy launcher columns 6` |
| _Recent apps first_ | Starts with the apps you opened last | `anarchy launcher recent off` |
| _Categories_ | Offers the categories in any style | `anarchy launcher categories on` |
| _Names under the icons_ | Shows the apps' names in a grid. Without them, the selected app's name stands in the search field | `anarchy launcher names off` |

`auto` leaves the columns, the recent apps and the categories to the style, and `anarchy launcher defaults` brings everything back.

### The default layout

New workspaces, and any you haven't given a layout of their own with `Super + L`, use the default layout. Pick it under _Appearance > Workspace Layout_: Tiling, Floating, Scrolling, Orbit, or Grid. `anarchy hyprland workspace layout default scrolling` sets it from a terminal.

Changing the default resets every workspace without windows to it, while one with windows on it keeps the layout it has, and so does one you gave a layout [in Settings](#your-own-workspaces). A window minimized to the dock still counts as a window on the workspace it left.

### Your own workspaces

_Windows > Workspaces_ in Settings sets how your workspaces look. Everything there is optional, and each has a command too:

| Setting | What it does | From a terminal |
| --- | --- | --- |
| _Workspaces that always show_ | Sets how many the bar shows, from 1 to 10. It starts at 5, and the rest appear while they're in use | `anarchy workspace count 3` |
| The layout of a workspace | Gives it a layout of its own, which stays when you change the default | `anarchy workspace layout 2 scrolling` |
| _Wallpaper_ | Gives it a picture of its own, in every theme. The other workspaces keep your usual wallpaper | `anarchy workspace wallpaper 4 ~/Pictures/forest.png` |

`default` in place of the layout or the picture takes it back. With several monitors, the settings of workspace 2 hold for the second workspace on each.

### Floating workspaces

A floating workspace works like a traditional desktop: windows overlap, and you move and size them yourself. Each window gets a titlebar in your theme's colors, with buttons to minimize, maximize, tile, and close.

![A floating workspace with overlapping windows, each with a titlebar and minimize, maximize, tile, and close buttons](images/navigation-floating-workspace.webp)

- Click a window to bring it forward.
- Resize it from any edge or corner.
- Double-click a titlebar to maximize the window while keeping the top bar in view, and again to get its old size back.
- `Super + M` minimizes the focused window too. A minimized window waits in the dock; click its app to bring it back.

Chromium-based browsers get the same titlebar, because Anarchy sets them to use the system title bar. A browser you've switched back to its own frame skips the titlebar and uses its own header instead; `Super + Alt + F` maximizes it, and `Super + M` minimizes it.

### The dock

Every workspace has a dock, with an apps button that opens [the app launcher](#the-app-launcher), your pinned apps, everything else that's running, and the trash. `Super + Alt + Space` and _Apps_ in the Anarchy menu open the launcher too. The dock stays out while a workspace is empty, and once the workspace has a window it hides until the pointer reaches its edge. A fullscreen window hides it altogether.

![The dock shown over two tiled windows, the file manager and Neovim, with a preview of the terminal's window above its icon](images/navigation-dock-windows.webp)

| Do this | To |
| --- | --- |
| Click an app | Open it, or bring its window forward. Click again to cycle through its windows |
| Point at an app | See its name, or its windows if it's running. Click one to go to it, or its cross to close it |
| Scroll on an app | Go through its windows |
| Middle-click an app | Open a new window |
| Drop files on an app | Open them with it |
| Right-click an app | Keep it in the dock, take it out, or quit it |
| Drag an icon along the dock | Move it. Dragging a running app in among the others keeps it there |
| Drag a pinned app off the dock | Take it out |
| Drag the apps button toward another edge of the screen | Move the dock there |
| Right-click the apps button | Change [the dock's settings](#the-docks-settings) |
| Click the trash | Open it in Files |
| Right-click the trash | Empty it, once you confirm |
| Drop files on the trash | Throw them away |
| Right-click an app on the grid, or press `Delete` | Uninstall it |

A few apps answer a click differently. Files only brings back a window from the workspace you're on and otherwise opens a new one. Terminal and Agent always start another window, though a minimized window comes back first.

A dot under an app means it has a window open, and a dash and a dot that it has several; they're faint when all of its windows are minimized. The app you're using stands in a box. A number on an icon counts the notifications the app has sent since you last used it.

#### The dock's settings

The apps button's menu, _Dock & Launcher_ in Settings, and commands in a terminal all change the same settings:

| Setting | What it does | In Settings | From a terminal |
| --- | --- | --- | --- |
| _Position_ | Picks the edge of the screen the dock sits on | _Position on screen_ | `anarchy dock position left` |
| _Layout_ | Sets [the default layout](#the-default-layout) | _Arrange new workspaces by_ | `anarchy hyprland workspace layout default scrolling` |
| _Visibility_ | Picks [when the dock is out](#when-the-dock-is-out) | _Show the dock_ | `anarchy dock visibility always` |
| _Background_ | Keeps the dock _Glassy_, _Opaque_ or _Clear_ always | _Dock background_ | `anarchy dock background glassy` |
| _Size_ | Sets how large the dock is, from 50 to 200 percent. A dock too long for the screen shrinks to fit | _Size_ | `anarchy dock size 125` |
| _Icon Spacing_ | Sets the gap between the icons, from 25 to 200 percent | _Icon spacing_ | `anarchy dock spacing 50` |
| _Padding_ | Sets how far the background of the dock reaches past the icons on every side, from 50 to 200 percent | _Padding_ | `anarchy dock padding 50` |
| _Magnification_ | Sets how large the icon under the pointer grows, from 100 (not at all) to 200 percent. It starts at 115 | _Magnification_ | `anarchy dock magnification 150` |
| _Show > Trash_ | Shows the trash | _Trash in the dock_ | `anarchy dock trash off` |
| _Show > Badges_ | Counts notifications on the icons | _Notification badges_ | `anarchy dock badges off` |
| _Show > Previews_ | Shows a running app's windows when you point at it, rather than its name | _Window previews_ | `anarchy dock previews off` |

_Restore default dock_ in Settings, or `anarchy dock defaults`, puts all of them and the pinned apps back.

Unless you set a background, the icons stand bare on an empty workspace, and on a glassy shelf that blurs whatever is behind them once the workspace has a window.

#### When the dock is out

| In the dock's menu | From a terminal | What the dock does |
| --- | --- | --- |
| _Always on_ | `always` | Stays out in space of its own, so windows stop short of it |
| _Floating_ | `floating` | Stays out over the windows, and hides only for a maximized one |
| _Smart hide_ | `smart` | Floats over the windows, but hides while the active one is in its place |
| _First app hides_ | `first-app` | Hides once the workspace has a window. This is the default |
| _Always hidden_ | `hidden` | Hides on every workspace |

A hidden dock comes out when the pointer reaches its edge of the screen.

To turn the dock off, pick _Appearance > Dock_ in the Anarchy menu or run `anarchy dock toggle`. Doing the same again brings it back the way it was.

### Grouping windows

A group is several windows sharing one tile, like tabs. You group windows using `Super + G`. Once you're in a group, every window you start while that's active will belong to the group. You can move between these grouped windows using `Super + Ctrl + Arrow Left/Right` or `Super + Alt + 1/2/3/4` to go directly to grouped windows in order.

You can move a window out of the grouping with `Super + Alt + G` or disassemble the entire group by hitting `Super + G` again. Finally, you can move windows outside the group into it with `Super + Alt + Arrows`.

### Popping windows

You can pop a window out of its workspace allocation with `Super + O`. That'll pin it as a floating window that follows you on whatever workspace you go to. Great for video players and the like.

![The activity monitor popped out and floating above two tiled windows](images/navigation-popped-window.webp)

### Scratchpad workspace

There's a special full-size scratchpad workspace that overlays whatever workspace you're currently on. You access what's on it using `Super + S`, and you place windows there using `Super + Alt + S`.

It works well for controls or a terminal you want to interact with quickly without leaving the current workspace.

### Quake console

Finally, there's a half-height Quake console that drops down over whatever workspace you're currently on. Toggle it with `Super + the key above Tab` (grave on US layouts), and place a window there using `Super + Shift + the key above Tab`.

The first time it opens, it starts your default [agent](32-ai.md), or asks you to pick one if you haven't chosen one yet. While the console holds a single window, it drops down as a centered panel rather than spanning the screen. Put a second app on it and it goes back to the full width, so the two have room to sit side by side.

To move a window off either the scratchpad or the console, send it directly to another workspace with something like `Super + Shift + 1`.

### It takes some getting used to!

It takes a little while to get used to navigating your desktop like this, but once you do, it'll be hard to go back to a traditional mouse-driven desktop experience!
