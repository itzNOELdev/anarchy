# Monitors

Almost everything about your screens is set in one place: the display panel in the top bar, which you open by clicking the display icon or pressing `Super + Ctrl + D`. It sets each monitor's scale, brightness, resolution, refresh rate, rotation, and position, plus the text size for the whole desktop. This chapter covers the panel, the hotkeys that go with it, and the config file for the few things the panel doesn't reach.

![The display panel with a text size slider, scale buttons, and a layout of two monitors](images/monitors-display-panel.webp)

### Scaling

Scale is how big everything is drawn. A monitor starts at the scale that suits its resolution, its size and how far away you sit from that kind of screen, so a laptop, a desk monitor and a TV each get their own. If you'd like it bigger or smaller:

- Pick a scale in the display panel (`Super + Ctrl + D`), in Hob or in Settings, which all offer the same ones, or
- Step through them with `Super + /` to go higher and `Super + Alt + /` to go lower.

The change applies only to the monitor you're focused on, so a laptop screen and an external display can each have their own scale.

The buttons run from 1x to 4x, and the one marked _Recommended_ is where the monitor started. Not every screen can show every scale sharply: its resolution has to divide evenly, which is why one screen offers 1.5x and another 1.33x, and a 1366x768 laptop only 1x and 2x.

_Custom_ takes anything from 0.25x to 15x that your screen can show. Type it as `1.4`, `1.4x` or `140%`, or step with `-` and `+`, and press _Apply_. If your screen can't show that one, it says why and offers the nearest two.

Some scales leave too little room to work in, or make everything tiny. Those ask first, and then go back by themselves after 15 seconds unless you choose _Keep it_, so you can't get stuck on a screen you can't read.

From a terminal:

```
reynard hyprland monitor scaling 1.5
reynard hyprland monitor scaling --monitor DP-1 125%
```

Your choices in the panel are saved per physical monitor in `~/.local/state/reynard/monitors/settings`, so they persist past a reboot and follow the monitor to whichever port or dock it's plugged into next.

#### When some apps come out oversized

GTK and X11 apps are the exception to per-monitor scaling. They share one scale for all screens, set by an environment variable called `GDK_SCALE`, and they start out drawn for a 2x display until you choose a scale in the display panel. So on a 1080p or 1440p display they can come out oversized.

The fix is to pick 1x for that monitor in the panel, then quit and reopen the oversized apps, since the change only reaches applications started after it. (You can close all windows at once with `Ctrl + Alt + Del`!)

Once you've chosen a scale, `GDK_SCALE` follows the monitor with the lowest scale, so with two different screens, these apps come out a little small on the denser one rather than oversized on the other.

### Making text bigger or smaller

Monitor scaling changes the size of everything. If all you want is bigger or smaller _text_, use the text size slider in the display panel, or the command behind it:

```
reynard display text size 14
```

That takes a pixel size between 9 and 20, and moves the Reynard shell, GTK applications, and your terminal together, so the whole desktop stays in proportion. Run it without an argument to see where you're at, and `reynard display text size reset` to go back to the default. Foot is the one straggler: it has no way to reload its config, so running terminals keep their old size until you open a new one.

### Controlling brightness

Monitor brightness is controlled by the dedicated function keys for brightness up/down. Hold `Shift` while pressing them to go to maximum or minimum brightness. The keys control the display you're focused on, so external monitors are adjusted the same way as the laptop screen, either through a kernel backlight the monitor exposes or over DDC/CI (the standard for controlling a monitor over its cable).

### Extending and mirroring laptop displays

When you connect an external screen to your laptop, the display is automatically extended. You can change that to mirroring instead with _Extend_ | _Mirror_ in the display panel, _Trigger > Hardware_ in the Reynard menu, or `Super + Ctrl + Alt + Delete`. This is especially helpful if that external screen is a projector, and you want to show something while working.

When you're extending, closing the lid on the laptop automatically turns off the internal screen, and opening the lid turns it back on. You can also control this manually using _Trigger > Hardware_ in the Reynard menu or `Super + Ctrl + Delete`.

What closing the lid does depends on power and screens:

| Situation | Closing the lid |
| --- | --- |
| Plugged in, external screen attached | The laptop stays awake, even if the external screen briefly disconnects |
| Plugged in, no external screen | The laptop locks, but doesn't sleep |
| On battery | The laptop suspends as usual |

### Turning a screen off, or showing another's picture on it

Both are in Settings, under Displays, and apply to that monitor wherever you plug it in:

```bash
reynard display off DP-1
reynard display on DP-1
reynard display mirror HDMI-A-1 DP-1
reynard display mirror HDMI-A-1 none
```

The last screen showing something can't be turned off. If you turned one off and then unplug the other, it comes back on by itself, and goes off again when the other returns.

### HDR, color and adaptive sync

Hob has a page for HDR, under Display, on monitors that can do it. Settings has the same under Displays and then Advanced, along with 10-bit color, the color mode and adaptive sync. What you choose is saved for that monitor. From the command line:

```bash
reynard display                                # every monitor and what was chosen for it
reynard display set DP-1 hdr=on
reynard display set DP-1 hdr=auto              # only for full-screen HDR games and video
reynard display set DP-1 white=200 curve=srgb  # how regular content looks while in HDR
reynard display set DP-1 sync=fullscreen depth=10
reynard display set DP-1 sync=default          # take a choice back
reynard display forget DP-1                    # start afresh
```

