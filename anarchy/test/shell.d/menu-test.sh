#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

run_node_test <<'JS'
const fs = require('fs')
const menu = requireFromRoot('shell/plugins/menu/MenuModel.js')
const defaultMenuJsonc = fs.readFileSync(path.join(root, 'default/anarchy/anarchy-menu.jsonc'), 'utf8')

assertDeepEqual(
  menu.summonAction("anarchy-shell shell summon anarchy.speedtest"),
  { id: 'anarchy.speedtest', payload: '{}' },
  'menu runs a bare summon action in-process'
)
assertDeepEqual(
  menu.summonAction(`anarchy-shell shell summon anarchy.image-picker '{"source":"themes"}'`),
  { id: 'anarchy.image-picker', payload: '{"source":"themes"}' },
  'menu keeps a single-quoted summon payload'
)
assertEqual(menu.summonAction("anarchy-shell shell summon anarchy.speedtest && echo done"), null, 'menu leaves compound summon commands to bash')
assertEqual(menu.summonAction(`anarchy-shell shell summon anarchy.x "$(id)"`), null, 'menu leaves shell-expanded payloads to bash')
assertEqual(menu.summonAction("anarchy-theme-set nord"), null, 'menu leaves ordinary actions to bash')

const parsed = menu.parseMenuJsonc(`
{
  // comment
  "items": {
    "root": { "label": "Go" },
    "style": { "label": "Style" },
    "style.theme": {
      "label": "Themes",
      "aliases": "theme",
      "description": "appearance colors",
      "action": "anarchy-theme-set",
      "confirm": { "message": "Sure?" }
    },
  },
}
`)

assertEqual(parsed.length, 3, 'menu parses JSONC with comments and trailing commas')
assertDeepEqual(
  parsed.find(item => item.id === 'style.theme'),
  {
    id: 'style.theme',
    declared: { label: 'Themes', aliases: 'theme', description: 'appearance colors', action: 'anarchy-theme-set', confirm: { message: 'Sure?' } },
    parent: 'style',
    kind: 'action',
    icon: '',
    iconFont: '',
    offIcon: '',
    offIconFont: '',
    label: 'Themes',
    title: '',
    target: '',
    description: 'appearance colors',
    action: 'anarchy-theme-set',
    confirm: { message: 'Sure?', button: '' },
    provider: '',
    aliases: ['theme'],
    searchTerms: [],
    when: '',
    checked: '',
    disabled: '',
    switchedOn: '',
    alt: '',
    ctrl: '',
    important: false,
    localSearch: false,
    belowList: false,
    experimental: false,
    searchOnly: false
  },
  'menu normalizes parsed items'
)

// A watched file read mid-write must keep the rows already there, never
// replace them with nothing, or the menu opens empty until the shell restarts.
const shippedMenu = fs.readFileSync(path.join(root, 'default/anarchy/anarchy-menu.jsonc'), 'utf8')
const goodRows = menu.parseMenuJsonc(shippedMenu)
assert(goodRows.length > 0, 'menu reads the shipped file')
assertEqual(menu.keepMenuRows(goodRows, shippedMenu.slice(0, Math.floor(shippedMenu.length / 2)), true), goodRows, 'menu keeps its rows when the shipped file is read half-written')
assertEqual(menu.keepMenuRows(goodRows, '', true), goodRows, 'menu keeps its rows when the shipped file is read empty')
assertEqual(menu.keepMenuRows(goodRows, '[]', true), goodRows, 'menu keeps its rows when the shipped file reads as something other than a menu')
assertDeepEqual(menu.keepMenuRows(goodRows, '{"items": {"root": {"label": "Go"}}}', true).map(item => item.id), ['root'], 'menu takes the finished file once it reads whole')
assertDeepEqual(menu.keepMenuRows([], shippedMenu, true), goodRows, 'menu takes the shipped file on its first whole read')
const userRows = menu.parseMenuJsonc('{"tools": {"label": "Tools"}}')
assertEqual(menu.keepMenuRows(userRows, '{"tools": {', false), userRows, 'menu keeps the user extension while it is read half-saved')
assertDeepEqual(menu.keepMenuRows(userRows, '// all commented out\n', false), [], 'menu drops the user extension once it is emptied')

const user = [
  menu.normalizeItem('style.theme', { label: 'Theme picker', aliases: ['theme', 'colors'], action: 'custom-theme' }),
  menu.normalizeItem('tools', { label: 'Tools' })
]
const merged = menu.mergeMenuSources(parsed, user)
assertEqual(merged.items['style.theme'].label, 'Theme picker', 'menu user entries override default entries')
assertEqual(merged.items['style.theme'].order, 2, 'menu preserves original order on override')
assert(merged.items.root, 'menu injects root when merging sources')

// A user entry replaces only what it writes, or renaming a row would leave it
// with nothing to run.
const shippedRow = menu.normalizeItem('row', { icon: 'A', iconFont: 'anarchy', label: 'Row', when: 'has-row', action: 'run-row' })
const overridden = fields => {
  const row = menu.mergeMenuSources([shippedRow], [menu.normalizeItem('row', fields)]).items.row
  return [row.label, row.icon, row.iconFont, row.when, row.kind, row.action, row.target].join('|')
}
assertDeepEqual(
  [{ label: 'Mine' }, { icon: 'B' }, { when: 'false' }, { target: 'apps' }].map(overridden),
  ['Mine|A|anarchy|has-row|action|run-row|', 'Row|B||has-row|action|run-row|', 'Row|A|anarchy|false|action|run-row|', 'Row|A|anarchy|has-row|link||apps'],
  'menu user entries replace only the fields they declare'
)

assertEqual(menu.slugify('Power Saver!'), 'power-saver', 'menu slugifies provider rows')
assertEqual(menu.pathFor(merged.items, 'style.theme'), 'Style › Theme picker', 'menu builds item paths')
assertEqual(menu.parentPathFor(merged.items, 'style.theme'), 'Style', 'menu builds parent paths')
assert(menu.isDescendantOf(merged.items, 'style.theme', 'style'), 'menu detects descendants')
assertEqual(menu.childCount(merged.items, merged.itemOrder, 'style'), 1, 'menu counts children')
assertEqual(menu.labelFor({ id: 'style.theme', label: 'Theme', checked: 'cmd' }, { 'style.theme': true }), 'Theme ✓', 'menu appends checked marker')
assertEqual(menu.labelFor({ id: 'install.browser.zen', label: 'Zen', disabled: 'cmd' }, {}, { 'install.browser.zen': true }), 'Zen ✓', 'menu marks a disabled row as something you already have')
assertEqual(menu.labelFor({ id: 'install.browser.zen', label: 'Zen', disabled: 'cmd' }, {}, { 'install.browser.zen': false }), 'Zen', 'menu leaves an uninstalled row unmarked')

