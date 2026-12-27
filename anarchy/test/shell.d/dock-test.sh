#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

export ANARCHY_PATH="$ROOT"

require_command lua

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT

ROOT="$ROOT" run_node_test <<'JS'
const dock = requireFromRoot('shell/plugins/dock/DockModel.js')
const launcher = requireFromRoot('shell/plugins/dock/LauncherModel.js')

assert(dock.standsFor('anarchy-files', ['System', 'FileManager']) && !dock.standsFor('stash', ['FileManager']), 'only an entry for the default app stands for others of its kind')
const fallback = launcher.settings({ style: 'toString', iconSize: 900, columns: 2, recent: 'yes' })
assertDeepEqual([fallback.style, fallback.icon, fallback.columns, fallback.recent], ['compact', 58, 5, true], 'the launcher ignores settings it does not know')
assertEqual(launcher.settings({ style: 'details', columns: 6, names: false }).columns, 1, 'a launcher list keeps one column')
assertEqual(launcher.category(['Network', 'FileTransfer', 'Game']), 'games', 'a game store is a game before a network app')
assertEqual(launcher.category(['Utility', 'TextEditor', 'Development']), 'work', 'an editor is for work before a utility')
assertEqual(launcher.category(['Office', 'Graphics']), 'work', 'an office drawing app is for work')
assertDeepEqual(launcher.recentEntries(['gone', 'b', 'a'], [{ id: 'a' }, { id: 'b' }], 5).map(entry => entry.id), ['b', 'a'], 'recent apps leave out what was uninstalled')
assertDeepEqual(launcher.withRecent(['a', 'b', 'c'], 'c', 3), ['c', 'a', 'b'], 'an app launched again moves to the front')
// Five columns, three recent apps above twelve.
const step = (index, dx, dy) => launcher.moved(index, dx, dy, 5, 3, 12)
assertDeepEqual([step(-2, 0, 1), step(1, 0, -1), step(4, 0, -1), step(-1, 1, 0), step(-3, -1, 0), step(-3, 0, -1)], [1, -2, -1, 0, -3, -3], 'arrow keys cross between the recent apps and the grid')
assertDeepEqual([step(9, 0, 1), step(11, 1, 0), launcher.moved(2, 0, -1, 5, 0, 12)], [11, 11, 0], 'arrow keys stop at the ends of the grid')

assertEqual(dock.normalizePosition('left'), 'left', 'dock accepts a valid position')
assertEqual(dock.normalizePosition(' Top '), 'top', 'dock reads a position loosely')
assertEqual(dock.normalizePosition('diagonal'), 'bottom', 'dock falls back to the bottom')
assertEqual(dock.normalizePosition(undefined), 'bottom', 'dock sits at the bottom by default')
assert(dock.isVertical('right') && !dock.isVertical('top'), 'dock runs vertically on the left and right')
assertEqual(dock.normalizeVisibility(undefined), 'first-app', 'dock hides once its workspace has a window by default')
assertEqual(dock.normalizeVisibility('always'), 'always', 'dock accepts a valid visibility')
assertEqual(dock.normalizeVisibility('off'), 'off', 'dock can be turned off')
assertEqual(dock.normalizeVisibility('sometimes'), 'first-app', 'dock falls back from an unknown visibility')
assertEqual(dock.normalizeVisibility(undefined, true), 'hidden', 'a config that auto-hid the dock keeps it hidden')
assertEqual(dock.normalizeVisibility('always', true), 'always', 'a visibility wins over the old auto-hide')
assertDeepEqual(dock.reservedByOthers([0, 26, 0, 58], 'bottom', 58), [0, 26, 0, 0], 'the dock leaves its own space out of what others reserve')
assertDeepEqual(dock.reservedByOthers([0, 26, 0, 0], 'bottom', 58), [0, 26, 0, 0], 'space read before the dock reserved its own is kept')

assertEqual(dock.nearestEdge(100, 500, 1600, 1000, 'top'), 'left', 'a dock dragged near the left edge moves there')
assertEqual(dock.nearestEdge(800, 40, 1600, 1000, 'top'), 'left', "a dock dragged to the bar's edge goes to the next closest one")
assertEqual(dock.nearestEdge(800, 40, 1600, 1000, ''), 'top', 'without a bar every edge is open to the dock')

assertDeepEqual(
  dock.pinnedIds({ pinned: ['chromium', 'org.gnome.Nautilus.desktop', 'chromium', ''] }, { pinned: ['spotify'] }),
  ['chromium', 'org.gnome.Nautilus'],
  'dock pins each desktop id once, without its .desktop suffix'
)
assertDeepEqual(dock.pinnedIds({}, { pinned: ['spotify'] }), ['spotify'], 'dock falls back to the default pins')
assertDeepEqual(dock.pinnedIds({ pinned: [] }, { pinned: ['spotify'] }), [], 'dock keeps an emptied pin list empty')

const app = (key, id, extra) => Object.assign({ key, id, hasEntry: true, workspaceId: 3 }, extra)
const items = dock.buildItems(['chromium', 'Alacritty'], [
  app('signal', 1),
  app('chromium', 2),
  app('signal', 3),
  app('org.anarchy.agent', 4, { hasEntry: false }),
  app('foot', 5, { workspaceId: -98 })
])
assertDeepEqual(
  items.map(item => [item.key, item.pinned, item.windows.map(window => window.id)]),
  [
    ['chromium', true, [2]],
    ['Alacritty', true, []],
    ['signal', false, [1, 3]]
  ],
  'dock lists pinned apps first, then running apps grouped by app, leaving out helpers and special workspaces'
)

