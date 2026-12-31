# The Reynard menu

The menu is the `reynard.menu` plugin of the Quickshell desktop, with its
content defined as data in `default/reynard/reynard-menu.jsonc` (read at
runtime from `$REYNARD_PATH`) and overlaid by the user's
`~/.config/reynard/extensions/reynard-menu.jsonc`. The shell parses both files
at startup and watches them for changes, so the keybind → IPC → visible path
never shells out to parse anything, and edits to either file take effect
without restarting the shell. Rendering and behavior live in
`shell/plugins/menu/Menu.qml`; the pure logic lives in
`shell/plugins/menu/MenuModel.js`, which is plain JavaScript that Node can
also load — the shell tests in `test/shell.d/menu-test.sh` and
`menu-guards-test.sh` exercise it directly.

JSONC here means JSON plus comments and trailing commas, stripped by the
parser rather than a real JSONC grammar: only whole-line `//` comments are
removed, so an inline trailing comment breaks the parse. A file that fails to
parse contributes no entries — a broken user extension silently drops every
user entry while the shipped menu keeps working.

## Entry schema

Entries are object keys. The dotted id is the tree: `trigger.share.file` is a
child of `trigger.share`, and an id with no dot sits on the root menu. There
is no separate parent field to keep in sync — where an entry appears follows
from what it is called (an explicit `parent` is accepted but nothing shipped
uses one).

Kind is inferred rather than declared: an entry with `action` is an action,
one with `target` is a link to another submenu, and anything else is a
submenu. The fields:

| Field | Meaning |
|---|---|
| `icon` | Glyph in the icon column (usually Nerd Font) |
| `iconFont` | Font family for the glyph when it differs from the menu font — how the private `reynard` font's brand glyphs render |
| `offIcon` / `offIconFont` | Glyph shown instead of `icon`, and its font, while the row's `switch` is off |
| `label` | Visible row title; defaults to the id |
| `title` | Header text when the submenu is open; defaults to `label`. Lets a row read "Edition" under Update while the open menu says "Switch to an edition" |
| `action` | Shell command to run, detached, when selected |
| `confirm` | `{ "message": …, "button": … }` asks in the menu before the action runs, with Cancel selected. Use it for an action that throws something away |
| `target` | Existing submenu id to open; makes the row a link |
| `provider` | Runtime row source for this submenu (see Providers) |
| `aliases` | Alternate `reynard menu summon <name>` routes; also searchable |
| `searchTerms` | Extra words that find the entry in search without becoming routes, so `claude desktop` still finds the row labeled "Claude" under Desktop. Use it for the everyday word a person would type instead of the label: `ocr` for Capture > Text |
| `description` | Subtitle shown while searching, and extra search text matched by whole word |
| `important` | `true` ranks the entry above others that match a search equally well, so `omar` finds Update > Reynard before Learn > Reynard. A better match still wins |
| `localSearch` | `true` keeps the entry out of search results unless you are searching inside its own parent submenu — for generic labels like On, Off, and Auto. Naming its path (`loops off`) finds it from anywhere |
| `belowList` | `true` puts the entry after the rows its submenu's provider lists, so Font opens on your fonts with Install below them. Without it the entry comes first |
| `experimental` | `true` shows a flask at the end of the row, for software that is new and may not work well yet. Settings > Software shows it too. On a row with a `switch` the flask sits beside the box |
| `searchOnly` | `true` keeps the entry out of its submenu's list; only search finds it. For a link to one setting that would clutter the list |
| `when` / `checked` / `disabled` / `switch` | Shell conditions (see Guards) |
| `alt` | Id of another action entry that stands in for this row while Alt is held |
| `ctrl` | Id of another action entry that stands in for this row while Ctrl is held |

Do not add `aliases` to new entries. They are reserved for established
alternate names users already type (`power-menu`, `settings`), kept for
compatibility — see `AGENTS.md`. Search does not need them: labels, the last
id segment, and descriptions are all searchable.

## What belongs in the menu

The menu is for what someone does now: open an app, take a screenshot, pick a theme, silence notifications. What they set once and leave belongs in Settings (`den/`), with room for sliders, previews and explanations, and every setting has a command as well. If you would set it once, it goes in Settings, and the menu gets a link at most.

Every option in Settings is found by the menu's search without an entry here: the `settings` provider lists them from `den data search`, which reads them from the QML of Settings' own pages, and picking one runs `den open <pane>/<page>#<label>`, which opens the page with that row outlined. A row of the menu's own comes before a setting that matches as well.

A link is an action that runs `den open <pane>` or `den open <pane>/<page>`. The menu marks it with an arrow leaving a box at the right edge by itself. List one link for an area, such as Security. A link to a single setting is worth adding only for words Settings itself doesn't use, and is then `searchOnly`, with those words in `searchTerms`.

## Search by path

Search terms can come in any order. Each must match the row itself or start a word in the name or title of a submenu above it. At least one must match the row's label, title, last id segment, alias, search terms or a whole word in its description. A title match that also starts a word in a parent label counts only toward the path.