const visibilityItems = {
  hardware: menu.normalizeItem('hardware', { label: 'Hardware' }),
  laptop: menu.normalizeItem('hardware.laptop', { label: 'Laptop', when: 'is-laptop', action: 'toggle-laptop' }),
  nested: menu.normalizeItem('nested', { label: 'Nested' }),
  branch: menu.normalizeItem('nested.branch', { label: 'Branch' }),
  leaf: menu.normalizeItem('nested.branch.leaf', { label: 'Leaf', when: 'has-leaf', action: 'run-leaf' }),
  dynamic: menu.normalizeItem('dynamic', { label: 'Dynamic', provider: 'items' })
}
const visibilityOrder = Object.keys(visibilityItems)
assert(!menu.isVisible(visibilityItems, visibilityOrder, { 'hardware.laptop': false }, visibilityItems.hardware), 'menu hides a submenu with no visible children')
assert(menu.isVisible(visibilityItems, visibilityOrder, { 'hardware.laptop': true }, visibilityItems.hardware), 'menu shows a submenu with a visible child')
assert(!menu.isVisible(visibilityItems, visibilityOrder, { 'nested.branch.leaf': false }, visibilityItems.nested), 'menu hides recursively empty submenus')
assert(menu.isVisible(visibilityItems, visibilityOrder, {}, visibilityItems.dynamic), 'menu keeps provider-backed submenus visible')

// `disabled:` is the softer guard: the row stays listed and only loses the
// cursor, which is how an already-installed app keeps its place in Install.
const installed = menu.normalizeItem('install.browser.zen', { label: 'Zen', disabled: 'anarchy-pkg-present zen-browser-bin', action: 'install-zen' })
assert(menu.isVisible({ 'install.browser.zen': installed }, ['install.browser.zen'], { 'install.browser.zen': false }, installed), 'menu keeps a disabled row visible')
assert(menu.isDisabled({ 'install.browser.zen': true }, installed), 'menu disables a row whose disabled: succeeded')
assert(!menu.isDisabled({ 'install.browser.zen': false }, installed), 'menu leaves a row selectable when its disabled: failed')
assert(!menu.isDisabled({ 'install.browser.zen': true }, visibilityItems.laptop), 'menu never disables a row that declares no disabled:')

// `alt:` and `ctrl:` swap a row for another entry while Alt or Ctrl is held,
// unless that entry's own guards rule it out on this machine.
const altItems = {
  'system.reboot': menu.normalizeItem('system.reboot', { label: 'Reboot', alt: 'system.firmware', ctrl: 'system.tiny', action: 'reboot' }),
  'system.firmware': menu.normalizeItem('system.firmware', { label: 'Reboot to BIOS', when: 'uefi', disabled: 'busy', action: 'firmware' }),
  'system.tiny': menu.normalizeItem('system.tiny', { label: 'Reboot into Tiny', action: 'tiny' }),
  'system.lock': menu.normalizeItem('system.lock', { label: 'Lock', alt: 'system', action: 'lock' }),
  system: menu.normalizeItem('system', { label: 'System' })
}
assertEqual(menu.altVariant(altItems, { 'system.firmware': true }, {}, altItems['system.reboot']).id, 'system.firmware', 'menu swaps a row for its alt stand-in')
assertEqual(menu.altVariant(altItems, {}, {}, altItems['system.reboot'], 'ctrl').id, 'system.tiny', 'menu swaps a row for its ctrl stand-in')
assertEqual(menu.altVariant(altItems, { 'system.firmware': false }, {}, altItems['system.reboot']), null, 'menu keeps the row when the stand-in is guarded out')
assertEqual(menu.altVariant(altItems, { 'system.firmware': true }, { 'system.firmware': true }, altItems['system.reboot']), null, 'menu keeps the row when the stand-in is disabled')
assertEqual(menu.altVariant(altItems, {}, {}, altItems['system.lock']), null, 'menu only swaps a row for an action')
{
  const zen = menu.normalizeItem('remove.browser.zen', { label: 'Zen', action: 'anarchy-software-progress remove zen' })
  const variant = menu.altVariant({}, {}, {}, zen, 'ctrl')
  assertEqual([variant.id, variant.label, variant.terminal, variant.action].join('|'), 'remove.browser.zen|Zen|true|anarchy-software-progress --terminal remove zen', 'menu runs software rows in a terminal with Ctrl')
  assertEqual(menu.altVariant({}, {}, {}, zen, 'alt'), null, 'menu leaves software rows alone with Alt')
}
assertDeepEqual(menu.altVariantIds(altItems, Object.keys(altItems)), { 'system.firmware': true, 'system.tiny': true }, 'menu hides only entries that can stand in for another row')
assert(
  menu.displayRow({ 'install.browser.zen': installed }, ['install.browser.zen'], {}, { 'install.browser.zen': true }, installed, '', 0).disabled,
  'menu display rows carry their disabled state'
)

const entry = merged.items['style.theme']
assert(menu.matchesQuery(merged.items, entry, 'theme', true), 'menu matches labels and aliases')
assert(menu.matchesQuery(merged.items, entry, 'colors', true), 'menu matches aliases')
assert(!menu.matchesQuery(merged.items, entry, 'missing', true), 'menu rejects missing terms')
assert(!menu.matchesQuery(merged.items, entry, 'theme', false), 'menu hides invisible matches')
assert(menu.searchScore(merged.items, entry, 'theme') < menu.searchScore(merged.items, entry, 'appearance'), 'menu scores name matches above description matches')

const localItem = menu.normalizeItem('appearance.background.loops.auto', { label: 'Auto', localSearch: true, action: 'anarchy-theme-bg-loops auto' })
assert(!menu.matchesQuery({}, localItem, 'auto', true), 'localSearch entries do not match without an active submenu')
assert(!menu.matchesQuery({}, localItem, 'auto', true, 'root'), 'localSearch entries stay out of root search')
assert(!menu.matchesQuery({}, localItem, 'auto', true, 'appearance.background'), 'localSearch entries stay out of ancestor search')
assert(menu.matchesQuery({}, localItem, 'auto', true, 'appearance.background.loops'), 'localSearch entries still match inside their own submenu')