assert(!dock.isDockWindow(app('foot', 6, { workspaceId: 0 })), 'dock leaves out windows without a regular workspace')
assert(
  dock.isDockWindow(app('xeyes', 7, { hasEntry: false, workspaceId: -99, minimized: true })),
  'dock keeps a minimized window without a desktop entry, so it can come back'
)
const wheel = (states, step) => dock.cycleWindow(states.split('').map(state => ({ minimized: state === 'm', activated: state === 'a' })), step)
assertDeepEqual(
  [wheel('oao', 1), wheel('ooa', 1), wheel('aoo', -1), wheel('mao', -1), wheel('moo', 1), wheel('mm', 1), wheel('', 1)],
  [2, 0, 2, 2, 1, 0, -1],
  'the wheel walks an app\'s windows round, past the minimized ones'
)

assertEqual(dock.fitScale(1.5, 7, 48, 26, 1600), 1.5, 'a dock that fits the screen is as large as it is set')
assert(20 * 48 * dock.fitScale(2, 20, 48, 26, 700) + 26 <= 700, 'a dock too long for the screen is drawn smaller')

// The pointer 10 into the third slot: it is 10 of 40 into that slot, at rest or
// grown, and the slots stand edge to edge about it.
const rest = dock.layout(4, 0, false, 40, 10)
const wave = dock.magnify(rest, 40, 20, 90)
assertEqual(Math.round((90 - wave.starts[2]) / (40 + wave.grown[2]) * 1000), 250, 'magnifying the dock keeps the same part of the icon under the pointer')
assert(wave.starts.every((start, i) => i === 0 || Math.abs(start - wave.starts[i - 1] - 40 - wave.grown[i - 1]) < 0.001), 'magnified icons neither overlap nor part')
assertDeepEqual(dock.magnify(rest, 40, 0, 90).starts, rest.starts, 'a dock that is not magnified is at rest')

// Apps button, two pinned apps, the line, two running ones, a line, the trash.
const plan = dock.layout(2, 2, true, 40, 10)
assertDeepEqual(plan, { starts: [0, 40, 80, 130, 170, 220], apps: 4, line: 125, trashLine: 215, length: 260 }, 'dock parts the pinned apps, the running ones and the trash with lines')
assertEqual(dock.layout(4, 0, false, 40, 10).line, -1, 'dock draws no line with nothing past it')
const land = (from, offset, running = true) => {
  const spot = dock.dropSpot(from, offset, plan, 40, 2, running)
  return `${spot.index}${spot.pinned ? ' pinned' : ''}`
}
assertDeepEqual(
  [land(1, 0), land(1, -19), land(1, -21), land(0, 500, false), land(0, 30), land(0, 66), land(0, 80), land(0, 500)],
  ['1 pinned', '1 pinned', '0 pinned', '1 pinned', '1 pinned', '1', '2', '3'],
  'a pinned app moves among the pinned ones, and past the line only while it runs'
)
assertDeepEqual(
  [land(2, 0), land(2, 45), land(2, -30), land(2, -60), land(3, -500)],
  ['2', '3', '2 pinned', '1 pinned', '0 pinned'],
  'a running app dragged over the line is pinned where it lands'
)

const allPins = ['chromium', 'Alacritty', 'spotify-not-installed', 'signal']
const pinned = { chromium: true, Alacritty: true, signal: true }
assertDeepEqual(
  dock.pinsInOrder(['signal', 'chromium', 'Alacritty', 'slack'], pinned, allPins),
  ['signal', 'chromium', 'Alacritty', 'spotify-not-installed'],
  'dock saves pins in its order, keeping pins it does not show'
)
assertDeepEqual(
  dock.pinsInOrder(['chromium', 'slack', 'Alacritty', 'signal'], Object.assign({ slack: true }, pinned), allPins),
  ['chromium', 'slack', 'Alacritty', 'signal', 'spotify-not-installed'],
  'dock pins a running app dragged in among the pins'
)

assertDeepEqual(
  dock.orderWithKeyAt(['chromium', 'Alacritty', 'signal'], 'obsidian', 1),
  ['chromium', 'obsidian', 'Alacritty', 'signal'],
  'dock puts an app dropped from the app grid where it lands'
)
assertDeepEqual(
  dock.orderWithKeyAt(['chromium', 'Alacritty', 'signal'], 'chromium', 2),
  ['Alacritty', 'signal', 'chromium'],
  'dock moves an app it already shows to where it is dropped'
)
assertDeepEqual(
  dock.orderWithKeyAt(['chromium', 'slack', 'signal'], 'slack', 3),
  ['chromium', 'signal', 'slack'],
  'dock puts an app kept in the dock at the end'
)

const terminalEntries = [
  { id: 'nvim', execString: 'nvim %F', command: ['nvim', '%F'], runInTerminal: true },
  { id: 'aerc', execString: 'xdg-terminal-exec --app-id=org.anarchy.aerc -e aerc', command: ['xdg-terminal-exec', '--app-id=org.anarchy.aerc', '-e', 'aerc'], runInTerminal: false },
  { id: 'btop', execString: '/usr/bin/btop', command: ['/usr/bin/btop'], runInTerminal: true }
]
assertEqual(dock.claimingEntryId('org.anarchy.nvim', terminalEntries), 'nvim', 'dock gives Neovim launched by the TUI launcher its own entry')
assertEqual(dock.claimingEntryId('org.anarchy.btop', terminalEntries), 'btop', 'dock matches a terminal entry by its program name')

