# Reynard Shell: Bar, Widgets, and Idle

Read this before changing the status bar layout, notifications, built-in
widgets, or idle/lock behavior. Writing a new plugin or widget, or the QML of
a cloned one, follows the reynard-make-plugin skill.

The bar, dock, notification daemon, settings panel, and assorted overlays all
run inside a single long-running Quickshell process (logged in the journal as
`reynard-shell`). The `reynard-shell` command is its IPC client.

```
~/.config/reynard/shell.json             # User overrides: bar, plugins, idle
~/.config/reynard/plugins/<plugin-id>/   # User-owned shell plugins
$REYNARD_PATH/config/reynard/shell.json  # Canonical defaults
```

The shell hot-reloads `shell.json` on save — no restart needed for layout
changes. `idle.screensaver` and `idle.lock` are seconds since user idle began.

**Commands:** `reynard restart shell`, `reynard refresh shell`

## Bar Layout

Use the `reynard bar` group to move and manage widgets:

```bash
reynard bar position [top|bottom|left|right]
reynard bar background [auto|glassy|opaque|none|cycle]
reynard bar move reynard.clock --section right
reynard bar put reynard.keyboard-layout --after reynard.clock   # Add a widget
reynard bar set reynard.clock format "dddd h:mm AP"             # A widget's own option (here a 12-hour clock)
reynard bar set reynard.menu attached true --json               # Open the menu at its button, not mid-screen
reynard bar get reynard.clock format
reynard bar reset                                               # Back to the built-in bar
reynard toggle bar [on|off]                                     # Hide or show it (on hides)
```

For layout edits beyond what the commands cover, edit the bar configuration
in `~/.config/reynard/shell.json`; it hot-reloads on save.

`bar.layout` has five sections, in the order they run along the bar: `left`,
`centerBegin`, `center`, `centerEnd`, and `right`, plus `tray`, drawn inside
the tray's drawer. `center` is a box in the middle of the bar whose widgets
are centered as one group; `centerBegin` and `centerEnd` hang off its two
edges. Put a widget beside the clock in `centerBegin` or `centerEnd`, not in
`center`, or the clock moves off center.

## Dock

The dock shows on every workspace. As it comes (`first-app`), it is out while the workspace is empty and hidden until the pointer reaches its edge once the workspace has a window; `always` keeps it out in space of its own that windows keep off, `floating` keeps it out over the windows, `smart` floats too but hides while the active window is where it stands, and `hidden` keeps it hidden. `off` turns it off. Its pinned apps are desktop ids (`dock.pinned` in `shell.json`):

```bash
reynard dock position [top|bottom|left|right]
reynard dock visibility [always|floating|smart|first-app|hidden|off]
reynard dock background [auto|glassy|opaque|none]
reynard dock size [50-200]            # how large the dock is, in percent
reynard dock magnification [100-200]  # how large the icon under the pointer grows, in percent
reynard dock trash|badges|previews [on|off]
reynard dock pin stash
reynard dock unpin stash
reynard refresh dock                 # back to the default settings and pinned apps
```

## Customizing Built-In Plugins and Widgets

To customize a built-in bar widget, never edit `$REYNARD_PATH/shell/plugins/`.
Clone it into the user plugin directory instead:

```bash
reynard plugin clone reynard.workspaces
# Edit ~/.config/reynard/plugins/<username>.workspaces/; saved changes reload automatically.
```

Cloning switches the bar to the cloned copy (e.g. `<username>.workspaces`),
which is yours to edit and survives updates. Follow the reynard-make-plugin
skill for the QML you write in it.

Saving a file anywhere under `~/.config/reynard/plugins/` reloads plugin code
automatically. If a change somehow fails to apply, force a reload with
`reynard-shell shell reloadPlugins`.

## Idle and Lock

Set `idle.screensaver` and `idle.lock` in `~/.config/reynard/shell.json`,
in seconds since user idle began. Example: "lock after ten minutes" means
setting `idle.lock` to `600`.