assertDeepEqual(
  menu.displayRow(merged.items, merged.itemOrder, {}, {}, entry, 'Style', 12, 'search'),
  {
    itemId: 'style.theme',
    disabled: false,
    kind: 'action',
    icon: '',
    iconFont: '',
    switchState: '',
    experimental: false,
    opensSettings: false,
    appIcon: '',
    appId: '',
    label: 'Theme picker',
    target: 'style.theme',
    detail: 'Style',
    path: 'Style › Theme picker',
    childCount: 0,
    action: 'custom-theme',
    provider: '',
    score: 12,
    section: 'search'
  },
  'menu builds display rows'
)

// A switch says how it is now, and nothing until its condition is answered.
const light = menu.normalizeItem('toggle.light', { icon: 'moon', offIcon: 'sun', offIconFont: 'anarchy', label: 'Light', switch: 'true', action: 'flip' })
assertDeepEqual(
  [{ 'toggle.light': true }, { 'toggle.light': false }, {}].map(results => {
    const row = menu.displayRow({ 'toggle.light': light }, ['toggle.light'], {}, {}, light, '', 0, '', results)
    return [row.switchState, row.icon, row.iconFont].join('|')
  }),
  ['on|moon|', 'off|sun|anarchy', '|moon|'],
  'menu shows a switch as on or off with the matching icon'
)

const defaultItems = menu.parseMenuJsonc(defaultMenuJsonc)
const defaultById = Object.fromEntries(defaultItems.map(item => [item.id, item]))

// Needs the real menu: app rows sort after all menu items, and only at that
// item count does the order tiebreak alone bury an installed app.
const rankBase = menu.mergeMenuSources(defaultItems, [])
const ranked = menu.mergeAppRows(rankBase.items, rankBase.itemOrder, [
  { id: 'apps.brave', parent: 'apps', kind: 'app', label: 'Brave', description: '', aliases: [] },
  { id: 'apps.fontforge', parent: 'apps', kind: 'app', label: 'FontForge', description: '', aliases: [] },
  { id: 'apps.zen', parent: 'apps', kind: 'app', label: 'Zen Browser', description: '', aliases: [] },
  { id: 'apps.edge', parent: 'apps', kind: 'app', label: 'Microsoft Edge', description: '', aliases: [] },
  { id: 'apps.evince', parent: 'apps', kind: 'app', label: 'Document Viewer', description: '', aliases: [] },
  { id: 'apps.vim', parent: 'apps', kind: 'app', label: 'Vim', description: '', aliases: [] },
  { id: 'apps.studio', parent: 'apps', kind: 'app', label: 'Theme Studio', description: '', aliases: [] },
  { id: 'apps.palettes', parent: 'apps', kind: 'app', label: 'Palettes', description: '', aliases: ['theme'] },
  { id: 'apps.browser', parent: 'apps', kind: 'app', label: 'Browser', description: '', aliases: [] }
])
const rankScore = (id, query) => menu.searchScore(ranked.items, ranked.items[id], query)
assert(
  ['install.browser.brave', 'remove.browser.brave', 'setup.default.browser.brave'].every(
    id => rankScore('apps.brave', 'brave') < rankScore(id, 'brave')
  ),
  'menu ranks an installed app above menu entries matching the query equally well'
)
assert(
  ['install.browser.zen', 'remove.browser.zen', 'setup.default.browser.zen'].every(
    id => rankScore('apps.zen', 'zen') < rankScore(id, 'zen')
  ),
  'menu ranks an app matching the query as a whole word above exact-labeled menu entries'
)
assert(
  ['install.browser.edge', 'remove.browser.edge', 'setup.default.browser.edge'].every(
    id => rankScore('apps.edge', 'edg') < rankScore(id, 'edg')
  ),
  'menu ranks an app whose later name-word the query prefixes above a settings leaf with the same prefix'
)
assert(
  rankScore('apps.vim', 'vi') < rankScore('apps.evince', 'vi'),
  'menu keeps an app whose name starts with the query above one whose later word does'
)
assert(
  rankScore('appearance.font', 'font') < rankScore('apps.fontforge', 'font'),
  'menu keeps a better-matching menu entry above a weaker app match'
)
assert(
  rankScore('system.about', 'abou') < rankScore('appearance.about-text', 'abou'),
  'menu ranks a shallower equal match above a deeper submenu'
)
assert(
  rankScore('update.anarchy', 'omar') < rankScore('learn.anarchy', 'omar'),
  'menu ranks an important entry above an equal match'
)
assert(
  rankScore('apps.vim', 'vi') < menu.searchScore(ranked.items, { ...ranked.items['apps.evince'], important: true }, 'vi'),
  'menu keeps a better match above an important one'
)

assertDeepEqual(
  ['apps.palettes', 'appearance.themes', 'apps.studio', 'appearance.theme'].sort((a, b) => rankScore(a, 'theme') - rankScore(b, 'theme')),
  ['appearance.theme', 'apps.studio', 'appearance.themes', 'apps.palettes'],
  'menu ranks a picker near the top above an app that only contains its name, and a search name above an app keyword'
)
assert(
  rankScore('apps.browser', 'browser') < rankScore('install.browser', 'browser'),
  'menu ranks an app of exactly that name above a submenu'
)
for (const query of ['th', 'them'])
  assert(rankScore('appearance.theme', query) < rankScore('apps.studio', query), `menu keeps the picker first while "${query}" is being typed`)
const topResult = query => ranked.itemOrder
  .filter(id => menu.matchesQuery(ranked.items, ranked.items[id], query, true, 'root'))
  .sort((a, b) => rankScore(a, query) - rankScore(b, query))[0]