const standIns = ['anarchy-terminal', 'anarchy-browser']
assertEqual(dock.standInKey('foot', ['System', 'TerminalEmulator'], standIns), 'anarchy-terminal', 'a pinned Terminal claims the terminal it opened')
assertEqual(dock.standInKey('google-chrome', ['Network', 'WebBrowser'], standIns), 'anarchy-browser', 'a pinned Browser claims the browser it opened')
assertEqual(dock.standInKey('foot', ['TerminalEmulator'], ['foot', 'anarchy-terminal']), 'foot', 'a terminal pinned itself keeps its own windows')
assertEqual(dock.standInKey('foot', ['TerminalEmulator'], []), 'foot', 'an unpinned Terminal claims nothing')
assertEqual(dock.standInKey('YouTube', ['Network'], standIns), 'YouTube', 'a web app keeps its own windows')
assertEqual(dock.claimingEntryId('org.anarchy.aerc', terminalEntries), 'aerc', 'dock matches an entry that hands the terminal its app id')
assertEqual(dock.claimingEntryId('org.anarchy.agent', terminalEntries), '', 'dock leaves an app id no entry claims unclaimed')
assertEqual(dock.claimingEntryId('Alacritty', terminalEntries), '', 'dock leaves a terminal of its own to its own entry')

const webAppEntries = [
  { id: 'Zoom', startupClass: 'chrome-app.zoom.us__wc_home-Default' },
  { id: 'Gmail', startupClass: 'chrome-mail.google.com__-Default' }
]
assertEqual(dock.webAppEntryId('chrome-mail.google.com__mail_u_0-Default', webAppEntries), 'Gmail', 'dock gives a window opened further into a web app to that app')
assertEqual(dock.webAppEntryId('chrome-app.zoom.us__wc_join_123-Default', webAppEntries), 'Zoom', 'dock gives a web app window on another path to the app on its host')
assertEqual(dock.webAppEntryId('chrome-google.com__-Default', webAppEntries), '', 'dock leaves a web app on another host unclaimed')
assertEqual(dock.webAppEntryId('google-chrome', webAppEntries), '', 'dock leaves a browser window to the browser')

assertDeepEqual(dock.iconCandidates('anarchy-agent', 'anarchy-agent'), ['anarchy-agent'], 'dock uses the claiming entry icon when it has one')
assertDeepEqual(dock.iconCandidates('', 'org.anarchy.terminal'), ['org.anarchy.terminal', 'terminal', 'anarchy'], 'dock tries the suffix then Anarchy icon for unclaimed org.anarchy windows')
assertDeepEqual(dock.iconCandidates('', 'org.anarchy.anarchy'), ['org.anarchy.anarchy', 'anarchy'], 'dock does not repeat anarchy when the suffix is anarchy')
assertDeepEqual(dock.iconCandidates('', 'Anarchy'), ['Anarchy', 'anarchy'], 'dock falls back to the anarchy icon for Anarchy windows')
assertDeepEqual(dock.iconCandidates('', 'xeyes'), ['xeyes'], 'dock leaves other unclaimed windows with their app id')
assertDeepEqual(dock.iconCandidates('', ''), [], 'dock yields no candidates for an empty key')

assertDeepEqual(
  dock.orderItems([{ key: 'chromium' }, { key: 'signal' }, { key: 'slack' }, { key: 'foot' }], ['slack', 'gone', 'chromium']).map(item => item.key),
  ['slack', 'chromium', 'signal', 'foot'],
  'dock keeps its own order, with apps that join going at the end'
)

assert(dock.orderKeepsPins(['slack', 'foot', 'chromium'], ['slack', 'chromium', 'signal']), 'dock order holds while the saved pins follow it')
assert(dock.orderKeepsPins([], ['slack', 'chromium']), 'dock without an order of its own follows the saved pins')
assert(!dock.orderKeepsPins(['slack', 'chromium'], ['chromium', 'slack']), 'dock order gives way to pins saved in another order')
assert(!dock.orderKeepsPins(['slack', 'chromium'], ['signal', 'slack', 'chromium']), 'dock order gives way to a pin saved ahead of it')
const foot = [
  { workspaceId: 2, minimized: false, activated: false },
  { workspaceId: -99, minimized: true, activated: false },
  { workspaceId: 4, minimized: false, activated: false }
]
assertEqual(dock.pickWindow(foot, 4), 2, 'dock brings forward the window on the workspace in front of the user first')
assertEqual(dock.pickWindow(foot, 3), 1, 'dock restores a minimized window before leaving for another workspace')
assertEqual(dock.pickWindow(foot.map((w, i) => Object.assign({}, w, { activated: i === 2 })), 4), 1, 'dock cycles from the window here to the minimized one')
assertEqual(dock.pickWindow([], 4), -1, 'dock has no window to pick for an app that is not running')
assertEqual(dock.pickClickWindow('', foot, 3), 1, 'a click on a running app brings a window forward')
assertEqual(dock.pickClickWindow('new', foot, 4), 1, 'a click on an app that asks for new windows restores a minimized one first')
assertEqual(dock.pickClickWindow('new', [foot[0], foot[2]], 4), -1, 'a click on an app that asks for new windows starts another')
assertEqual(dock.pickClickWindow('workspace', foot, 4), 2, 'a click on a workspace app brings forward the one on this workspace')
assertEqual(dock.pickClickWindow('workspace', foot, 3), 1, 'a click on a workspace app restores a minimized one rather than leaving for another workspace')
assertEqual(dock.pickClickWindow('workspace', [foot[0], foot[2]], 3), -1, 'a click on a workspace app opens another when none is on this workspace')

