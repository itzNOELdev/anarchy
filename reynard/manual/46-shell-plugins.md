# Shell Plugins

Almost everything you see on the Reynard desktop is a plugin: the top bar and each widget on it, the panels that drop down from it, the full-screen overlays like the emoji picker and the clipboard manager, the Reynard menu itself, the lock screen, and the background services that watch your battery and warm your screen up at night. They all run inside one long-lived program called `reynard-shell`, built on Quickshell.

That matters to you because it means you can turn pieces of the desktop off, swap them out, add ones other people have made, or write your own, without touching a line of Reynard's source.

There are two kinds:

- **Built-in plugins** ship with Reynard and live in `$REYNARD_PATH/shell/plugins/`. Their ids all start with `reynard.`, like `reynard.clock`, `reynard.network`, and `reynard.notifications`. That prefix is reserved, so nobody else's plugin can claim it.
- **Third-party plugins** are anything you add yourself, your own experiments or something you found online. They live in `~/.config/reynard/plugins/`, and get a more limited view of the shell than the built-ins do.

## Seeing what you have

```
reynard plugin list
```

That prints every plugin with its id, whether it's enabled, whether it's built-in or third-party, its kinds, and its display name. Add `--json` if you're feeding it to something else.

## Turning them on and off

Open _Plugins_ in Settings, which lists them all, with a switch for each and ways to add, update, clone, and remove them. Typing `plugins` in the Reynard menu (`Super + Space`) goes there. Or from the terminal:

```
reynard plugin enable reynard.tailscale
reynard plugin disable reynard.weather
```

The bar itself is a plugin with no off state. There's always exactly one bar, so you replace it by enabling another one. Where widgets sit on the bar is covered in [the top bar](09-the-top-bar.md).

## Adding a plugin someone else made

Start by looking for community plugins made for the Reynard shell (`manifest.json` at the repo root) and install from a git URL under _Plugins_ in Settings or from the terminal:

```
reynard plugin add https://github.com/acme/reynard-weather.git --enable
```

Before it does anything, it shows you the URL and asks you to confirm. Take that seriously: a plugin is unsandboxed code running inside your desktop, with everything your user account can reach. Reynard keeps its authentication services out of a third-party plugin's reach, but that's the only wall. Only add repos you're willing to run, and read them before you enable them.

Adding a plugin only copies files. It downloads the repo, checks that it's a valid plugin, refuses if another plugin already claims the same id, and moves it into `~/.config/reynard/plugins/<id>/`. It never runs anything from the plugin, never executes an install hook, and never asks for sudo. Without `--enable` it asks whether you want it on now, and you can say no and go read the code first.

To say where a bar widget goes, give it a placement: `--section tray`, `--index 2`, or `--before`/`--after` another widget. That turns it on right there, without asking.

### Updating

```
reynard plugin update acme.weather
reynard plugin update
```

With no id it updates every plugin you added from git. It shows you the diff before applying it, refuses to update if you've got local changes it can't fast-forward past, and rolls back if the new version fails validation.

### Removing

```
reynard plugin remove acme.weather
```

Removal disables the plugin first, then deletes it if it came from git (the repo is still online), or unlinks it if it's a symlink. A hand-made plugin folder with no git repo is moved to a timestamped backup inside the plugins directory instead of being deleted outright.

## Cloning a built-in to modify it

If you want to change how a built-in widget behaves, don't edit the files under `$REYNARD_PATH`. Those belong to the system image, which is read-only. Clone it instead:

```
reynard plugin clone reynard.clock
```

That copies the whole plugin into `~/.config/reynard/plugins/<username>.clock` (with your username, such as `alice.clock`), renames it to "My Clock", enables it, and switches the shell over from the built-in to your copy, keeping an existing bar widget's position and settings. Add `--edit` to open the new directory in your `$EDITOR` right away.

The username prefix keeps your clone's id yours, so sharing it doesn't collide with anyone else's. Anything that referred to `reynard.clock` is routed to your clone, so nothing else needs updating. And if you make a mess of it, `reynard plugin remove alice.clock` puts the built-in back. A plugin you wrote or cloned is moved to a hidden folder beside the others, and the last copy removed is kept.

Saving a file anywhere under `~/.config/reynard/plugins/` reloads the plugin automatically, so you can leave the editor open and watch your changes land.

## Writing your own

A plugin is a directory with a `manifest.json` and some QML, the language Quickshell interfaces are written in. The manifest declares `schemaVersion: 1`, an `id`, `name`, `version`, one or more `kinds`, and an `entryPoints` object pointing at the QML file for each kind:

| Kind | What it is |
|------|------------|
| `bar-widget` | A component the active bar can drop into a section |
| `panel` | A persistent or summoned floating window |
| `overlay` | A fullscreen overlay |
| `menu` | A summoned menu surface |
| `service` | A headless singleton with no UI |
| `bar` | A full bar that replaces the built-in one |

A plugin can declare several kinds at once: the media plugin is both a `service` and a `bar-widget`. Bar widgets get an extra `barWidget` block with a display name, a category, an optional `defaultSection`, and `allowMultiple`, which says whether it makes sense to have more than one on the bar. Most widgets set it to `false`; spacers and indicators set it to `true`.

Before you publish anything, check it:

```
reynard plugin validate ./my-plugin
```

That runs the same checks the shell does at load time: the schema version, the required fields, an id that isn't reserved, entry points that are safe relative paths and actually exist, an entry point for every kind you claimed, and no symlinks anywhere inside the folder.

For plugin development, see [`docs/reynard-shell.md`](../docs/reynard-shell.md) and [`shell/plugins/README.md`](../shell/plugins/README.md).

### What third-party plugins can and can't do

- A third-party plugin gets an interface scoped to its own service and lifecycle, without direct access to authentication services. Visual plugins still share the shell's QML scene, and all plugin code runs with everything your user account can reach.
- A clone of a built-in keeps only the configuration and UI calls its original needed.
- A replacement bar can show installed widgets, but a third-party widget that depends on its own background service may have reduced functionality there, because the bar isn't allowed to request another plugin's live service. Switch back to the built-in `reynard.bar` if such a widget needs its companion service.

### How enabled state is stored

Enabled state lives in `~/.config/reynard/shell.json`. A third-party plugin is enabled exactly when its id appears somewhere in that file: as a bar layout entry, as an entry in `plugins[]`, or as `bar.id`. Built-in plugins that aren't bar widgets are the other way around: they're on by default and only turn off by being listed in `disabledPlugins[]`.

## Sharing yours with the world

Once you've made something you like, put it in a public git repo with `manifest.json` at its root. Anyone can then run `reynard plugin add` against your URL and have it running in seconds.