const everyday = {
  fonts: 'appearance.font',
  cursor: 'appearance.cursors',
  settings: 'setup',
  date: 'update.time',
  record: 'trigger.capture.screenrecord',
  'install app': 'install.webapp',
  'install apps': 'install.webapp',
  'formats units': 'setup.region',
  dock: 'appearance.dock',
  clock: 'appearance.clock',
  wallpaper: 'appearance.background',
  'lock screen': 'system.lock',
  bluetooth: 'setup.hardware.bluetooth',
  volume: 'setup.hardware.audio',
  monitor: 'setup.hardware.display',
  brightness: 'setup.hardware.display',
  battery: 'setup.hardware.power',
  wifi: 'setup.network.wifi',
  'restart bluetooth': 'update.hardware.bluetooth',
  'color picker': 'trigger.capture.color',
  'do not disturb': 'trigger.toggle.notifications',
  'hide dock': 'appearance.show-dock',
  'allow sleep': 'trigger.toggle.idle-lock',
  'nightlight off': 'trigger.toggle.nightlight',
  'animations on': 'appearance.animations'
}
assertDeepEqual(Object.fromEntries(Object.keys(everyday).map(query => [query, topResult(query)])), everyday, 'menu search answers everyday words with the row meant')
assert(rankScore('install.webapp', 'install app') < rankScore('appearance.themes', 'install app'), 'a search name outranks a parent that only starts with the word')

// Search by path: the submenus above a row are part of its name.
const pathResults = (query, active = 'root') => ranked.itemOrder
  .filter(id => menu.matchesQuery(ranked.items, ranked.items[id], query, true, active))
  .sort((a, b) => rankScore(a, query) - rankScore(b, query))
const pathJumps = {
  'install steam': 'install.gaming.steam',
  'steam install': 'install.gaming.steam',
  'install ste': 'install.gaming.steam',
  'remove steam': 'remove.gaming.steam',
  'install theme': 'appearance.themes',
  'choose icons': 'appearance.icons',
  'background loops': 'appearance.wallpapers',
  'bar position': 'appearance.menu-bar',
  'remove font': 'appearance.font.manage',
  'default browser': 'setup.default.browser',
  'dns cloudflare': 'setup.network.dns',
  'install': 'install'
}
assertDeepEqual(
  Object.fromEntries(Object.keys(pathJumps).map(query => [query, pathResults(query)[0]])),
  pathJumps,
  'menu search jumps to a row by any part of its path'
)
assert(rankScore('install.ai.cli.cursor', 'install cursor') < rankScore('install.editor.cursor', 'install cursor'), 'the exact label outranks a shallower match on the id alone')
assert(!pathResults('gaming').includes('install.gaming.steam'), 'menu search needs a term of the row itself, not only its path')
// A submenu is also found by its title, unless that only repeats a parent.
const titled = { id: 'dock.position', kind: 'menu', parent: 'dock', label: 'Position', title: 'Dockside' }
const titledItems = { dock: { id: 'dock', kind: 'menu', parent: 'root', label: 'Dock' }, 'dock.position': titled }
assert(menu.matchesQuery(titledItems, titled, 'dockside', true), 'menu finds a submenu by its title')
assert(menu.matchesQuery(titledItems, { id: 'dock.position.top', kind: 'action', parent: 'dock.position', label: 'Top' }, 'dockside top', true), 'menu finds a row by the title of its submenu')
assert(!menu.matchesQuery(titledItems, { ...titled, title: 'Dock Position' }, 'dock', true), 'menu does not list a submenu for a parent named in its title')
assert(!pathResults('install missing').length, 'menu search rejects terms found in neither the row nor its path')

// Routing: htop ships `Keywords=system;...`, which app rows carry as aliases.
// An installed app must never capture a menu route (SUPER+ESCAPE opens the
// `system` menu), while its keywords keep working for search.
const routed = menu.mergeAppRows(rankBase.items, rankBase.itemOrder, [
  { id: 'apps.htop', parent: 'apps', kind: 'app', label: 'Htop', description: 'Process Viewer', aliases: ['Process Viewer', 'system', 'process'] }
])
assertEqual(menu.resolveRoute(routed.items, routed.itemOrder, 'system'), 'system', 'menu routes an exact id even when an app keyword matches it')
assertEqual(menu.resolveRoute(routed.items, routed.itemOrder, 'process'), 'process', 'menu never routes to an app row through its keywords')
assertEqual(menu.resolveRoute(routed.items, routed.itemOrder, 'power-menu'), 'system', 'menu routes declared aliases to their item')
assertEqual(menu.resolveRoute(routed.items, routed.itemOrder, 'power_menu'), 'system', 'menu normalizes underscores in routes')
assertEqual(menu.resolveRoute(routed.items, routed.itemOrder, ''), 'root', 'menu routes empty input to root')
assertEqual(menu.resolveRoute(routed.items, routed.itemOrder, 'no-such-route'), 'no-such-route', 'menu falls through to the literal input')
assert(menu.matchesQuery(routed.items, routed.items['apps.htop'], 'system', true), 'menu still finds an app by its keywords in search')

// Style folded into Appearance; the old route still lands there.
assertEqual(menu.resolveRoute(routed.items, routed.itemOrder, 'style'), 'appearance', 'menu still routes style to Appearance')