For example, `workspace` finds Workspace Layout. A path can also reach an action directly, as in `install steam` or `opacity glassy`. A plural finds the singular, so `fonts` finds Font.

An app named exactly what was typed comes first, then a submenu of that name in the top two levels, then an app with the word in its name, then everything else: `browser` is the Browser app, `theme` is Appearance > Theme before Theme Studio. An `important` action in the top two levels counts as a submenu here, for a row such as Theme that opens a picker straight away.

Labels can therefore stay short: name what the parent doesn't already say. Opacity > Glassy, not Opacity > Glassy Opacity.

## Alt variants

An action row can name another entry with `alt:` to stand in for it while Alt is held, and with `ctrl:` while Ctrl is held: System > Reboot carries `"alt":"system.firmware"` and `"ctrl":"system.tiny"`, so holding Alt turns it into Reboot to BIOS and holding Ctrl into Reboot into Tiny, and Enter or a click with the modifier runs that instead. Alt wins when both are held. The stand-in is an ordinary entry with its own label, icon, guards, and translation, so it stays searchable and routable (`reynard menu summon system.firmware`); it is only left out of its submenu's list, where it would duplicate the row it replaces. When its `when:` fails or its `disabled:` succeeds, the row stays as it is, and a reference to a submenu or a missing id is ignored rather than hiding anything. `altVariant` and `altVariantIds` in `MenuModel.js` hold the logic; `Menu.qml` tracks Alt and Ctrl from the key events it already receives, so a modifier held down before the menu opened only counts once another key or a click reports it.

A row that installs or removes catalog software (`reynard-software-progress install <id>` or `remove <id>`) needs no `ctrl:`. While Ctrl is held it shows a terminal at its right edge, in the place of the flask on an experimental row, and runs the same thing in a terminal instead of behind a notification.

## Load and merge

`mergeMenuSources` overlays user entries on the defaults per key: reusing a
shipped id replaces only the fields you declare, so an extension can retitle
or re-icon a row without re-declaring its action. A new `icon` drops the
shipped `iconFont`, and a `target` replaces the shipped `action`. An overridden
entry keeps its original position in the list. New ids append. A `root` entry is
injected if neither file declares one.

The sample extension at `config/reynard/extensions/reynard-menu.jsonc`
(refreshed into `~/.config/`) documents the format in its header and ships
only comments, so the default state adds nothing.

## Guards

`when`, `checked`, `disabled`, and `switch` are bash conditions. The shell never
evaluates them on the open path: all guards in the menu are batched into a
single bash process per (re)load and per open, reporting `<id>:<w|c|d|s>:<0|1>`
lines. The menu opens immediately on the previous evaluation's answers, so
the batch's runtime is exactly how long a row can contradict the state it
describes — which is why the batch works hard to be fast:

- Command presence (`reynard-cmd-present` and `reynard-cmd-missing`) is
  answered in-process with `command -v` instead of a fork per row.
- `reynard-software detect <id>` is asked once for every row, through `reynard-software installed --shipped <id>...`, which reads the catalog, the image's packages and Flatpak's apps a single time.
- Commands that several rows read a value from — every Update > Edition row
  compares against `$(reynard-update-image-current)` — run once, with the captured
  answer substituted into each expression. The reader list is
  `GUARD_READERS` in `MenuModel.js`; a new `$(reynard-...)` reader used by
  more than one row must be added there, and `menu-guards-test.sh` fails the
  build if it is not. The readers all start at once, before the package
  snapshot is built.
- The guards themselves are dealt into eight background subshells that run
  side by side, so the batch takes about as long as its slowest probe rather
  than the sum of them. Result lines therefore arrive in any order, and a
  guard must not depend on anything another guard set.

The guards differ in what failure means:

- `when` hides the row when it fails. A submenu whose visible descendants
  are all hidden disappears with them (provider-backed submenus stay, since
  their rows load on demand).
- `checked` appends ✓ when it succeeds — the "this is the current choice"
  marker on defaults, DNS, channel rows.
- `disabled` keeps the row listed but dims it, marks it ✓, and makes it
  unselectable: cursor, pointer, and Enter all step over it, and search omits
  it. The Install submenus use it so software already on the machine reads as
  installed rather than vanishing from the list it was installed from — the
  list stays a catalog of what Reynard can install. Since a dimmed row means
  "you already have this", it earns the same ✓ as `checked` does elsewhere.
- `switch` puts a small box reading on or off at the row's right edge: on when it succeeds, off when it fails.

Something that is either on or off is one row with a `switch`, never an On row and an Off row that hide each other. Its `label` names the thing (Nightlight), its `action` flips it, and the box and the icon show how it is now. Give it an `offIcon`: the same icon with a slash where one exists, or a clear opposite such as moon and sun. Searching for the label with `on` or `off` after it finds the row without any `searchTerms`; add those only for other ways to ask, such as `hide dock`.

Install rows should therefore carry `disabled:` with the presence check, not
`when:`; Remove rows are the opposite, hiding via `when:` what is not there
to remove. `menu-test.sh` enforces the Install side of this convention.