const fs = require('fs')
const vm = require('vm')
const dockQml = fs.readFileSync(path.join(root, 'shell/plugins/dock/Dock.qml'), 'utf8')
const bringForwardFn = dockQml.match(/function bringForward\(window\) \{[\s\S]*?\n  \}/)[0]
const dispatches = []
const unsets = []
const dockCtx = {
  Hyprland: {
    focusedMonitor: { activeWorkspace: { id: 2 } },
    dispatch(expr) { dispatches.push(expr) }
  },
  scheduleNoAnimUnset(addr) { unsets.push(addr) }
}
vm.runInNewContext(bringForwardFn, dockCtx)

let fallbackActivated = 0
dockCtx.bringForward({ address: '0x1" }); os.execute("id"); --', minimized: false, toplevel: { activate() { fallbackActivated += 1 } } })
assertEqual(dispatches.length, 0, 'dock bringForward rejects non-hex window addresses before Lua dispatch')
assertEqual(fallbackActivated, 1, 'dock bringForward falls back to toplevel.activate on invalid address')

dockCtx.bringForward({ address: 'deadbeef', minimized: false, toplevel: { activate() {} } })
assert(dispatches.length === 2 && dispatches.every(d => d.includes('address:0xdeadbeef')), 'dock bringForward dispatches valid hex addresses in-process')
const { spawnSync } = require('child_process')
const raiseTest = spawnSync('lua', ['-'], { encoding: 'utf8', input: `
local window = { floating = false }
local raises = 0
local hl = {
  get_window = function(address)
    assert(address == "address:0xdeadbeef")
    return window
  end,
  dispatch = function(action) action() end,
  dsp = { window = { alter_zorder = function(args)
    assert(args.mode == "top" and (args.window == window or args.window == "address:0xdeadbeef"))
    return function() raises = raises + 1 end
  end } }
}
hl.dispatch(${dispatches[1]})
assert(raises == 0, "a tiled window keeps its cycle position")
window.floating = true
hl.dispatch(${dispatches[1]})
assert(raises == 1, "the same window is raised after it becomes floating")
` })
assert(raiseTest.status === 0, 'dock raises only floating windows', raiseTest.stderr)

dispatches.length = 0
dockCtx.bringForward({ address: '0xabcd', minimized: true, toplevel: { activate() {} } })
assertEqual(dispatches.length, 4, 'dock bringForward restores minimized windows and brings them forward in-process')
assertDeepEqual(unsets, ['0xabcd'], 'dock bringForward schedules no_anim unset after restoring a minimized window')

const appLibraryQml = fs.readFileSync(path.join(root, 'shell/services/AppLibrary.qml'), 'utf8')
const iconSourceFn = appLibraryQml.match(/function iconSource\(icon\) \{[\s\S]*?\n  \}/)[0]
const iconForFn = dockQml.match(/function iconFor\(item\) \{[\s\S]*?\n  \}/)[0]
const libState = {
  iconIndex: {
    anarchy: '/user/icons/hicolor/scalable/apps/anarchy.svg',
    cliamp: '/user/icons/hicolor/scalable/apps/cliamp.svg',
    'application-x-executable': '/user/icons/hicolor/scalable/apps/application-x-executable.svg'
  },
  themeRevision: 3,
  userIconsPath: '/user/icons/'
}
const libCtx = {
  root: libState,
  iconMatcher: { active: false },
  Util: { fileUrl: p => 'file://' + p },
  Quickshell: { iconPath: name => name === 'application-x-executable' ? 'image://icon/' + name : '' }
}
vm.runInNewContext(iconSourceFn, libCtx)
const iconDockCtx = {
  DockModel: dock,
  root: { appLibrary: { iconSource: libCtx.iconSource } },
  entryFor: item => item && item.key === 'anarchy-agent' ? { icon: 'anarchy-agent' } : null,
  Quickshell: libCtx.Quickshell
}
vm.runInNewContext(iconForFn, iconDockCtx)
assertEqual(
  iconDockCtx.iconFor({ key: 'org.anarchy.terminal' }),
  'file:///user/icons/hicolor/scalable/apps/anarchy.svg?theme=3',
  'dock gives an unclaimed org.anarchy.terminal window the themed anarchy icon'
)
assertEqual(
  iconDockCtx.iconFor({ key: 'org.anarchy.cliamp' }),
  'file:///user/icons/hicolor/scalable/apps/cliamp.svg?theme=3',
  'dock prefers a matching suffix icon for an unclaimed org.anarchy TUI window'
)
assertEqual(
  iconDockCtx.iconFor({ key: 'Anarchy' }),
  'file:///user/icons/hicolor/scalable/apps/anarchy.svg?theme=3',
  'dock gives an unclaimed Anarchy window the themed anarchy icon'
)
assertEqual(
  iconDockCtx.iconFor({ key: 'xeyes' }),
  'file:///user/icons/hicolor/scalable/apps/application-x-executable.svg?theme=3',
  'dock falls back to the indexed application-x-executable icon for unknown apps'
)
delete libState.iconIndex['application-x-executable']
assertEqual(
  iconDockCtx.iconFor({ key: 'xeyes' }),
  'image://icon/application-x-executable',
  'dock falls back to Quickshell.iconPath when application-x-executable is not indexed yet'
)