// Super+Ctrl+O routes through the `toggle` alias (#15168): dropping it
// silently broke the shortcut, so pin the aliases and both routes.
assertDeepEqual(
  defaultById['trigger.toggle'].aliases,
  ['toggle', 'toggles'],
  'menu keeps the toggle aliases the shortcut routes through'
)
assertEqual(menu.resolveRoute(rankBase.items, rankBase.itemOrder, 'toggle'), 'trigger.toggle', 'menu routes toggle to the Toggle menu')
assertEqual(menu.resolveRoute(rankBase.items, rankBase.itemOrder, 'toggles'), 'trigger.toggle', 'menu routes toggles to the Toggle menu')
assertEqual(menu.resolveRoute(rankBase.items, rankBase.itemOrder, 'background'), 'appearance.background', 'menu still routes background directly to the background picker')
assertEqual(menu.resolveRoute(rankBase.items, rankBase.itemOrder, 'wallpaper'), 'appearance.background', 'menu still routes wallpaper directly to the background picker')
// What a search-only row leads to has to exist: Settings opens its first page
// for one it doesn't know, which would look like the menu lost the setting.
{
  const main = fs.readFileSync(path.join(root, '../den/src/Main.qml'), 'utf8')
  const pages = new Set([...main.matchAll(/^\s*\{ id: "([a-z]+)"/gm)].map(match => match[1]))
  for (const [, pane, page] of main.matchAll(/\{ pane: "([a-z]+)", page: "(\w+)"/g)) {
    const name = page.toLowerCase()
    pages.add(`${pane}/${name.startsWith(pane) ? name.slice(pane.length) : name}`)
  }
  const links = defaultItems.filter(item => menu.opensSettings(item.action))
  assert(links.length > 0 && pages.has('appearance/cursors'), 'menu test reads the pages Settings has')
  assertDeepEqual(links.filter(item => !pages.has(item.action.slice('den open '.length))).map(item => item.id), [], 'every link to Settings opens a page it has')
  assertDeepEqual(defaultItems.filter(item => item.searchOnly && !item.searchTerms.length).map(item => item.id), [], 'every row only search finds has words to find it by')
}

// Install rows dim what is already there through `disabled:` (docs/menu.md);
// hiding one on a presence check makes installed software vanish from the
// catalog it was installed from. Remove rows are the opposite.
const presenceCheck = /anarchy-(pkg|cmd)-(present|missing)|\.desktop\b/
assertDeepEqual(
  defaultItems.filter(item => item.id.startsWith('install.') && item.action && presenceCheck.test(item.when)).map(item => item.id),
  [],
  'menu never hides an Install row because the software is already there'
)
assert(
  defaultItems.filter(item => item.id.startsWith('remove.')).every(item => !item.disabled),
  'menu hides Remove rows rather than dimming them'
)

// Every Install row for catalog software has a Remove row with the same
// path running the matching remove, so nothing installed from the menu or
// Settings needs the CLI to take back off.
assertDeepEqual(
  defaultItems
    .filter(item => /(^|\.)install\./.test(item.id) && item.action)
    .map(item => {
      const installed = item.action.match(/anarchy-software-progress install (\S+)$/)
      if (!installed) return null
      const remove = defaultById[item.id.replace(/(^|\.)install\./, '$1remove.')]
      return remove && remove.action && remove.action === `anarchy-software-progress remove ${installed[1]}` ? null : item.id
    })
    .filter(Boolean),
  [],
  'every Install row for catalog software has a matching Remove row'
)

// Background loops default to auto, persist [loops] mode in pelt's loops.toml
// without touching config.toml.
{
  const os = require('os')
  const { execFileSync } = require('child_process')
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'bg-loops-'))
  const stubs = path.join(home, 'bin')
  fs.mkdirSync(stubs, { recursive: true })
  const peltLog = path.join(home, 'pelt.log')
  fs.writeFileSync(path.join(stubs, 'pelt'), `#!/bin/bash\nprintf '%s\\n' "$*" >>"${peltLog}"\n`, { mode: 0o755 })
  const env = { ...process.env, HOME: home, XDG_CONFIG_HOME: path.join(home, '.config'), ANARCHY_PATH: root, PATH: `${root}/bin:${stubs}:${process.env.PATH}` }
  const loopsConfig = path.join(home, '.config/pelt/loops.toml')
  const mode = () => execFileSync(path.join(root, 'bin/anarchy-theme-bg-loops'), [], { env, encoding: 'utf8' }).trim()

  assertEqual(mode(), 'auto', 'loops are auto when pelt loops.toml does not exist yet')

  execFileSync(path.join(root, 'bin/anarchy-theme-bg-loops'), ['off'], { env })
  assertEqual(mode(), 'off', 'loops are off after setting loops off')
  assertEqual(fs.readFileSync(loopsConfig, 'utf8'), '[loops]\nmode = "off"\n', 'setting loops off writes loops.toml')

  execFileSync(path.join(root, 'bin/anarchy-theme-bg-loops'), ['on'], { env })
  assertEqual(mode(), 'on', 'loops are on after setting loops on')
  assertEqual(fs.readFileSync(loopsConfig, 'utf8'), '[loops]\nmode = "on"\n', 'setting loops on updates loops.toml')

  execFileSync(path.join(root, 'bin/anarchy-theme-bg-loops'), ['auto'], { env })
  assertEqual(mode(), 'auto', 'loops are auto after setting loops auto')
  assert(!fs.existsSync(loopsConfig), 'setting loops auto removes loops.toml')

  const calls = fs.readFileSync(peltLog, 'utf8').trim().split('\n')
  assertDeepEqual(
    calls,
    ['reload-config', 'reload-config', 'reload-config'],
    'anarchy-theme-bg-loops reloads pelt config after each change'
  )
  fs.rmSync(home, { recursive: true, force: true })
}

// Something that is on or off is one row with a switch, not an -on row and an
// -off row that hide each other.
assertDeepEqual(
  defaultItems.map(item => item.id).filter(id => id.endsWith('-on') && defaultById[id.replace(/-on$/, '-off')]),
  [],
  'menu keeps every on/off switch in one row'
)

// GPU mode is a three-way choice, not a toggle pair: one submenu whose rows
// always show on hybrid hardware, the active mode checked and disabled.
{
  const gpuParent = defaultById['trigger.hardware.gpu-mode']
  assert(gpuParent && gpuParent.when && gpuParent.when.includes('anarchy-hw-hybrid-gpu'), 'GPU Mode parent shows on hybrid hardware')
  for (const mode of ['integrated', 'hybrid', 'smart']) {
    const row = defaultById[`trigger.hardware.gpu-mode.${mode}`]
    assert(row, `GPU Mode has a ${mode} row`)
    assert(row.checked && row.checked.includes(`--mode) == ${mode}`), `GPU Mode ${mode} row checks the active mode`)
    assert(row.disabled && row.disabled.includes(`--mode) == ${mode}`), `GPU Mode ${mode} row disables the active mode`)
    assert(row.action.endsWith(`anarchy-device-gpu-hybrid --notify ${mode}`), `GPU Mode ${mode} row switches to ${mode}`)
  }
}

// App rows are rebuilt from scratch on every desktop-entry rescan. The merge
// must be idempotent and must never carry an orphan id forward, or a single
// lost write turns into an app listed twice (and thrice, and so on).
const nonAppItems = {
  root: { id: 'root', kind: 'menu', label: 'Go' },
  apps: { id: 'apps', kind: 'menu', label: 'Apps', provider: 'apps' }
}
const nonAppOrder = ['root', 'apps']
const appRowsFor = ids => ids.map(id => ({ id: `apps.${id}`, kind: 'app', parent: 'apps', label: id, appId: id }))

const firstMerge = menu.mergeAppRows(nonAppItems, nonAppOrder, appRowsFor(['alacritty', 'youtube']))
assert(
  firstMerge.itemOrder.join(',') === 'root,apps,apps.alacritty,apps.youtube',
  'app merge appends app rows after the static menu items'
)

const secondMerge = menu.mergeAppRows(firstMerge.items, firstMerge.itemOrder, appRowsFor(['alacritty', 'youtube']))
assert(
  secondMerge.itemOrder.join(',') === 'root,apps,apps.alacritty,apps.youtube',
  'repeating the app merge with the same entries does not duplicate rows'
)