What the image itself has built in can be neither installed nor removed, so a row
running `reynard-software-progress install` or `remove` is left out without any
guard of its own when the image has that entry (`whenGuard` in `MenuModel.js`): GX
has no Steam rows. A copy the user has beside it still gets its Remove row.

## Providers

A submenu with `provider: "name"` gets its rows at runtime instead of from
JSONC. The names are defined by the shell, not the menu file — an extension
can point a submenu at an existing provider but cannot declare a new one:

- `apps` is QML-native: rows come from the shared AppLibrary (desktop
  entries), carrying image icons, launch feedback, and uninstall support like
  the launcher. App rows are searchable by their desktop Keywords but never
  routable, so an installed app cannot capture a menu route (htop ships
  `Keywords=system;...`, and SUPER+ESCAPE must still open the system menu).
- `fonts`, `power-profiles`, and `screensavers` are bash one-liners in the `providers` map in
  `Menu.qml`. The contract is one tab-delimited line per row:
  `label\tvalue\tcurrent`, with an optional fourth field that becomes a search-only
  term for the row (the languages provider passes each language's English name, so
  searching "danish" finds the row labeled "Dansk", without making "danish" a routable command). The row whose value equals `current` gets the ✓
  icon, and selection runs the spec's `actionFor(value)`. Row ids are
  `<menuId>.<slugify(value)>`, with a `-` appended on collision so two values
  that slugify alike cannot silently drop a row.

- `zones` is the sets of areas for the Zones layout, ready-made and your own. Its sixth field is `areas`, which draws the fifth, the areas themselves, as the row's icon.
- `sessions` is the sessions saved under a name, and `sessions-switch` the same ones to switch to.
- `settings` is every option in Settings. Its rows have more fields: icon, its font, the page the option is on (shown under it, and searched like the name of a submenu above it) and its explanation.

A provider marked `volatile` re-runs every time its submenu is entered — a
font installed since the shell started shows up without a restart — but not
on search keystrokes, which would restart the same enumeration per key.

`swapProviderRows` in `MenuModel.js` merges the results: rows carry the id of
the submenu that produced them, so a provider that runs again drops its
previous batch without disturbing static children declared in JSONC. Those come
before the provider's rows, or after them with `belowList`. Both it
and the app merge return fresh item maps for the caller to assign in one go —
writing into a map held by a QML `var` property occasionally loses the write,
which used to duplicate launcher rows. Never mutate `root.items` in place.

Adding a provider means adding an entry to the `providers` map in `Menu.qml`
(script, icon, `actionFor`, optionally `volatile`) and pointing a submenu at
it with `provider:`.

## Driving the menu from the CLI

`bin/reynard-menu` is a thin wrapper over the standard plugin IPC surface:

```bash
reynard menu                    # toggle the root menu
reynard menu toggle system      # open at a route, or close if already open
reynard menu summon appearance.theme # always open (no close-if-visible)
reynard menu close
reynard menu refresh            # re-parse the JSONC files
reynard menu ping
```

A route is an item id or a declared alias, case-insensitive, with
underscores normalized to dashes. An exact id beats any alias; empty input,
`go`, and `menu` mean root; an unknown string falls through as a literal id
so a misspelling still attempts to open that id. Summoning a route that
resolves to an action — an alias for a leaf, like `screenrecord-stop` — runs
the action directly instead of opening an action with no children, and a
link is followed to its target. The default Hyprland bindings in
`default/hypr/bindings/utilities.lua` all go through this surface
(SUPER+SPACE toggles root, SUPER+ESCAPE the system menu, and so on).

## Select and input modes

The same plugin doubles as the system's dmenu. `reynard-menu-select` and
`reynard-menu-input` summon it with a `mode: select` or `mode: input`
payload, then block on a tempfile handshake: the shell writes the selection
to `selectionFile` and touches `doneFile`, and cancellation (empty
selection) exits 1. A select option is `label`, `glyph\tlabel`, or
`glyph\tlabel\tsubtext` — the glyph shows but never returns, the subtext
renders under the label, filters with it, and comes back as
`label\tsubtext` so callers with same-named rows get a stable key. This is
how the pickers behind menu actions (`reynard-menu-plugin`,
`reynard-menu-timezone`, ...) present lists without owning any UI.


Pass `-- --multiple` to `reynard-menu-select` for a multi-select request. Repeat `--selected <value>` to preselect returned values (labels plus any subtext, without icons). Clicking or pressing Enter toggles an option without closing the menu; Apply returns a JSON array in option order, including `[]` when all choices are deselected. Cancellation still exits 1. Selections survive filtering.

With `--on-change <JSON command array>`, each toggle runs that command with the proposed selection JSON appended as its final argument, and no Apply row is shown. The checkbox changes only after the command succeeds; a failed command retains the previous selection. Changes persist when the menu closes. The typing selectors use this mode.

For immediate multi-select requests, `--change-key <key>` identifies the setting being changed across picker openings. The menu keeps queued selections for that key when reopened, so a new toggle cannot discard a change still being saved. Without a key, the command array identifies the setting.
