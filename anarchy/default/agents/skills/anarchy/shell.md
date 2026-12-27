# Anarchy Shell: Bar, Widgets, and Idle

Read this before changing the status bar layout, notifications, built-in
widgets, or idle/lock behavior. Writing a new plugin or widget, or the QML of
a cloned one, follows the anarchy-make-plugin skill.

The bar, dock, notification daemon, settings panel, and assorted overlays all
run inside a single long-running Quickshell process (logged in the journal as
`anarchy-shell`). The `anarchy-shell` command is its IPC client.

```
~/.config/anarchy/shell.json             # User overrides: bar, plugins, idle
~/.config/anarchy/plugins/<plugin-id>/   # User-owned shell plugins
$ANARCHY_PATH/config/anarchy/shell.json  # Canonical defaults
```

The shell hot-reloads `shell.json` on save — no restart needed for layout
changes. `idle.screensaver` and `idle.lock` are seconds since user idle began.

**Commands:** `anarchy restart shell`, `anarchy refresh shell`

## Bar Layout

Use the `anarchy bar` group to move and manage widgets:

```bash
anarchy bar position [top|bottom|left|right]
anarchy bar background [auto|glassy|opaque|none|cycle]
anarchy bar move anarchy.clock --section right
anarchy bar put anarchy.keyboard-layout --after anarchy.clock   # Add a widget
anarchy bar set anarchy.clock format "dddd h:mm AP"             # A widget's own option (here a 12-hour clock)
anarchy bar get anarchy.clock format
anarchy bar reset                                               # Back to the built-in bar
anarchy toggle bar [on|off]                                     # Hide or show it (on hides)
```

For layout edits beyond what the commands cover, edit the bar configuration
in `~/.config/anarchy/shell.json`; it hot-reloads on save.

`bar.layout` has five sections, in the order they run along the bar: `left`,
`centerBegin`, `center`, `centerEnd`, and `right`, plus `tray`, drawn inside
the tray's drawer. `center` is a box in the middle of the bar whose widgets
are centered as one group; `centerBegin` and `centerEnd` hang off its two
edges. Put a widget beside the clock in `centerBegin` or `centerEnd`, not in
`center`, or the clock moves off center.

## Dock

The dock shows on every workspace. As it comes (`first-app`), it is out while the workspace is empty and hidden until the pointer reaches its edge once the workspace has a window; `always` keeps it out in space of its own that windows keep off, `floating` keeps it out over the windows, `smart` floats too but hides while the active window is where it stands, and `hidden` keeps it hidden. `off` turns it off. Its pinned apps are desktop ids (`dock.pinned` in `shell.json`):

```bash
anarchy dock position [top|bottom|left|right]
anarchy dock visibility [always|floating|smart|first-app|hidden|off]
anarchy dock background [auto|glassy|opaque|none]
anarchy dock size [50-200]            # how large the dock is, in percent
anarchy dock magnification [100-200]  # how large the icon under the pointer grows, in percent
anarchy dock trash|badges|previews [on|off]
anarchy dock pin stash
anarchy dock unpin stash
anarchy refresh dock                 # back to the default settings and pinned apps
```

## Customizing Built-In Plugins and Widgets

To customize a built-in bar widget, never edit `$ANARCHY_PATH/shell/plugins/`.
Clone it into the user plugin directory instead:

```bash
anarchy plugin clone anarchy.workspaces
# Edit ~/.config/anarchy/plugins/<username>.workspaces/; saved changes reload automatically.
```

Cloning switches the bar to the cloned copy (e.g. `<username>.workspaces`),
which is yours to edit and survives updates. Follow the anarchy-make-plugin
skill for the QML you write in it.

Saving a file anywhere under `~/.config/anarchy/plugins/` reloads plugin code
automatically. If a change somehow fails to apply, force a reload with
`anarchy-shell shell reloadPlugins`.

## Idle and Lock

Set `idle.screensaver` and `idle.lock` in `~/.config/anarchy/shell.json`,
in seconds since user idle began. Example: "lock after ten minutes" means
setting `idle.lock` to `600`.