### Arranging multiple screens

The display panel draws your screens where they sit: drag one against the side of another to move it there, and the arrangement is saved with each monitor's other settings.

For anything the panel and Settings don't cover, such as a mode they don't offer, add `hl.monitor` entries to `~/.config/hypr/monitors.lua`. The file ships with commented examples, and [the Hyprland monitor documentation](https://wiki.hypr.land/Configuring/Basics/Monitors/) has the rest. You can also check out [Hyprmon](https://github.com/erans/hyprmon/), if you'd like a TUI to help you with the positioning of multiple screens.

Reynard never edits `monitors.lua`. What a rule there sets for a monitor it names wins over the panel and Settings, and Settings tells you which choices that is, with a button to open the file. A rule for every monitor only decides where nothing was chosen. If you'd rather set your monitors entirely in that file, add `reynard_monitor_panel_settings = false` to it, and changes made in the panel will last only until Hyprland reloads.

### Moving between screens

The arrow keys work across monitors that share an edge in your layout. Screens that only touch at a corner, or that have a gap between them, aren't neighbors, so use `Ctrl + Alt + Tab` to get between them.

| Hotkey | Across monitors |
| --- | --- |
| `Super + Arrow` | Moves focus to the monitor on that side once there's no window left in that direction |
| `Super + Shift + Arrow` | Swaps with a window on the monitor on that side |
| `Super + Alt + Arrow` | Moves the window into a group on the monitor on that side |
| `Super + Shift + Ctrl + Arrow` | Moves the window to the monitor on that side, onto the workspace it's showing |
| `Super + Shift + Alt + Arrow` | Moves the workspace to the monitor on that side, keeping its number if it's free |
| `Ctrl + Alt + Tab` / `Ctrl + Alt + Shift + Tab` | Moves focus to the next or previous monitor, whatever the layout |
| `Super + 1-0`, `Super + Tab`, `Super + Scroll Wheel` | Stay on the monitor you're on |

### Workspaces on each monitor

Every monitor has workspaces 1 through 10 of its own, so `Super + 1` always means the first workspace of the monitor you're on. With two or more monitors, you can change that in Settings, under Displays and then Workspaces, or with a command:

| Choice | What you get | Command |
| --- | --- | --- |
| _1 to 10 on each_ | Every monitor has its own 1 through 10. This is how it starts out | `reynard workspace displays own` |
| _Counted across displays_ | The same, but the numbers you see go on from one monitor to the next: 1 to 10 on your main one, 11 to 20 on the next. `Super + 2` still means the second workspace of the monitor you're on, and `reynard workspace go 12` goes to any of them | `reynard workspace displays counted` |
| _One set for all_ | There is a single 1 through 10. `Super + 3` takes you to workspace 3 wherever it is, and a new one opens on the monitor you're on | `reynard workspace displays shared` |

With one set for all, you can also tie a number to a monitor, so that it always opens there: pick the numbers in the same place in Settings, or run `reynard workspace tie 6 DP-1`. `reynard workspace tie 6 none` lets go of it again.

Your windows stay open when you switch. If two monitors both have a workspace 3 and you go to one set for all, one of them moves to the next free number.

You only need the rest of this section if you write Hyprland [workspace rules](https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/) or window rules for a specific monitor. Behind the scenes, Hyprland still numbers workspaces across all monitors. As you log in, your laptop screen (or first monitor) gets 1–10, the next monitor 11–20, and so on, so with one monitor they're always 1–10. Use those numbers in your rules: workspace 12 is the second workspace of your second monitor. A monitor you plug in later gets the next ten that are free, and one that stays plugged in never changes. `~/.local/state/reynard/monitors/workspaces` lists which ten each monitor has.

### Apple displays

If you're using an Apple display, the regular keyboard brightness keys also work automatically when you're focused on it. This is done through the kernel backlight when the display exposes one, and through the `asdcontrol` command otherwise.

On Intel machines, connect to Apple displays using a regular Thunderbolt cable. On other machines without Thunderbolt, you'll typically have to use a [DP + USB-A -> USB-C cable](https://www.amazon.com/dp/B0BNX7MS6N) to make it work. That cable is also what gets the speakers and webcam of a Studio Display working reliably.

If you're using an Apple 6K XDR display, you may see a phantom screen in your `hyprctl monitors` listing. You can turn this off with something like `reynard display off DP-2`.

### Which monitor to buy

Reynard is at its best on a 2x-capable retina-class display. This is what you need to get those nice, crisp programmer fonts, and it's what almost all new premium laptops with high-resolution screens are optimized for. On the desktop, that means a 27" 5K [Apple Studio Display](https://www.apple.com/studio-display/)/[ProArt PA27JCV](https://www.asus.com/us/displays-desktops/monitors/proart/proart-display-5k-pa27jcv/)/[Samsung S9](https://www.samsung.com/us/computing/monitors/5k/27-viewfinity-s9-5k-monitor-with-thunderbolt-4-matte-display-and-smart-features-ls27c900panxza/)/[Kuycon G27P](https://kuycon.us/monitors/G27P/) or a 32" 6K [Apple XDR](https://www.apple.com/pro-display-xdr/)/[ProArt PA32QCV](https://www.asus.com/displays-desktops/monitors/proart/proart-display-6k-pa32qcv/)/[Kuycon G32P](https://kuycon.us/monitors/G32P/).
