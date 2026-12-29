# Window Layouts

A layout decides where your windows go. Every workspace has its own, so one can tile your browser and terminal while the next keeps a video call in a corner. Anarchy starts with Tiling, and nothing you have open is lost by trying another.

## Choosing a layout

Press `Super + L` and keep `Super` held. All ten layouts appear, and your windows take on each one as you pause on it.

![The layouts to choose from, with Orbit highlighted and the windows behind already arranged that way](images/layout-chooser.webp)

- `L`, the arrows or the mouse go through them. Let go of `Super` to keep the one you're on.
- A number or a click chooses at once.
- `Esc` goes back to the layout you had.

The choice sticks to that workspace, also after a restart. These hotkeys, like all others, [can be changed](10-hotkeys.md).

## Which one suits you

The first column is the symbol the top bar shows for the workspace you're on. Clicking it goes to the next layout.

| Symbol | Layout | What it does | Good for |
| --- | --- | --- | --- |
| ![Tiling](images/layout-tiling.svg) | [Tiling](#tiling) | Splits the space so every window shows | Everyday use, with two to four windows |
| ![Floating](images/layout-floating.svg) | [Floating](#floating) | Windows overlap, and you place them | Anyone used to Windows or macOS |
| ![Scrolling](images/layout-scrolling.svg) | [Scrolling](#scrolling) | Windows stand in a line you scroll along, sideways or up and down | Many windows on a laptop, or a tall screen |
| ![Orbit](images/layout-orbit.svg) | [Orbit](#orbit) | One large window, the others around it | Writing or editing with notes and references at hand |
| ![Grid](images/layout-grid.svg) | [Grid](#grid) | Every window the same size | Watching several terminals, logs or cameras |
| ![Atlas](images/layout-atlas.svg) | [Atlas](#atlas) | Large tiles in every direction, without end | Big projects with a lot open |
| ![Canvas](images/layout-canvas.svg) | [Canvas](#canvas) | A desk without edges, where windows lie anywhere | Research, planning and design |
| ![Deck](images/layout-deck.svg) | [Deck](#deck) | One window in front, the others behind it like cards | Small screens, and one thing at a time |
| ![Duo](images/layout-duo.svg) | [Duo](#duo) | Your main window on one side, the rest as tabs on the other | Coding, studying, or writing next to a browser |
| ![Zones](images/layout-zones.svg) | [Zones](#zones) | Areas that stay where they are | Wide screens, streaming, and fixed routines |

In every layout, `Super + Arrow` goes to the window on that side, `Super + Shift + Arrow` moves the one you're on, and holding `Super` while you drag moves a window with the mouse.

## Tiling

The first window fills the screen, the second takes half of it, and each one after that splits the space again. Everything stays in view, though each window gets smaller as you open more.

![Tiling: an editor on the left, with the file manager above a terminal on the right](images/layout-tiling.webp)

Choosing Tiling asks how it should arrange them. What you see above is _Dwindle_. _Master_ keeps one large window, with all the others stacked beside it. A window you open becomes the large one.

![Tiling set to Master: a large editor on the left, with three smaller windows stacked on the right](images/layout-tiling-master.webp)

`Super + J` turns a split in Dwindle from side by side to one above the other. In Master it makes the window you're on the large one, and pressed again it swaps the two back.

_Windows_ in Settings also has the side the large window is on, and whether a new window takes its place or joins the others.

Workspaces you haven't chosen for follow _Arrange tiled windows_ under _Windows_ in Settings, or `anarchy hyprland workspace tiling --default master`. In configuration files and commands the layout itself is called `dwindle`, whichever of the two it uses.

## Floating

Windows overlap, with a titlebar to drag them by and buttons to minimize, maximize and close. Drag one to an edge of the screen and it snaps to that half. [Floating workspaces](08-navigation.md#floating-workspaces) has the details.

## Scrolling

Each window keeps a comfortable size, and new ones open next to it, past the edge of the screen. The view follows the window you go to.

Choosing Scrolling asks which way it goes:

- _Sideways_ stands windows side by side. Each has the full height of the screen, which suits code and pages.
- _Up and Down_ stands them one above the other. Each has the full width, which suits wide tables, timelines and screens turned upright.

![Scrolling: two windows in full, and the edge of a third at the side of the screen](images/layout-scrolling.webp)

![Scrolling up and down: an editor above, with a calendar below it, both as wide as the screen](images/layout-scrolling-down.webp)

`Super + J` turns the workspace you're on the other way. Workspaces you haven't turned follow _Scroll through windows_ under _Windows_ in Settings, or `anarchy hyprland workspace scrolling --default down`.

## Orbit

One large window sits in the middle. The second opens on its left, the third on its right, the fourth below and the fifth above, and any after that go around again.

![Orbit: an editor in the middle, with four windows around it](images/layout-orbit.webp)

- `Super + J` swaps the window you're on with the one in the middle. Press it again to swap them back.
- Drag the gap between two windows to resize them, and double-click it to undo that. Each workspace remembers its sizes.
- If you close the window in the middle, the next one takes its place.

## Grid

Four windows make two rows of two, and six make two rows of three. Drag a window onto another with `Super` held to swap them.

![Grid: four windows of the same size](images/layout-grid.webp)

## Atlas

Atlas is a map of large tiles, and your screen looks at one of them. Each window is nearly as big as the screen, with the edges of its neighbors showing, so opening another never makes one smaller.

![Atlas zoomed out to show five windows in two rows](images/layout-atlas.webp)

- `Super + Arrow` travels to the window on that side.
- `Super + Shift + Arrow` moves the window. If another is in the way, they trade places.
- `Super + Z` zooms out to show every window. Pick one with the arrows and `Enter`, or click it. `Esc` goes back.

Atlas remembers your arrangement when you log out. Open the same apps again and each goes back to its place, with the size it had.

## Canvas

Canvas is a desk that goes on in every direction. Windows float at whatever size you give them, and you move over the desk to reach them. It suits work you like to spread out: sources on the left, a draft in the middle, pictures on the right.

![Canvas zoomed out to show five windows spread over the desk](images/layout-canvas.webp)

`Super + Z` and `Super + Arrow` work as in Atlas, and a new window opens where it covers nothing.

Canvas remembers where your windows were when you log out. Open the same apps again and each goes back to its place on the desk.

### Moving around by touchpad

In Atlas and Canvas the touchpad moves the view, so the usual [swipes](35-keyboard-mouse-trackpad.md) wait until you're on another layout.

| Do this | To |
| --- | --- |
| Swipe with three fingers | Move the view. A flick carries on |
| Pinch with three fingers | Zoom in or out. You can keep using your windows while zoomed out |
| Swipe with four fingers | Go to the next window that way |
| Hold `Super` and scroll with two fingers | Move the view |
| Hold `Super + Ctrl` and scroll | Zoom, with a mouse wheel too |

## Deck

One window has nearly the whole screen, and the others wait behind it with only a bar showing. Each bar carries its app's name. Past three, the last bar counts the rest.

![Deck: an editor in front, with the bars of three windows above it and a count of one more](images/layout-deck.webp)

Click a bar to bring that window to the front, or go through them with `Super + Arrow` or a four-finger swipe.

Three cards show behind the front one. For fewer, change _Cards that show behind the front one_ under _Windows_ in Settings, or run `anarchy hyprland workspace deck 1`.

## Duo

Your first window stays on one side. Every other window opens on the other side as a tab, so your main window never moves or shrinks.

![Duo: an editor on the left, and the file manager on the right with tabs for three more windows](images/layout-duo.webp)

- `Super + Arrow` crosses between the sides and goes through the tabs.
- `Super + J` makes the window you're on the main one.
- Drag the line between the sides to resize them.

To have the main window on the other side, change _Main window in Duo_ under _Windows_ in Settings, or run `anarchy hyprland workspace duo right`.

## Zones

Zones divides the screen into areas that never move. A new window takes the first empty area, and closing a window leaves its area free instead of rearranging the rest.

![Zones with the Studio areas: an editor with two more tabs, the file manager beside it, and a terminal below](images/layout-zones.webp)

Choosing Zones asks which areas you want. Each screen keeps its own.

| Areas | How they're divided | Good for |
| --- | --- | --- |
| _Studio_ | A large area, a narrow one beside it, and a wide one below | An editor, its preview and a terminal |
| _Theater_ | One wide area over three small ones | A video or stream, with chat and notes |
| _Weave_ | Two large areas and two small ones | Two jobs side by side |
| _Corner_ | The whole screen, with a small area in the corner | Working with a call or music in view |
| _Bento_ | Five areas of different sizes | A dashboard |

Drag a window with `Super` held, and the area it will land in lights up. Near the line between two areas it takes both. Dropping it on a taken area trades the two windows.

When every area is taken, a new window shares one as a tab. To have it float on top instead, change _When every area is taken_ under _Windows_ in Settings, or run `anarchy hyprland workspace zones --when-full float`.

Zones remembers which area each window was in when you log out. Open the same apps again and each goes back to its own.

### Making your own areas

Choose _Make Your Own_ after picking Zones, or in _Windows_ in Settings.

![The editor for areas, with three numbered areas and a small panel to name and save them](images/layout-zones-editor.webp)

1. Click an area to split it, or hold `Shift` to split it the other way.
2. Drag the lines between areas until the sizes are right. The cross on an area removes it, and `Ctrl + Z` takes back a step.
3. _Add a Small Window_ puts an area on top of the others, like the one in Corner.
4. Give your areas a name and save them. They're then listed with the ready-made ones.

## Switching windows with Alt + Tab

A quick `Alt + Tab` goes back to the last window you used, in any layout. Keep `Alt` held and your windows spread out over the screen, so you can pick one by sight.

![Five windows spread over the screen, with the next one highlighted](images/switcher.webp)

| With `Alt` held | What it does |
| --- | --- |
| `Tab` or `Shift + Tab` | Goes to the next window, or the one before |
| Arrows, `1` to `9` or the mouse | Goes straight to a window |
| `Q`, `W`, `Delete` or a middle click | Closes a window, and you keep choosing |
| `A` | Shows the windows of every workspace, or only this one |
| Letting go of `Alt` | Goes to the highlighted window |
| `Esc` | Stays where you were |

## The default layout

New workspaces, and any you haven't given a layout with `Super + L`, use the default one. Pick it under _Appearance > Workspace Layout_ in the Anarchy menu, or under _Windows_ in Settings. `anarchy hyprland workspace layout default scrolling` sets it from a terminal.

Changing the default resets every workspace without windows to it. One with windows on it keeps the layout it has, and so does one you gave a layout [in Settings](08-navigation.md#your-own-workspaces). A window minimized to the dock still counts as a window on the workspace it left.

A window that floats anyway (one you popped out with `Super + T`, or an app that always opens floating) stays floating whichever layout you choose.