assert(
  menu.mergeAppRows(secondMerge.items, secondMerge.itemOrder, appRowsFor(['alacritty'])).itemOrder.join(',')
    === 'root,apps,apps.alacritty',
  'app merge drops rows for entries that went away'
)

assert(
  menu.mergeAppRows(nonAppItems, nonAppOrder, appRowsFor(['youtube', 'youtube'])).itemOrder.join(',')
    === 'root,apps,apps.youtube',
  'app merge lists an app once even when two desktop entries share an id'
)

const orphanedItems = {}
for (const key in firstMerge.items) orphanedItems[key] = firstMerge.items[key]
delete orphanedItems['apps.youtube']
const healed = menu.mergeAppRows(orphanedItems, firstMerge.itemOrder, appRowsFor(['alacritty', 'youtube']))
assert(
  healed.itemOrder.join(',') === 'root,apps,apps.alacritty,apps.youtube'
    && !!healed.items['apps.youtube'],
  'app merge heals an order entry whose item went missing instead of duplicating it'
)

assert(
  !firstMerge.items['apps.youtube'].hasOwnProperty('__probe')
    && (() => {
      const before = Object.keys(nonAppItems).length
      menu.mergeAppRows(nonAppItems, nonAppOrder, appRowsFor(['gimp']))
      return Object.keys(nonAppItems).length === before
    })(),
  'app merge leaves the map it was handed untouched'
)

const providerRowsFor = values => values.map(value => ({ id: `style.font.${value}`, kind: 'action', parent: 'style.font', label: value }))
const firstProviderMerge = menu.swapProviderRows(nonAppItems, nonAppOrder, 'style.font', providerRowsFor(['mono', 'serif']))
assert(
  firstProviderMerge.itemOrder.join(',') === 'root,apps,style.font.mono,style.font.serif',
  'provider merge appends its rows'
)
assert(
  menu.swapProviderRows(firstProviderMerge.items, firstProviderMerge.itemOrder, 'style.font', providerRowsFor(['mono', 'serif']))
    .itemOrder.join(',') === 'root,apps,style.font.mono,style.font.serif',
  'repeating a provider merge does not duplicate rows'
)
// Font opens on the fonts, with the way to Settings below them.
const listMenu = menu.mergeMenuSources(menu.parseMenuJsonc(fs.readFileSync(`${root}/default/anarchy/anarchy-menu.jsonc`, 'utf8')), [])
const listRows = (parent, value) => {
  const row = { id: `${parent}.${value}`, kind: 'action', parent, label: value }
  let merged = menu.swapProviderRows(listMenu.items, listMenu.itemOrder, parent, [{ ...row }])
  merged = menu.swapProviderRows(merged.items, merged.itemOrder, parent, [{ ...row }])
  return merged.itemOrder.filter(id => merged.items[id].parent === parent)
}
assertDeepEqual(listRows('appearance.font', 'mono'), ['appearance.font.mono', 'appearance.font.manage'], 'belowList rows follow their provider rows')
// A plugin drops out of the Enable list the moment it is enabled, so a
// provider that runs again has to lose the rows it contributed last time.
const rerunProviderMerge = menu.swapProviderRows(firstProviderMerge.items, firstProviderMerge.itemOrder, 'style.font', providerRowsFor(['serif']))
assert(
  rerunProviderMerge.itemOrder.join(',') === 'root,apps,style.font.serif',
  'provider merge drops rows the provider no longer lists'
)
assert(
  menu.swapProviderRows(firstProviderMerge.items, firstProviderMerge.itemOrder, 'style.other', providerRowsFor([]))
    .itemOrder.join(',') === 'root,apps,style.font.mono,style.font.serif',
  'provider merge leaves rows belonging to another provider alone'
)

assertDeepEqual(
  menu.parseKeybindingsRecords(
    'SUPER + K                           → Keybindings\tlua\thl.dsp.global("anarchy:menu.learn.keybindings")\n'
    + 'SUPER + RETURN                      → Terminal\texec\tprintf "a\tb"\n'
    + 'SUPER + Z                           → Zoom in\t\t\n'
    + '\n'
  ),
  {
    entries: [
      { label: 'SUPER + K                           → Keybindings', dispatcher: 'lua', arg: 'hl.dsp.global("anarchy:menu.learn.keybindings")' },
      { label: 'SUPER + RETURN                      → Terminal', dispatcher: 'exec', arg: 'printf "a\tb"' },
      { label: 'SUPER + Z                           → Zoom in', dispatcher: '', arg: '' }
    ],
    options: [
      'SUPER + K                           → Keybindings',
      'SUPER + RETURN                      → Terminal',
      'SUPER + Z                           → Zoom in'
    ]
  },
  'keybindings record parser keeps tabs inside command arguments and skips blank lines'
)

// Settings' options answer to their own words and their page's, from the start
// of a word, and come after a row of the menu's own that matches as well.
const settingRow = (label, settingPath, searchTerms = []) => ({ id: `options.${label}`, parent: 'options', kind: 'action', label, settingPath, searchTerms, setting: true, action: 'den open x' })
const withSettings = menu.swapProviderRows(listMenu.items, listMenu.itemOrder, 'options', [settingRow('Size', 'Dock & Launcher › Dock Size'), settingRow('Gaps', 'Windows'), settingRow('Bluetooth', 'General › Restart')])
const foundFor = query => withSettings.itemOrder.map(id => withSettings.items[id]).filter(entry => menu.matchesQuery(withSettings.items, entry, query, true, 'root'))
  .sort((a, b) => menu.searchScore(withSettings.items, a, query) - menu.searchScore(withSettings.items, b, query)).map(entry => entry.id)
assertEqual(foundFor('dock size')[0], 'options.Size', 'a setting is found by its page and its name')
assert(!foundFor('launcher').includes('options.Size'), 'a page name alone does not list everything on it')
assert(!foundFor('ize').includes('options.Size'), 'a setting matches from the start of a word')
assert(foundFor('gaps').indexOf('appearance.windows.gaps') < foundFor('gaps').indexOf('options.Gaps'), 'the menu row comes before the setting of the same name')
assertEqual(menu.parentPathFor(withSettings.items, 'options.Size'), 'Settings › Dock & Launcher › Dock Size', 'a setting says where it is')