// The root menu and the app grid never stack: opening one closes the other.
const appGrid = { opened: false, open() { this.opened = true }, close() { this.opened = false } }
const hidden = []
const appsCtx = { appGrid, root: { shell: { hide(id) { hidden.push(id) } } } }
vm.runInNewContext(['openApps', 'closeApps'].map(name =>
  dockQml.match(new RegExp(`function ${name}\\(\\) \\{[\\s\\S]*?\\n  \\}`))[0]).join('\n'), appsCtx)
appsCtx.openApps()
assert(appGrid.opened && hidden[0] === 'anarchy.menu', 'opening the app grid hides the root menu')

const shellQml = fs.readFileSync(path.join(root, 'shell/shell.qml'), 'utf8')
const scopedHide = shellQml.match(/_hide: (function\(requestedId\) \{[\s\S]*?\n      \}),/)[1]
const hideCtx = {
  key: 'local.dock',
  currentManifest: () => ({}),
  shell: {
    pluginRegistry: { resolveEnabledId: id => ({ 'anarchy.dock': 'local.dock', 'anarchy.menu': 'local.menu' })[id] || id },
    barPluginMayControl: () => false,
    hide(id) { hidden.push(id); return true }
  }
}
vm.runInNewContext(shellQml.match(/  function pluginOwnsTarget\(pluginId, requestedId\) \{[\s\S]*?\n  \}/)[0], hideCtx)
hideCtx.shell.pluginOwnsTarget = hideCtx.pluginOwnsTarget
const hideFromPlugin = vm.runInNewContext(`(${scopedHide})`, hideCtx)
assert(hideFromPlugin('anarchy.menu') && hidden.at(-1) === 'local.menu', 'the active dock clone dismisses the enabled menu clone')
assert(!hideFromPlugin('anarchy.osd'), 'the active dock clone cannot dismiss another plugin')
hideCtx.key = 'local.other'
assert(!hideFromPlugin('anarchy.menu'), 'an unrelated plugin cannot dismiss the menu')

const summonCtx = {
  startupDeferring: false,
  deferredStartupTimer: { running: false },
  openPanelIds: {},
  pendingPayloads: {},
  deliverIfLoaded() {},
  firstPartyServiceFor: id => id === 'anarchy.dock' ? appsCtx : null,
  isBarWidgetPanelPlugin: () => false,
  pluginRegistry: {
    installedPlugins: { 'anarchy.menu': {} },
    resolveEnabledId: id => id,
    isEnabled: () => true
  }
}
summonCtx.shell = summonCtx
vm.runInNewContext(shellQml.match(/  function summon\(pluginId, payloadJson\) \{[\s\S]*?\n  \}/)[0], summonCtx)
assert(summonCtx.summon('anarchy.menu', '{}') && !appGrid.opened, 'summoning the root menu closes the open app grid')

JS

home="$TMPDIR/home"
mkdir -p "$home/.config/anarchy"
mock_bin="$TMPDIR/bin"
mkdir -p "$mock_bin"
printf '#!/bin/bash\nexit 0\n' >"$mock_bin/anarchy-shell"
cp "$mock_bin/anarchy-shell" "$mock_bin/anarchy-restart-hyprctl"
chmod +x "$mock_bin/anarchy-shell" "$mock_bin/anarchy-restart-hyprctl"
anarchy_dock() { HOME="$home" XDG_STATE_HOME="$home/state" ANARCHY_PATH="$ROOT" PATH="$mock_bin:$ROOT/bin:$PATH" anarchy-dock "$@"; }

[[ $(anarchy_dock position) == "bottom" ]] || fail "dock position defaults to bottom"
anarchy_dock position left >/dev/null
jq -e '.dock.position == "left" and .version == 1' "$home/.config/anarchy/shell.json" >/dev/null ||
  fail "dock position is saved" "$(cat "$home/.config/anarchy/shell.json")"
[[ $(anarchy_dock position) == "left" ]] || fail "dock position reads back"
if anarchy_dock position diagonal 2>/dev/null; then
  fail "dock position rejects anything but top, bottom, left, and right"
fi
pass "dock position is set and read through anarchy-dock"

[[ $(anarchy_dock visibility) == "first-app" ]] || fail "dock visibility defaults to first-app"
anarchy_dock visibility always >/dev/null
jq -e '.dock.visibility == "always"' "$home/.config/anarchy/shell.json" >/dev/null ||
  fail "dock visibility is saved" "$(cat "$home/.config/anarchy/shell.json")"
[[ $(anarchy_dock visibility) == "always" ]] || fail "dock visibility reads back"
anarchy_dock toggle >/dev/null
[[ $(anarchy_dock visibility) == "off" ]] || fail "toggle turns the dock off"
anarchy_dock toggle >/dev/null
[[ $(anarchy_dock visibility) == "always" ]] || fail "toggle brings the dock back the way it was" "$(anarchy_dock visibility)"
if anarchy_dock visibility sometimes 2>/dev/null; then
  fail "dock visibility rejects anything but always, first-app, hidden, and off"
fi
anarchy_dock visibility first-app >/dev/null

jq 'del(.dock.background) | .dock.backdrop = false' "$home/.config/anarchy/shell.json" >"$TMPDIR/shell.json" && mv "$TMPDIR/shell.json" "$home/.config/anarchy/shell.json"
[[ $(anarchy_dock background) == "none" ]] || fail "a dock whose backdrop was turned off stays clear"
jq 'del(.dock.backdrop)' "$home/.config/anarchy/shell.json" >"$TMPDIR/shell.json" && mv "$TMPDIR/shell.json" "$home/.config/anarchy/shell.json"
[[ $(anarchy_dock background) == "auto" ]] || fail "a dock that never chose a background is auto"
jq '.dock.backdrop = true' "$home/.config/anarchy/shell.json" >"$TMPDIR/shell.json" && mv "$TMPDIR/shell.json" "$home/.config/anarchy/shell.json"
[[ $(anarchy_dock background) == "glassy" ]] || fail "a dock whose backdrop was turned on stays glassy"
anarchy_dock background none >/dev/null
[[ $(anarchy_dock background) == "none" ]] || fail "dock background turns clear and reads back"
if anarchy_dock background fog 2>/dev/null; then
  fail "dock background rejects anything but auto, glassy, opaque, and none"
