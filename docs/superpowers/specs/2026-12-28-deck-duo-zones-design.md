# Deck, Duo and Zones: the last three layouts

Approved 2026-12-28 from animated mockups. They bring Anarchy to ten layouts, which is the limit: Tiling, Floating, Scrolling, Orbit, Grid, Atlas, Canvas, Deck, Duo and Zones. Existing layouts and hotkeys stay as they are. No plugin is needed.

## Deck: one window at a time

- One window is in front. Up to three older ones leave a thin edge above it, each with its app's name; past three, the last edge carries a count. A single window has the whole screen and no edges.
- Clicking an edge brings that window to the front. `Super + arrows` and a four-finger swipe flip through them.
- Setting: how many edges show, 0 to 3. The default is 3, taking about 40 pixels in all.

## Duo: two windows at a time

- The main window is on one side; every other window is a tab on the other. One window has the whole screen, and two sit side by side without tabs. Opening more never makes any of them smaller.
- `Super + arrows` cross between the sides and go through the tabs. `Super + Shift + arrows` trade a tab with the main window, or move it among the tabs.
- Settings: which side the main window is on. The line between the sides is dragged, and remembered per workspace as Orbit's are.

## Zones: your own areas

- A set is a list of areas. New windows take the first empty one, in order. When all are taken, a new window shares the area in use, as tabs.
- Moving a window into a taken area trades the two. Dragging lights up the area underneath, and near a border between two it takes both.
- Each monitor has its own set. On an upright monitor a ready-made set lies on its side.
- Settings: whether a window with no empty area shares one or floats.

The ready-made sets are shapes none of the other layouts gives:

| Set | Areas (x, y, width, height, as shares) | For |
| --- | --- | --- |
| Studio | 0,0,.7,.68 · .7,0,.3,.68 · 0,.68,1,.32 | Editor, preview, and a terminal or timeline |
| Theater | 0,0,1,.68 · three of a third under it | Something to watch, with chat, notes and a browser |
| Weave | 0,0,.66,.5 · .66,0,.34,.5 · .34,.5,.66,.5 · 0,.5,.34,.5 | Two jobs, each with its helper |
| Corner | the whole screen · .7,.65,.285,.32 on top | Working full screen with a call or music in the corner |
| Bento | 0,0,.5,.6 · .75,0,.25,1 · 0,.6,.75,.4 · .5,0,.25,.3 · .5,.3,.25,.3 | A dashboard |

**The editor** starts from one area or a copy of a set. A click splits an area, a line is dragged to change sizes, and an area can be removed. It is saved under a name. Sets are picked in the menu.

## The picker

Ten layouts are too many to step through. `Super + L` still steps, and while it is held a small picker shows every layout's shape, where a number or an arrow chooses. Exact behaviour is shown to the user before it is built.

## What was found out first

Tried in a nested Hyprland 0.57.2 on 2026-12-28:

- Tiled windows may overlap. `hl.dsp.window.alter_zorder` orders them, the order is both how they are drawn and what a click reaches, and an edge that shows can be clicked.
- The window in use is drawn over every other tiled one. That suits Deck, but in Corner the big window would cover the small one, so the small one floats.

## Steps

The user tries each step before the next begins. Nothing is pushed until they say so.

1. **Deck**, with its edges and names.
2. **Duo**, with tabs that Zones uses too.
3. **The picker.**
4. **Zones with the ready-made sets**, dragging included.
5. **The editor.**
6. **Finish.** Settings, menu, manual, and the bar's shapes.