// Every row has an icon, and the font that draws it carries it: Anarchy's own
// for iconFont, the shell's Nerd Font for the rest. The ranges come from the
// fonts themselves, so a new glyph needs no edit here.
const fontRanges = file => require('child_process')
  .execFileSync('fc-query', ['--format=%{charset}', file], { encoding: 'utf8' })
  .trim().split(/\s+/).map(range => range.split('-').map(hex => parseInt(hex, 16)))
const nerdFont = '/usr/share/fonts/nerd-fonts/JetBrainsMono/JetBrainsMonoNerdFont-Regular.ttf'
const ranges = { anarchy: fontRanges(path.join(root, 'default/fonts/anarchy/anarchy.ttf')), '': fontRanges(nerdFont) }
assertDeepEqual(defaultItems.filter(item => !item.icon.trim()).map(item => item.id), [], 'every menu row has an icon')
const missingGlyphs = defaultItems
  .flatMap(item => [[item.icon, item.iconFont], [item.offIcon, item.offIconFont]]
    .flatMap(([icon, font]) => [...icon.trim()].map(glyph => ({ id: item.id, font, code: glyph.codePointAt(0) }))))
  .filter(({ font, code }) => !ranges[font].some(([start, end = start]) => code >= start && code <= end))
  .map(({ id, code }) => `${id} U+${code.toString(16)}`)
assertDeepEqual(missingGlyphs, [], 'every menu icon is one its font carries')

// An app wears the same icon wherever it is listed.
const iconOf = item => `${item.iconFont}:${item.icon}`
assertDeepEqual(
  defaultItems
    .map(item => [item, defaultById[item.id.replace(/^(remove|setup\.default)\./, 'install.')]])
    .filter(([item, install]) => install && iconOf(item) !== iconOf(install))
    .map(([item]) => item.id),
  [],
  'an app has the same icon under Install, Remove and Defaults'
)

assertDeepEqual(
  defaultItems
    .filter(item => item.switchedOn && (!item.offIcon || item.offIcon === item.icon))
    .map(item => item.id),
  [],
  'a switch has a different icon for on and off'
)

const fontOs2Range = JSON.parse(require('child_process').execFileSync('python3', ['-I', '-c', `
import json, runpy, shutil, struct, sys, tempfile, os
font = runpy.run_path(sys.argv[1])
path = tempfile.mktemp(suffix='.ttf')
try:
    shutil.copyfile(sys.argv[2], path)
    contours = [[(64, 64, True), (960, 64, True), (960, 960, True), (64, 960, True)]]
    font['add_glyph'](path, 0xF2024, 'test_icon', contours)
    data = open(path, 'rb').read()
    tables = font['read_tables'](data)
    start = tables['OS/2'][0]
    print(json.dumps(struct.unpack('>HH', data[start + 64:start + 68])))
finally:
    if os.path.exists(path): os.unlink(path)
`, path.join(root, 'bin/anarchy-dev-font'), path.join(root, 'default/fonts/anarchy/anarchy.ttf')], { encoding: 'utf8' }))
assertDeepEqual(fontOs2Range, [0xffff, 0xffff], 'supplementary-only icon fonts clear stale BMP OS/2 bounds when adding a glyph')

// Minified SVGs run arc flags into the next number, in repeated arcs too.
const arcTokens = JSON.parse(require('child_process').execFileSync('python3', ['-I', '-c', `
import json, runpy, sys
print(json.dumps(runpy.run_path(sys.argv[1])['tokenize']('a4.262 4.262 0 00.02.433 1 1 0 11.5.5')))
`, path.join(root, 'bin/anarchy-dev-font')], { encoding: 'utf8' }))
assertDeepEqual(arcTokens, ['a', 4.262, 4.262, 0, 0, 0, 0.02, 0.433, 1, 1, 0, 1, 1, 0.5, 0.5], 'anarchy dev font reads compact arc flags, including in a repeated arc')
JS

# Verify anarchy-menu-select and anarchy-menu-input serialize payloads faithfully
# (including UTF-8, tabs, dash-prefixed options, multi-select, and dimensions).
select_tmp=$(mktemp -d)
trap 'rm -rf "$select_tmp"' EXIT
mkdir -p "$select_tmp/bin"

cat >"$select_tmp/bin/anarchy-shell" <<'SH'
#!/bin/bash
payload="$4"
printf '%s\n' "$payload" >"$PAYLOAD_OUT"
sel_file=$(jq -r '.selectionFile' <<<"$payload")
done_file=$(jq -r '.doneFile' <<<"$payload")
printf '%s\n' "$FAKE_ANSWER" >"$sel_file"
: >"$done_file"
SH
chmod +x "$select_tmp/bin/anarchy-shell"

select_answer=$(PATH="$select_tmp/bin:$PATH" PAYLOAD_OUT="$select_tmp/select.json" FAKE_ANSWER="-dash" \
  "$ROOT/bin/anarchy-menu-select" "Pick (æøå)" "-dash" $'✓\tSecond\tsub' -- \
  --multiple --selected "-dash" --selected $'Second\tsub' \
  --on-change '["apply","--set"]' --change-key "k1" --width 0640 --maxheight +0480)
[[ $select_answer == "-dash" ]] || fail "anarchy-menu-select returns the selected value" "$select_answer"
jq -e '
  .mode == "select"
  and .prompt == "Pick (æøå)"
  and .options == ["-dash", "✓\tSecond\tsub"]
  and .multiple == true
  and .selected == ["-dash", "Second\tsub"]
  and .onChange == ["apply", "--set"]
  and .changeKey == "k1"
  and .width == 640
  and .maxHeight == 480
' "$select_tmp/select.json" >/dev/null || fail "anarchy-menu-select builds the expected JSON payload" "$(cat "$select_tmp/select.json")"
pass "anarchy-menu-select builds the expected JSON payload"

# Empty selected list and omitted dimensions stay clean (empty array, no null width/maxHeight).
PATH="$select_tmp/bin:$PATH" PAYLOAD_OUT="$select_tmp/select-min.json" FAKE_ANSWER="One" \
  "$ROOT/bin/anarchy-menu-select" "Simple" "One" >/dev/null
jq -e '
  .mode == "select"
  and .multiple == false
  and .selected == []
  and (has("width") | not)
  and (has("maxHeight") | not)
' "$select_tmp/select-min.json" >/dev/null || fail "anarchy-menu-select omits unset dimensions and keeps selected empty" "$(cat "$select_tmp/select-min.json")"
pass "anarchy-menu-select omits unset dimensions and keeps selected empty"