fi
anarchy_dock background glassy >/dev/null
[[ -f $home/state/anarchy/toggles/hypr/dock-glassy.lua ]] || fail "a glassy dock turns on Hyprland's blur behind it, where Hyprland reads it"
anarchy_dock background opaque >/dev/null
[[ ! -f $home/state/anarchy/toggles/hypr/dock-glassy.lua ]] || fail "a solid dock needs no blur behind it"
anarchy_dock background auto >/dev/null
[[ -f $home/state/anarchy/toggles/hypr/dock-glassy.lua ]] || fail "an auto dock has its blur ready"
anarchy_dock background none >/dev/null
[[ ! -f $home/state/anarchy/toggles/hypr/dock-glassy.lua ]] || fail "a clear dock turns the blur behind it off"
jq 'del(.dock.background)' "$home/.config/anarchy/shell.json" >"$TMPDIR/shell.json" && mv "$TMPDIR/shell.json" "$home/.config/anarchy/shell.json"
anarchy_dock sync-glass
[[ -f $home/state/anarchy/toggles/hypr/dock-glassy.lua ]] || fail "syncing a dock that never chose a background turns its blur on"
jq '.dock.background = "none"' "$home/.config/anarchy/shell.json" >"$TMPDIR/shell.json" && mv "$TMPDIR/shell.json" "$home/.config/anarchy/shell.json"
anarchy_dock sync-glass
[[ ! -f $home/state/anarchy/toggles/hypr/dock-glassy.lua ]] || fail "syncing a hand-edited clear dock turns its blur off"
anarchy_dock background glassy >/dev/null
jq '.dock.visibility = "off"' "$home/.config/anarchy/shell.json" >"$TMPDIR/shell.json" && mv "$TMPDIR/shell.json" "$home/.config/anarchy/shell.json"
anarchy_dock sync-glass
[[ ! -f $home/state/anarchy/toggles/hypr/dock-glassy.lua ]] || fail "a dock turned off leaves Hyprland's blur off"
jq '.dock.visibility = "first-app"' "$home/.config/anarchy/shell.json" >"$TMPDIR/shell.json" && mv "$TMPDIR/shell.json" "$home/.config/anarchy/shell.json"
anarchy_dock sync-glass
[[ -f $home/state/anarchy/toggles/hypr/dock-glassy.lua ]] || fail "a glassy dock turned back on gets its blur back"
cp "$home/.config/anarchy/shell.json" "$TMPDIR/good.json" && echo '{' >"$home/.config/anarchy/shell.json"
anarchy_dock sync-glass 2>/dev/null && fail "syncing an unreadable shell.json reports the failure"
[[ -f $home/state/anarchy/toggles/hypr/dock-glassy.lua ]] || fail "syncing an unreadable shell.json leaves the blur as it was"
mv "$TMPDIR/good.json" "$home/.config/anarchy/shell.json"
anarchy_dock background none >/dev/null
pass "dock visibility is set and read through anarchy-dock"

[[ $(anarchy_dock trash) == "on" ]] || fail "the dock's trash is on until it is turned off"
anarchy_dock trash off >/dev/null
[[ $(anarchy_dock trash) == "off" && $(jq -c '.dock.trash' "$home/.config/anarchy/shell.json") == "false" ]] || fail "the dock's trash turns off" "$(cat "$home/.config/anarchy/shell.json")"
if anarchy_dock trash maybe 2>/dev/null; then
  fail "a dock switch rejects anything but on and off"
fi
anarchy_dock trash on >/dev/null
[[ $(anarchy_dock trash) == "on" ]] || fail "the dock's trash turns back on"
pass "parts of the dock turn on and off through anarchy-dock"

[[ $(anarchy_dock size) == "100" && $(anarchy_dock magnification) == "115" ]] || fail "the dock's sizes have their defaults"
anarchy_dock size 75 >/dev/null
[[ $(anarchy_dock size) == "75" && $(anarchy_dock magnification) == "115" ]] || fail "the dock's size is saved by itself"
for size in 49 201 big 075; do
  if anarchy_dock size "$size" 2>/dev/null; then
    fail "the dock's size rejects $size"
  fi
done
anarchy_dock size 100 >/dev/null
pass "the dock's sizes are set within bounds through anarchy-dock"

default_pins=$(jq -r '.dock.pinned[]' "$ROOT/config/anarchy/shell.json" | paste -sd " ")
[[ -n $default_pins && $(anarchy_dock pinned | paste -sd " ") == "$default_pins" ]] || fail "dock pins start from the defaults"
anarchy_dock unpin spotify >/dev/null
anarchy_dock pin com.example.App.desktop >/dev/null
anarchy_dock pin com.example.App >/dev/null
jq -e '
  .dock.pinned[-1] == "com.example.App" and
  (.dock.pinned | index("spotify")) == null and
  (.dock.pinned | map(select(. == "com.example.App")) | length) == 1 and
  .dock.position == "left"
' "$home/.config/anarchy/shell.json" >/dev/null ||
  fail "dock pins and unpins apps once each" "$(cat "$home/.config/anarchy/shell.json")"
pass "dock pins and unpins apps through anarchy-dock"

anarchy_dock pinned signal chromium.desktop signal >/dev/null
[[ $(anarchy_dock pinned | paste -sd ' ') == "signal chromium" ]] ||
  fail "dock pin order is set in one go" "$(cat "$home/.config/anarchy/shell.json")"
pass "dock pin order is set through anarchy-dock pinned"

(
  home="$TMPDIR/sparse-home"
  mkdir -p "$home/.config/anarchy"
  config="$home/.config/anarchy/shell.json"
  printf '%s\n' '{"version":1,"dock":{"pinned":["foot"]}}' >"$config"

  anarchy_dock pin signal >/dev/null
  jq -e '.dock.pinned == ["foot", "signal"] and (has("bar") | not)' "$config" >/dev/null ||
    fail "pinning keeps the shell's fallback bar" "$(cat "$config")"
  anarchy_dock position left >/dev/null
  jq -e '.dock.position == "left" and (has("bar") | not)' "$config" >/dev/null ||
    fail "moving the dock keeps the shell's fallback bar" "$(cat "$config")"
)
pass "dock edits keep the shell's fallback bar"

dotfiles="$TMPDIR/dotfiles"
mkdir -p "$dotfiles"
mv "$home/.config/anarchy/shell.json" "$dotfiles/shell.json"
ln -s "$dotfiles/shell.json" "$home/.config/anarchy/shell.json"
anarchy_dock position right >/dev/null
[[ -L $home/.config/anarchy/shell.json ]] || fail "a linked shell.json stays a link"
jq -e '.dock.position == "right"' "$dotfiles/shell.json" >/dev/null ||
  fail "a linked shell.json is written where it points" "$(cat "$dotfiles/shell.json")"
rm "$home/.config/anarchy/shell.json"
mv "$dotfiles/shell.json" "$home/.config/anarchy/shell.json"
pass "dock settings write through a linked shell.json"

anarchy_dock visibility always >/dev/null
HOME="$home" PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_PATH="$ROOT" anarchy-refresh-dock >/dev/null
jq -e --slurpfile defaults "$ROOT/config/anarchy/shell.json" '.dock == $defaults[0].dock' "$home/.config/anarchy/shell.json" >/dev/null ||
  fail "dock refresh restores the default dock" "$(cat "$home/.config/anarchy/shell.json")"
[[ $(anarchy_dock position) == "bottom" && $(anarchy_dock visibility) == "first-app" && $(anarchy_dock pinned | paste -sd " ") == "$default_pins" ]] ||
  fail "dock refresh restores position, visibility, and pins"
compgen -G "$home/.config/anarchy/shell.json.bak.*" >/dev/null || fail "dock refresh backs up the previous shell.json"
pass "dock settings and pins are restored through anarchy-refresh-dock"

# Minimizing moves a window to the dock's hidden workspace without following
# it, then focuses the workspace it left, so the next window opens there and
# not beside the minimized one.
cat >"$mock_bin/hyprctl" <<STUB
#!/bin/bash
case "\$1" in
  clients) printf '[{"address":"0xabc","workspace":{"id":3}}]\n' ;;
  activewindow) printf '{"address":"0xdef","workspace":{"id":5}}\n' ;;
  dispatch) printf '%s\n' "\$2" >>"$TMPDIR/hyprctl.log" ;;
  eval) printf 'eval %s\n' "\$2" | paste -sd ' ' >>"$TMPDIR/hyprctl.log" ;;
esac
STUB
chmod +x "$mock_bin/hyprctl"
minimize() { HOME="$home" PATH="$mock_bin:$ROOT/bin:$PATH" anarchy-hyprland-window-minimize "$@"; }

focuses_workspace_last() {
  local workspace=$1
  [[ $(tail -1 "$TMPDIR/hyprctl.log") == "eval "*"hl.dsp.focus({ workspace = \"$workspace\" })"* ]]
}

minimize 0xabc
grep -qxF 'hl.dsp.window.tag({ tag = "+anarchy-minimized-from-3", window = "address:0xabc" })' "$TMPDIR/hyprctl.log" ||
  fail "minimize remembers the workspace the window left" "$(cat "$TMPDIR/hyprctl.log")"
grep -qxF 'hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = "address:0xabc" })' "$TMPDIR/hyprctl.log" ||
  fail "minimize moves the window to the dock's hidden workspace" "$(cat "$TMPDIR/hyprctl.log")"
focuses_workspace_last 3 ||
  fail "minimize focuses the workspace the window left" "$(cat "$TMPDIR/hyprctl.log")"
: >"$TMPDIR/hyprctl.log"
minimize
grep -qF 'hl.dsp.window.tag({ tag = "+anarchy-minimized-from-5", window = "address:0xdef" })' "$TMPDIR/hyprctl.log" &&
  grep -qxF 'hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = "address:0xdef" })' "$TMPDIR/hyprctl.log" &&
  focuses_workspace_last 5 ||
  fail "minimize takes the active window when given none" "$(cat "$TMPDIR/hyprctl.log")"
pass "minimize sends a window to the dock and keeps focus on its workspace"

cat >"$mock_bin/hyprctl" <<STUB
#!/bin/bash
case "\$1" in
  clients) printf '[{"address":"0xabc","workspace":{"id":7},"tags":["anarchy-minimized-from-3"]}]\n' ;;
  dispatch) printf '%s\n' "\$2" >>"$TMPDIR/hyprctl.log" ;;