input_answer=$(PATH="$select_tmp/bin:$PATH" PAYLOAD_OUT="$select_tmp/input.json" FAKE_ANSWER="15" \
  "$ROOT/bin/anarchy-menu-input" "Reminder (æøå)" --value "1 \"2\"" --note "Minutes" --width 0400)
[[ $input_answer == "15" ]] || fail "anarchy-menu-input returns the entered value" "$input_answer"
jq -e '
  .mode == "input"
  and .prompt == "Reminder (æøå)"
  and .value == "1 \"2\""
  and .note == "Minutes"
  and .width == 400
' "$select_tmp/input.json" >/dev/null || fail "anarchy-menu-input builds the expected JSON payload" "$(cat "$select_tmp/input.json")"
pass "anarchy-menu-input builds the expected JSON payload"

# Non-positive or non-numeric dimension values fail immediately without summoning the menu shell.
for bad_case in \
  "input:--width:0" \
  "input:--width:00" \
  "input:--width:abc" \
  "input:--width:-10" \
  "input:--width:400.5" \
  "input:--width:" \
  "select:--width:0" \
  "select:--width:00" \
  "select:--maxheight:0" \
  "select:--maxheight:00" \
  "select:--height:0" \
  "select:--width:abc" \
  "select:--maxheight:abc" \
  "select:--height:abc" \
  "select:--width:-10" \
  "select:--width:--multiple"; do
  IFS=: read -r kind flag val <<<"$bad_case"
  rm -f "$select_tmp/bad-summon.json" "$select_tmp/bad.err"
  status=0
  if [[ $kind == "input" ]]; then
    PATH="$select_tmp/bin:$PATH" PAYLOAD_OUT="$select_tmp/bad-summon.json" FAKE_ANSWER="One" \
      "$ROOT/bin/anarchy-menu-input" "Prompt" "$flag" "$val" >/dev/null 2>"$select_tmp/bad.err" || status=$?
  else
    PATH="$select_tmp/bin:$PATH" PAYLOAD_OUT="$select_tmp/bad-summon.json" FAKE_ANSWER="One" \
      "$ROOT/bin/anarchy-menu-select" "Pick" "One" "Two" -- "$flag" "$val" >/dev/null 2>"$select_tmp/bad.err" || status=$?
  fi
  (( status == 1 )) ||
    fail "anarchy-menu-$kind rejects invalid $flag '$val'" "exit $status: $(cat "$select_tmp/bad.err")"
  grep -qF -- "anarchy-menu-$kind: $flag requires a positive integer" "$select_tmp/bad.err" ||
    fail "anarchy-menu-$kind names positive integer error for $flag '$val'" "$(cat "$select_tmp/bad.err")"
  [[ ! -e $select_tmp/bad-summon.json ]] ||
    fail "invalid $kind $flag '$val' must not summon anarchy-shell"
done
pass "anarchy-menu-input and anarchy-menu-select reject non-positive and non-numeric dimensions"

# Missing option values fail cleanly with exit 1 without summoning the menu shell.
for missing_case in \
  "input:--width:requires a value" \
  "select:--width:requires a value" \
  "select:--maxheight:requires a value" \
  "select:--height:requires a value" \
  "select:--selected:requires a value" \
  "select:--change-key:requires a value" \
  "select:--on-change:requires a JSON command array"; do
  IFS=: read -r kind flag expected_msg <<<"$missing_case"
  rm -f "$select_tmp/bad-summon.json" "$select_tmp/bad.err"
  status=0
  if [[ $kind == "input" ]]; then
    PATH="$select_tmp/bin:$PATH" PAYLOAD_OUT="$select_tmp/bad-summon.json" FAKE_ANSWER="One" \
      "$ROOT/bin/anarchy-menu-input" "Prompt" "$flag" >/dev/null 2>"$select_tmp/bad.err" || status=$?
  else
    PATH="$select_tmp/bin:$PATH" PAYLOAD_OUT="$select_tmp/bad-summon.json" FAKE_ANSWER="One" \
      "$ROOT/bin/anarchy-menu-select" "Pick" "One" "Two" -- "$flag" >/dev/null 2>"$select_tmp/bad.err" || status=$?
  fi
  (( status == 1 )) ||
    fail "anarchy-menu-$kind rejects missing value for $flag" "exit $status: $(cat "$select_tmp/bad.err")"
  grep -qF -- "anarchy-menu-$kind: $flag $expected_msg" "$select_tmp/bad.err" ||
    fail "anarchy-menu-$kind names missing value error for $flag" "$(cat "$select_tmp/bad.err")"
  [[ ! -e $select_tmp/bad-summon.json ]] ||
    fail "missing value for $kind $flag must not summon anarchy-shell"
done
pass "anarchy-menu-input and anarchy-menu-select reject missing option values"

# Unknown options fail cleanly with exit 1 without summoning the menu shell.
for unknown_case in \
  "input:--widht" \
  "input:unexpected" \
  "select:--widht" \
  "select:unexpected"; do
  IFS=: read -r kind arg <<<"$unknown_case"
  rm -f "$select_tmp/bad-summon.json" "$select_tmp/bad.err"
  status=0
  if [[ $kind == "input" ]]; then
    PATH="$select_tmp/bin:$PATH" PAYLOAD_OUT="$select_tmp/bad-summon.json" FAKE_ANSWER="One" \
      "$ROOT/bin/anarchy-menu-input" "Prompt" "$arg" >/dev/null 2>"$select_tmp/bad.err" || status=$?
  else
    PATH="$select_tmp/bin:$PATH" PAYLOAD_OUT="$select_tmp/bad-summon.json" FAKE_ANSWER="One" \
      "$ROOT/bin/anarchy-menu-select" "Pick" "One" "Two" -- "$arg" >/dev/null 2>"$select_tmp/bad.err" || status=$?
  fi
  (( status == 1 )) ||
    fail "anarchy-menu-$kind rejects unknown option '$arg'" "exit $status: $(cat "$select_tmp/bad.err")"
  grep -qF -- "anarchy-menu-$kind: unknown option: $arg" "$select_tmp/bad.err" ||
    fail "anarchy-menu-$kind names unknown option error for '$arg'" "$(cat "$select_tmp/bad.err")"
  [[ ! -e $select_tmp/bad-summon.json ]] ||
    fail "unknown option $kind '$arg' must not summon anarchy-shell"
done
pass "anarchy-menu-input and anarchy-menu-select reject unknown options"