esac
STUB
: >"$TMPDIR/hyprctl.log"
minimize 0xabc
grep -qxF 'hl.dsp.window.tag({ tag = "-anarchy-minimized-from-3", window = "address:0xabc" })' "$TMPDIR/hyprctl.log" ||
  fail "minimize forgets the previous workspace" "$(cat "$TMPDIR/hyprctl.log")"
grep -qxF 'hl.dsp.window.tag({ tag = "+anarchy-minimized-from-7", window = "address:0xabc" })' "$TMPDIR/hyprctl.log" ||
  fail "minimize remembers the workspace it leaves this time" "$(cat "$TMPDIR/hyprctl.log")"
pass "minimize remembers only the workspace the window is leaving"

# With the dock off there is nowhere to bring a window back from, so nothing is
# minimized.
cat >"$mock_bin/hyprctl" <<STUB
#!/bin/bash
case "\$1" in
  activewindow) printf '{"address":"0x999","workspace":{"id":9}}\n' ;;
  dispatch) printf '%s\n' "\$2" >>"$TMPDIR/hyprctl.log" ;;
esac
STUB
: >"$TMPDIR/hyprctl.log"
minimize
grep -qxF 'hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = "address:0x999" })' "$TMPDIR/hyprctl.log" ||
  fail "minimize sends a window to the dock while it is on" "$(cat "$TMPDIR/hyprctl.log")"
anarchy_dock visibility off >/dev/null
: >"$TMPDIR/hyprctl.log"
minimize
[[ ! -s $TMPDIR/hyprctl.log ]] || fail "minimize leaves windows alone while the dock is off" "$(cat "$TMPDIR/hyprctl.log")"
anarchy_dock visibility first-app >/dev/null
pass "minimize works only while the dock is on"

cat >"$mock_bin/hyprctl" <<STUB
#!/bin/bash
case "\$1" in
  clients) printf '[{"address":"0xabc","workspace":{"name":"special:minimized"},"tags":["anarchy-minimized-from-3"]},{"address":"0xdef","workspace":{"name":"2"},"tags":[]}]\n' ;;
  dispatch) printf '%s\n' "\$2" >>"$TMPDIR/hyprctl.log" ;;
esac
STUB
: >"$TMPDIR/hyprctl.log"
anarchy_dock visibility off >/dev/null
[[ $(cat "$TMPDIR/hyprctl.log") == 'hl.dsp.window.move({ workspace = "3", follow = false, window = "address:0xabc" })' ]] ||
  fail "turning the dock off returns minimized windows to their workspaces" "$(cat "$TMPDIR/hyprctl.log")"
anarchy_dock visibility first-app >/dev/null
pass "turning the dock off brings minimized windows back"

require_quickshell "app grid context menu test"
qml_fixture_scratch
trap 'qml_fixture_cleanup; rm -rf "$TMPDIR"' EXIT
run_qml_fixture dock-menu "clicking another app dismisses the open context menu without launching" Ui Commons
run_qml_fixture launch-panel "a bar panel opening ends the launch OSD and the dock pulse" Ui Commons

# Smart hide: Hyprland tells the shell when the active window is where the dock
# stands, only when that changes, and stops looking with nothing to dodge.
(cd "$ROOT" && lua - <<'LUA') || fail "Hyprland tells a smart dock when to make way"
local events, enabled, tick, timeout = {}, nil, nil, nil
local ws = { id = 1, name = "1" }
local pad = { id = -98, name = "special:scratchpad" }
local monitor = { focused = true, active_workspace = ws }
local active
local function window(on, x, y)
  return { address = "0x1", workspace = on, at = { x = x, y = y }, size = { x = 100, y = 100 } }
end
o = {}
hl = {
  on = function() end,
  get_active_window = function() return active end,
  get_monitor = function() return monitor end,
  dsp = { event = function(text) return text end },
  dispatch = function(text) events[#events + 1] = text end,
  timer = function(callback, options)
    tick = callback
    timeout = options.timeout
    return { set_enabled = function(_, on) enabled = on end, set_timeout = function(_, ms) timeout = ms end }
  end,
}
dofile("default/hypr/dock-dodge.lua")
local function expect(what, state)
  local got = table.concat(events, " ")
  events = {}
  local want = state and "anarchy-dock-dodge,DP-1," .. state or ""
  assert(got == want, what .. ": wanted '" .. want .. "', got '" .. got .. "'")
end

active = window(ws, 0, 0)
o.dodge_dock({ ["DP-1"] = { x = 200, y = 200, width = 300, height = 50 } })
expect("a window clear of the dock", "1,0")
for _ = 1, 20 do tick() end
local resting = timeout
active.at = { x = 100, y = 150 }
tick()
assert(timeout < resting, "a moving window is looked at more often than one at rest")
expect("a window that only meets the dock's edge", nil)
active.at = { x = 150, y = 150 }
tick()
expect("a window dragged over the dock", "1,1")
tick()
expect("a window still over it", nil)
active.workspace = pad
tick()
expect("a window sent to the closed scratchpad", "1,0")
assert(not enabled, "nothing to dodge, nothing to look at")
monitor.active_special_workspace = pad
tick()
expect("the scratchpad opened", "1,1")
monitor.active_special_workspace = nil
monitor.active_workspace = { id = 2, name = "2", last_window = window(nil, 200, 200) }
tick()
expect("a workspace about to focus its last window", "2,1")
monitor.focused = false
tick()
expect("focus on another monitor", "2,0")
o.dodge_dock({})
tick()
expect("a dock that no longer dodges", nil)
LUA
pass "Hyprland tells a smart dock when to make way"
