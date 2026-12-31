function stripJsonc(raw) {
  return String(raw || "")
    .replace(/^\s*\/\/[^\n]*(\n|$)/gm, "")
    .replace(/,(\s*[}\]])/g, "$1")
}

function normalizeAliases(value) {
  if (Array.isArray(value)) return value.filter(function(v) { return v })
  if (typeof value === "string" && value) return [value]
  return []
}

function normalizeItem(id, raw) {
  var value = raw || {}
  var aliases = normalizeAliases(value.aliases)
  var parent = value.parent
  if (parent === undefined)
    parent = id.indexOf(".") >= 0 ? id.split(".").slice(0, -1).join(".") : "root"
  if (id === "root") parent = ""

  var kind = value.action ? "action" : (value.target ? "link" : "menu")
  // A switch is named for what it switches, so "nightlight off" is a search
  // name for Nightlight.
  var searchTerms = normalizeAliases(value.searchTerms)
  if (value["switch"]) searchTerms = searchTerms.concat([(value.label || id) + " on", (value.label || id) + " off"])

  return {
    id: id,
    // The fields as written, for a later source to override one by one.
    declared: value,
    parent: parent,
    kind: kind,
    icon: value.icon || "",
    iconFont: value.iconFont || "",
    offIcon: value.offIcon || "",
    offIconFont: value.offIconFont || "",
    label: value.label || id,
    title: value.title || "",
    target: value.target || "",
    description: value.description || "",
    action: value.action || "",
    confirm: normalizeConfirm(value.confirm),
    provider: value.provider || "",
    aliases: aliases,
    // Search-only terms: matched by nameSearchText, never by resolveRoute.
    searchTerms: searchTerms,
    when: value.when || "",
    checked: value.checked || "",
    disabled: value.disabled || "",
    switchedOn: value["switch"] || "",
    alt: value.alt || "",
    ctrl: value.ctrl || "",
    important: value.important === true,
    localSearch: value.localSearch === true,
    belowList: value.belowList === true,
    experimental: value.experimental === true,
    searchOnly: value.searchOnly === true
  }
}

// Whether a row opens Settings, which its mark at the right edge says.
function opensSettings(action) {
  return /^den open( |$)/.test(action || "")
}

// What to ask before an action runs: { message, button }, or null.
function normalizeConfirm(value) {
  if (!value || typeof value.message !== "string" || !value.message) return null
  return { message: value.message, button: typeof value.button === "string" ? value.button : "" }
}

function parseMenuJsonc(raw) {
  return readMenuJsonc(raw) || []
}

// Like parseMenuJsonc, but null when the text is not a menu at all: what a
// reader sees of a file caught mid-write by an update, a checkout or an
// editor's save. A file of nothing but comments is still an empty menu.
function readMenuJsonc(raw) {
  var stripped = stripJsonc(raw)
  if (!stripped.trim()) return []

  var parsed
  try {
    parsed = JSON.parse(stripped)
  } catch (e) {
    return null
  }
  if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) return null

  var source = (parsed.items && typeof parsed.items === "object" && !Array.isArray(parsed.items))
    ? parsed.items
    : parsed
  var out = []
  for (var id in source) {
    var entry = source[id]
    if (!entry || typeof entry !== "object" || Array.isArray(entry)) continue
    out.push(normalizeItem(id, entry))
  }
  return out
}

// The rows a watched menu file leaves after a read. An update, a checkout or
// an editor's save can be read mid-write, and that read must not replace good
// rows with nothing, so it keeps the previous ones until a later read finds
// the file whole. The shipped menu is never legitimately empty, so for it
// (required) an empty read is mid-write too.
function keepMenuRows(previous, raw, required) {
  var items = readMenuJsonc(raw)
  if (!items || (required && items.length === 0)) return previous
  return items
}

// An entry with only the fields a later source writes replaced. Two of them
// carry another with them: a new icon is not in the old one's font, and a row
// given a submenu to open no longer runs its action.
function overrideItem(prior, entry) {
  var value = {}
  for (var k in prior.declared) value[k] = prior.declared[k]
  if (entry.declared.icon !== undefined) delete value.iconFont
  if (entry.declared.offIcon !== undefined) delete value.offIconFont
  if (entry.declared.target !== undefined) delete value.action
  for (var k2 in entry.declared) value[k2] = entry.declared[k2]
  return normalizeItem(entry.id, value)
}

// The root row has no JSONC entry, so the merge injects it, labeled "Go",
// when neither source supplies one; a root row from either source keeps
// its own label.
function mergeMenuSources(defaultItems, userItems) {
  var nextItems = ({})
  var nextOrder = []
  var sources = [defaultItems || [], userItems || []]

  for (var s = 0; s < sources.length; s++) {
    var src = sources[s]
    for (var i = 0; i < src.length; i++) {
      var entry = src[i]
      if (!entry || !entry.id) continue
      var prior = nextItems[entry.id]
      if (!prior) nextOrder.push(entry.id)
      nextItems[entry.id] = prior ? overrideItem(prior, entry) : Object.assign({}, entry)
    }
  }

  if (!nextItems.root) {
    nextItems.root = { id: "root", parent: "", kind: "menu", icon: "", iconFont: "", label: "Go", title: "", target: "", description: "", aliases: [], searchTerms: [], when: "", checked: "", disabled: "", action: "", confirm: null, provider: "", alt: "", ctrl: "", important: false, localSearch: false, belowList: false, experimental: false, searchOnly: false }
    nextOrder.unshift("root")
  }
  for (var k3 = 0; k3 < nextOrder.length; k3++) nextItems[nextOrder[k3]].order = k3

  return {
    items: nextItems,
    itemOrder: nextOrder
  }
}

// Both merges below return fresh items/itemOrder objects for the caller to
// assign in one go. They must never write into the maps they are handed: those
// live in QML `var` properties, and an in-place write into such an object is
// occasionally dropped by the engine — the key lands with an undefined value.
// A lost write used to leave an id in itemOrder with no item behind it, and
// the next merge then kept that orphan and appended a second row for the same
// app, so the launcher listed it twice (and again on every later rescan).

// Swaps every app row for the current set. Rows keep the order they arrive in;
// ids already claimed (including duplicate desktop ids) are listed once.
function mergeAppRows(items, itemOrder, appRows) {
  var source = items || ({})
  var order = Array.isArray(itemOrder) ? itemOrder : []
  var rows = Array.isArray(appRows) ? appRows : []
  var nextItems = ({})
  var nextOrder = []

  for (var i = 0; i < order.length; i++) {
    var id = order[i]
    var existing = source[id]
    // Orphans (an id with no item) are dropped rather than carried forward,
    // so a single lost write cannot compound into a duplicate row.
    if (!existing || existing.kind === "app") continue
    nextItems[id] = existing
    nextOrder.push(id)
  }

  for (var j = 0; j < rows.length; j++) {
    var row = rows[j]
    if (!row || !row.id || nextItems[row.id]) continue
    row.order = nextOrder.length
    nextItems[row.id] = row
    nextOrder.push(row.id)
  }

  return { items: nextItems, itemOrder: nextOrder }
}

// Swaps the rows one provider contributed, leaving every other item untouched.
// Rows carry the id of the submenu that produced them, so a provider that runs
// again drops its previous batch — a plugin that was just enabled disappears
// from the Enable list — without disturbing static children declared in JSONC.
function swapProviderRows(items, itemOrder, menuId, rows) {
  var source = items || ({})
  var order = Array.isArray(itemOrder) ? itemOrder : []
  var incoming = Array.isArray(rows) ? rows : []
  var nextItems = ({})
  var nextOrder = []
  var trailing = []

  for (var i = 0; i < order.length; i++) {
    var id = order[i]
    var existing = source[id]
    if (!existing || existing.providerMenu === menuId) continue
    nextItems[id] = existing
    // Font > Install follows the fonts, so the submenu opens on them.
    if (existing.belowList && existing.parent === menuId) trailing.push(id)
    else nextOrder.push(id)
  }

  for (var j = 0; j < incoming.length; j++) {
    var row = incoming[j]
    if (!row || !row.id || nextItems[row.id]) continue
    row.providerMenu = menuId
    row.order = nextOrder.length
    nextItems[row.id] = row
    nextOrder.push(row.id)
  }

  return { items: nextItems, itemOrder: nextOrder.concat(trailing) }
}

function item(items, id) {
  return items && items[id] ? items[id] : null
}

// Routes may name a real id (`system`, `setup.power`) or an alias declared in
// JSONC (`power-menu`, `settings`). An exact id beats any alias, and app rows
// are never routable: their aliases carry .desktop Keywords and GenericName
// for search, so an installed application could otherwise shadow a menu route
// (htop ships `Keywords=system;...`). Unknown strings fall through as the
// literal input so misspellings still attempt to open that id.
function resolveRoute(items, itemOrder, input) {
  var raw = String(input || "").toLowerCase().replace(/_/g, "-")
  if (!raw || raw === "go" || raw === "menu") return "root"
  if (item(items, raw)) return raw
  var order = Array.isArray(itemOrder) ? itemOrder : []
  for (var i = 0; i < order.length; i++) {
    var entry = item(items, order[i])
    if (!entry || entry.kind === "app" || !entry.aliases) continue
    for (var j = 0; j < entry.aliases.length; j++) {
      var alias = String(entry.aliases[j] || "").toLowerCase().replace(/_/g, "-")
      if (alias === raw) return entry.id
    }
  }
  return raw
}

function slugify(value) {
  return String(value || "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "") || "item"
}

function depthFor(items, id) {
  var depth = 0
  var current = item(items, id)
  var guard = 0

  while (current && current.parent && current.parent !== "root" && guard < 32) {
    depth += 1
    current = item(items, current.parent)
    guard += 1
  }

  return depth
}

function pathFor(items, id) {
  var labels = []
  var current = item(items, id)
  var guard = 0

  while (current && current.id !== "root" && guard < 32) {
    labels.unshift(current.label)
    current = item(items, current.parent)
    guard += 1
  }

  return labels.join(" › ")
}

function parentPathFor(items, id) {
  var entry = item(items, id)
  if (!entry || !entry.parent || entry.parent === "root") return ""
  // An option in Settings says which page it is on.
  if (entry.setting) return pathFor(items, entry.parent) + (entry.settingPath ? " › " + entry.settingPath : "")
  return pathFor(items, entry.parent)
}

function isDescendantOf(items, id, ancestorId) {
  if (ancestorId === "root") return id !== "root"

  var current = item(items, id)
  var guard = 0
  while (current && current.parent && guard < 32) {
    if (current.parent === ancestorId) return true
    current = item(items, current.parent)
    guard += 1
  }

  return false
}

function childCount(items, itemOrder, id) {
  var count = 0
  var order = Array.isArray(itemOrder) ? itemOrder : []
  for (var i = 0; i < order.length; i++) {
    var entry = item(items, order[i])
    if (entry && entry.parent === id) count += 1
  }
  return count
}

// `alt:` and `ctrl:` name another action entry that stands in for this row
// while Alt or Ctrl is held: Reboot becomes Reboot to BIOS with Alt, and
// Reboot into Tiny with Ctrl. The stand-in is an ordinary entry, so it
// translates, searches, and routes like any other; it is only kept out of its
// submenu's list, where it would duplicate the row it replaces. A stand-in
// whose `when:` fails, or whose `disabled:` succeeds, leaves the row as it is.
// `modifier` is "alt" (the default) or "ctrl". With Ctrl, a row that installs or
// removes software in the background is its own stand-in, run in a terminal.
function altVariant(items, whenResults, disabledResults, entry, modifier) {
  var ref = entry ? entry[modifier || "alt"] : ""
  if (!ref) return modifier === "ctrl" ? terminalVariant(entry) : null
  var variant = item(items, ref)
  if (!variant || variant.kind !== "action") return null
  if (whenResults && whenResults[variant.id] === false) return null
  if (isDisabled(disabledResults, variant)) return null
  return variant
}

function terminalVariant(entry) {
  if (!entry || !/^anarchy-software-progress (install|remove) \S+$/.test(entry.action)) return null
  return Object.assign({}, entry, {
    action: entry.action.replace("anarchy-software-progress", "anarchy-software-progress --terminal"),
    terminal: true
  })
}

// Only an action can stand in, so a reference to anything else (a submenu,
// a missing id) hides nothing.
function altVariantIds(items, itemOrder) {
  var ids = {}
  var order = Array.isArray(itemOrder) ? itemOrder : []
  for (var i = 0; i < order.length; i++) {
    var entry = item(items, order[i])
    if (!entry) continue
    var refs = [entry.alt, entry.ctrl]
    for (var r = 0; r < refs.length; r++) {
      var variant = refs[r] ? item(items, refs[r]) : null
      if (variant && variant.kind === "action") ids[variant.id] = true
    }
  }
  return ids
}

function isVisible(items, itemOrder, whenResults, entry, depth) {
  if (!entry) return false
  if (whenResults && whenResults[entry.id] === false) return false
  if (entry.kind !== "menu" && entry.kind !== "link") return true
  if (entry.provider) return true

  var guard = depth || 0
  if (guard >= 32) return false

  var target = entry.kind === "link" ? entry.target : entry.id
  var order = Array.isArray(itemOrder) ? itemOrder : []
  for (var i = 0; i < order.length; i++) {
    var child = item(items, order[i])
    if (child && child.parent === target && isVisible(items, itemOrder, whenResults, child, guard + 1)) return true
  }

  return false
}

// A `disabled:` row stays listed but goes dim and unselectable. The
// Install submenus use it so software already on the machine reads as
// installed rather than disappearing from the list it was installed from.
function isDisabled(disabledResults, entry) {
  if (!entry || !entry.disabled) return false
  return !!(disabledResults && disabledResults[entry.id])
}

// A disabled row is software you already have, which is the same thing the ✓
// says everywhere else in the menu, so it earns the same marker.
function labelFor(entry, checkedResults, disabledResults) {
  if (!entry) return ""
  var marked = (entry.checked && checkedResults && checkedResults[entry.id]) || isDisabled(disabledResults, entry)
  return marked ? entry.label + " ✓" : entry.label
}

// "on" or "off" for a row with a `switch:` condition, as it is now, and ""
// for any other row or until the condition has been answered.
function switchState(switchResults, entry) {
  if (!entry || !entry.switchedOn || !switchResults || switchResults[entry.id] === undefined) return ""
  return switchResults[entry.id] ? "on" : "off"
}

function searchableToken(value) {
  return String(value || "").replace(/[._-]+/g, " ")
}

function leafIdFor(id) {
  var parts = String(id || "").split(".")
  return parts.length > 0 ? parts[parts.length - 1] : id
}

function nameSearchText(entry) {
  if (!entry) return ""
  var aliases = []
  var values = (Array.isArray(entry.aliases) ? entry.aliases : []).concat(Array.isArray(entry.searchTerms) ? entry.searchTerms : [])
  for (var i = 0; i < values.length; i++) aliases.push(entry.setting ? values[i] : searchableToken(values[i]))
  return [entry.label, entry.setting ? "" : searchableToken(leafIdFor(entry.id)), aliases.join(" ")].join(" ").toLowerCase()
}

function termInSearchWords(term, text) {
  var words = String(text || "").toLowerCase().split(/\s+/)
  for (var i = 0; i < words.length; i++) {
    if (words[i] === term) return true
  }
  return false
}

function termPrefixesWord(term, text) {
  if (!term) return false
  var words = String(text || "").toLowerCase().split(/\s+/)
  for (var i = 0; i < words.length; i++) {
    if (words[i].indexOf(term) === 0) return true
  }
  return false
}

function descriptionTextMatches(query, text) {
  var terms = String(query || "").toLowerCase().trim().split(/\s+/)
  for (var i = 0; i < terms.length; i++) {
    if (terms[i] && !termInSearchWords(terms[i], text)) return false
  }
  return true
}

// "fonts" finds Font. The other way round needs nothing: "icon" starts Icons.
function singular(term) {
  return term.length > 3 && /[^s]s$/.test(term) ? term.slice(0, -1) : term
}

function searchTerms(query) {
  return String(query || "").toLowerCase().trim().split(/\s+/).filter(function(term) { return term !== "" })
}

// What the submenus above an entry are called, so "install steam" can name
// Install > Gaming > Steam by its path.
function ancestorSearchText(items, entry) {
  var names = entry && entry.settingPath ? [entry.settingPath.toLowerCase()] : []
  var current = item(items, entry ? entry.parent : "")
  var guard = 0

  while (current && current.id !== "root" && guard < 32) {
    names.push(nameSearchText(current), current.title || "")
    current = item(items, current.parent)
    guard += 1
  }

  return names.join(" ")
}

// Every term has to be in the entry's own name or description, or start a word
// in the path above it. At least one has to be the entry's own, or naming a
// submenu would list everything under it.
function matchesQuery(items, entry, query, visible, activeMenu) {
  if (!entry || entry.id === "root") return false
  if (!visible) return false
  // It only holds the options for search; opened, it would list all of them.
  if (entry.provider === "settings") return false

  var nameText = nameSearchText(entry)
  var title = String(entry.title || "").toLowerCase()
  var descriptionText = String(entry.description || "").toLowerCase()
  var terms = searchTerms(query)
  var ancestorText = null
  var ownTerms = 0
  var pathTerms = 0

  for (var i = 0; i < terms.length; i++) {
    // A title like Dockplacering names the row, but typing just Dock names
    // its parent, even when the translation joins the two words.
    var term = singular(terms[i])
    // There are hundreds of settings, so one has to match from the start of a word.
    if ((entry.setting ? termPrefixesWord(term, nameText) : nameText.indexOf(term) >= 0) || termInSearchWords(term, descriptionText)
        || (term !== terms[i] && termInSearchWords(terms[i], descriptionText))
        || (title.indexOf(term) >= 0 && !termPrefixesWord(term, pathFor(items, entry.parent)))) {
      ownTerms += 1
      continue
    }
    if (terms.length === 1) return false
    if (ancestorText === null) ancestorText = ancestorSearchText(items, entry)
    if (!termPrefixesWord(term, ancestorText)) return false
    pathTerms += 1
  }

  // A generic label like On says nothing by itself, so outside its own submenu
  // it takes a term from the path to tell which On is meant.
  if (entry.localSearch && entry.parent !== activeMenu && pathTerms === 0) return false

  return terms.length === 0 || ownTerms > 0
}

// How well a query of several terms names an entry by its path: 5 when it
// spells out the whole label ("install steam"), 20 when it has started to
// ("install ste"), 30 for a partial path with a full label ("vis hide"),
// 29 when a search name does it for the label ("install app" for Install >
// Package), 50 for a loose match and -1 for no path match.
function pathScore(items, entry, query) {
  var terms = searchTerms(query)
  if (terms.length < 2) return -1

  var ancestorText = ancestorSearchText(items, entry)
  var label = entry.label.toLowerCase()
  var labelWords = label.split(/\s+/)
  var pathTerms = 0
  var wholePath = true
  var inLabel = true
  var named = true

  for (var i = 0; i < terms.length; i++) {
    if (labelWords.indexOf(terms[i]) < 0 && !termInSearchWords(terms[i], ancestorText)) terms[i] = singular(terms[i])
    if (labelWords.indexOf(terms[i]) >= 0) continue
    if (termPrefixesWord(terms[i], ancestorText)) {
      pathTerms += 1
      // "app" only starts Appearance, so "install app" is not Theme > Install.
      if (!termInSearchWords(terms[i], ancestorText)) wholePath = false
    } else if (!termPrefixesWord(terms[i], label)) {
      inLabel = false
      if (!hasSearchName(entry, terms[i])) named = false
    }
  }

  if (pathTerms === 0) return -1
  if (!inLabel) return wholePath && named ? 29 : 50
  if (labelWords.every(function(word) { return terms.indexOf(word) >= 0 })) return wholePath ? 5 : 30
  if (!wholePath) return 50
  return terms.some(function(term) { return termPrefixesWord(term, label) || hasSearchName(entry, term) }) ? 20 : 50
}

function hasSearchName(entry, name) {
  return (entry.aliases || []).concat(entry.searchTerms || []).some(function(alias) { return searchableToken(alias).toLowerCase() === name })
}

function searchScore(items, entry, query) {
  var needle = String(query || "").toLowerCase().trim()
  var label = entry.label.toLowerCase()
  var nameText = nameSearchText(entry)
  var title = String(entry.title || "").toLowerCase()
  var descriptionText = String(entry.description || "").toLowerCase()
  var byPath = pathScore(items, entry, query)
  var score = 80

  // The submenus a person thinks of as places: Appearance, and Appearance > Theme.
  // So are the pickers, such as Theme, which open one straight away.
  var isPlace = (entry.kind === "menu" || entry.important) && depthFor(items, entry.id) <= 1

  if (label === needle || needle === label + "s" || ((isPlace || entry.kind === "app") && label === needle + "s")) score = 0
  // "settings" is Setup, by a name as good as its label, not Print Settings.
  else if (isPlace && entry.parent === "root" && hasSearchName(entry, needle)) score = 0
  // An installed app whose name contains the query as a whole word ("zen"
  // for Zen Browser) beats exact-labeled menu entries like Install > Zen, but
  // not an app called just that, nor a submenu near the top (below).
  else if (entry.kind === "app" && label.split(/\s+/).indexOf(needle) >= 0) score = 3
  else if (byPath === 5) score = byPath
  // Half-typed, an app with more words to its name gives way the same.
  else if (label.indexOf(needle) === 0) score = entry.kind === "app" && label.indexOf(" ") >= 0 ? 13 : 10
  // "edg" in "Microsoft Edge" is a word prefix, not a label prefix, so it
  // would otherwise score as a contains-match and lose to Setup > Edge.
  // Just under a label prefix, so "vi" still puts Vim above Document Viewer.
  else if (entry.kind === "app" && termPrefixesWord(needle, label)) score = 12
  else if (byPath >= 20 && byPath < 50) score = byPath
  else if (label.indexOf(needle) >= 0 && (needle.indexOf(" ") >= 0 || termPrefixesWord(needle, label))) score = 30
  // An alias typed in full is a name for the entry, not a passing mention.
  else if (entry.kind !== "app" && hasSearchName(entry, needle)) score = 30
  // An app's keywords are a weaker hint than the words the menu gives its rows.
  else if (termPrefixesWord(needle, nameText) || termPrefixesWord(needle, title)) score = entry.kind === "app" ? 46 : 40
  else if (byPath === 50) score = byPath
  // Inside a word: the "date" in Update.
  else if (nameText.indexOf(needle) >= 0 || title.indexOf(needle) >= 0) score = 55
  else if (descriptionTextMatches(needle, descriptionText)) score = 60

  // App rows sort after all menu items, so they lose the tiebreak below to an
  // equal match. Outrank those, but stay inside the tier so better ones win.
  if (entry.kind === "app") score -= 5
  else if (isPlace && score <= 10) score -= 3

  // What the menu does itself comes before a setting that matches as well.
  if (entry.setting) score += 4

  // An important entry wins ties with equal matches, never a better match.
  if (entry.important) score -= 1

  // Within a tier, a shallower entry wins ("abou" finds System > About before
  // Appearance > Branding); at equal depth a submenu beats an action.
  var opensMenu = entry.kind === "menu" || entry.kind === "link"
  return score * 10000000 + depthFor(items, entry.id) * 100000 + (opensMenu ? 0 : 50000) + entry.order
}

function displayRow(items, itemOrder, checkedResults, disabledResults, entry, detail, score, section, switchResults) {
  var state = switchState(switchResults, entry)
  var showsOff = state === "off" && !!entry.offIcon
  var target = entry.kind === "link" ? entry.target : entry.id
  return {
    itemId: entry.id,
    disabled: isDisabled(disabledResults, entry),
    kind: entry.kind,
    icon: showsOff ? entry.offIcon : entry.icon,
    iconFont: (showsOff ? entry.offIconFont : entry.iconFont) || "",
    switchState: state,
    experimental: entry.experimental === true,
    opensSettings: opensSettings(entry.action),
    appIcon: entry.appIcon || "",
    appId: entry.appId || "",
    label: labelFor(entry, checkedResults, disabledResults),
    target: target,
    detail: detail || "",
    path: pathFor(items, entry.id),
    childCount: (entry.kind === "menu" || entry.kind === "link") ? childCount(items, itemOrder, target) : 0,
    action: entry.action || "",
    provider: entry.provider || "",
    score: score || 0,
    section: section || ""
  }
}

// Commands a `checked:` expression reads a value out of. Every sibling row
// asks the same one -- Update > Edition has three rows all comparing
// against `anarchy-update-image-current` -- so the batch runs it once and the rows
// read the captured answer.
//
// The capture has to be eager. These are read inside `$(...)`, and a value
// cached while one expression runs lives in that subshell only, so a lazy
// memo never survives to the expression after it.
var GUARD_READERS = [
  "anarchy-channel-current",
  "anarchy-default-browser",
  "anarchy-default-editor",
  "anarchy-default-file-manager",
  "anarchy-default-terminal",
  "anarchy-dock visibility",
  "anarchy-hw-hybrid-gpu --mode",
  "anarchy-hyprland-window-transparency",
  "anarchy-hyprland-workspace-layout-default",
  "anarchy-hyprland-workspace-scrolling --default",
  "anarchy-hyprland-workspace-tiling --default",
  "anarchy-shell notifications isDnd",
  "anarchy-shell shell listOpenablePanels",
  "anarchy-toggle-nightlight --status",
  "anarchy-update-image-current"
]

// Command presence accounts for most of what the guards ask, and asked one at
// a time it is almost all fork. Answer it inside the guard process instead.
// These shadow the real commands for the batch only, so they have to agree
// with them everywhere, including for no arguments at all (present is true of
// nothing, missing is not).
function guardHelpers() {
  return 'anarchy-cmd-present() { local c; for c in "$@"; do command -v "$c" &>/dev/null || return 1; done; return 0; }\n'
    + 'anarchy-cmd-missing() { local c; for c in "$@"; do command -v "$c" &>/dev/null || return 0; done; return 1; }\n'
}

// Dozens of rows ask whether one piece of software is installed. The batch asks
// about all of them at once and answers each row from that, leaving any other
// use of the command to the real one.
function guardSoftwareIds(guards) {
  var ids = []
  var pattern = /\b(?:anarchy-software detect|__anarchy_offered (?:install|remove)) ([a-z0-9][a-z0-9.-]*)/g
  for (var match = pattern.exec(guards); match; match = pattern.exec(guards)) {
    if (ids.indexOf(match[1]) < 0) ids.push(match[1])
  }
  return ids
}

// Substitute the captured answer into the expression rather than shadowing
// the reader with a function. `$(reader)` and the variable holding what it
// printed are interchangeable -- both strip trailing newlines, both split the
// same way unquoted -- while a function would also catch `command -v reader`,
// `VAR=x reader`, and every other form, and answer those wrong. Anything but
// the plain substitution is left alone to run the real command.
//
// The readers are separate programs with nothing to share, so they all start
// at once, each on a process substitution
// of its own; the batch then reads each one's output in turn. Run one after
// another they were a quarter of the batch. Reading to EOF and dropping the
// trailing newlines is what `$(...)` does with the same output.
function guardPrelude(guards) {
  var start = ""
  var collect = ""

  for (var i = 0; i < GUARD_READERS.length; i++) {
    // The guards arrive already substituted, so what marks a reader as wanted
    // is the slot standing in for it, not the call it replaced.
    if (guards.indexOf(guardReaderSlot(i)) < 0) continue
    var value = "__anarchy_read_" + i
    var fd = "__anarchy_read_fd_" + i
    start += "exec {" + fd + "}< <(" + GUARD_READERS[i] + " 2>/dev/null)\n"
    // `|| :` because read reports the EOF it stops at, and a login shell may
    // have turned on errexit.
    collect += "IFS= read -r -d '' " + value + " <&$" + fd + " || :\n"
      + "exec {" + fd + "}<&-\n"
      + value + "=${" + value + "%\"${" + value + "##*[!$'\\n']}\"}\n"
  }

  var software = guardSoftwareIds(guards)
  if (software.length > 0) {
    start += "exec {__anarchy_software_fd}< <(anarchy-software installed --shipped " + software.join(" ") + " 2>/dev/null)\n"
    collect += "mapfile -t __anarchy_software <&$__anarchy_software_fd\n"
      + "exec {__anarchy_software_fd}<&-\n"
      + 'anarchy-software() { if [[ $# == 2 && $1 == detect && " ' + software.join(" ") + ' " == *" $2 "* ]]; then '
      + '[[ " ${__anarchy_software[*]} " == *" $2 "* ]]; else command anarchy-software "$@"; fi; }\n'
      + '__anarchy_offered() { [[ " ${__anarchy_software[*]} " != *" shipped:$2 "* || ( $1 == remove && " ${__anarchy_software[*]} " == *" own:$2 "* ) ]]; }\n'
  }

  return start + guardHelpers() + collect
}

// What the image has built in can be neither installed nor removed, so its rows
// are left out of both menus. A copy beside it, as after switching from an
// edition without it, still has its Remove row.
function whenGuard(entry) {
  var match = /^anarchy-software-progress (install|remove) ([a-z0-9][a-z0-9.-]*)$/.exec(entry.action || "")
  var offered = match ? "__anarchy_offered " + match[1] + " " + match[2] : ""
  if (!entry.when || !offered) return entry.when || offered
  return "{ " + entry.when + "; } && " + offered
}

function guardReaderSlot(index) {
  return "${__anarchy_read_" + index + "}"
}

function substituteGuardReaders(expression) {
  for (var i = 0; i < GUARD_READERS.length; i++)
    expression = expression.split("$(" + GUARD_READERS[i] + ")").join(guardReaderSlot(i))

  return expression
}

function guardLine(id, tag, expression) {
  return "if { " + substituteGuardReaders(expression) + "; } >/dev/null 2>&1; then echo "
    + id + ":" + tag + ":1; else echo " + id + ":" + tag + ":0; fi\n"
}

// How many subshells share the guards. Most of what is left of the batch is
// a few dozen separate programs (hardware probes, systemctl, the screen
// recorder's status), each waiting on its own process start rather than on
// a core, so running them side by side is where the time comes back. Eight
// took the shipped menu's batch from ~400ms to ~160ms on a 32-thread desktop
// (~195ms to ~55ms once the package set was cached); more stopped paying.
var GUARD_GROUPS = 8

// One bash script for every `when:`, `checked:`, `disabled:` and `switch:` in
// the menu, reporting `<id>:<w|c|d|s>:<0|1>` per line. Speed is the whole point: the menu
// opens on the last evaluation's answers, so however long this takes is how
// long a row can contradict the state it describes.
//
// Guards are dealt round-robin into GUARD_GROUPS background subshells, each
// inheriting the package set, the shadowed helpers and the readers' answers,
// and the batch exits once all of them have. Lines arrive in any order, which
// the menu never relied on: each names its row, and each is one short write
// to the pipe, which the kernel never interleaves.
//
// A group that dies part way (a guard tripping a login shell's `set -u`, say)
// has left its remaining rows unanswered, and the menu keeps the last full
// set only when the batch fails. So each group is waited for by pid, and the
// batch's status is nonzero if any of them was.
function guardScript(items) {
  var lines = []
  var ids = Object.keys(items || {})

  for (var i = 0; i < ids.length; i++) {
    var entry = items[ids[i]]
    if (!entry) continue
    var when = whenGuard(entry)
    if (when) lines.push(guardLine(ids[i], "w", when))
    if (entry.checked) lines.push(guardLine(ids[i], "c", entry.checked))
    if (entry.disabled) lines.push(guardLine(ids[i], "d", entry.disabled))
    if (entry.switchedOn) lines.push(guardLine(ids[i], "s", entry.switchedOn))
  }
  if (lines.length === 0) return ""

  var groups = []
  for (var j = 0; j < lines.length; j++) {
    var group = j % GUARD_GROUPS
    groups[group] = (groups[group] || "") + lines[j]
  }

  var script = guardPrelude(lines.join("")) + "__anarchy_groups=()\n"
  for (var k = 0; k < groups.length; k++) script += "{\n" + groups[k] + "} &\n__anarchy_groups+=($!)\n"
  return script + "__anarchy_failed=0\n"
    + 'for __anarchy_group in "${__anarchy_groups[@]}"; do wait "$__anarchy_group" || __anarchy_failed=1; done\n'
    + "((__anarchy_failed == 0))\n"
}

// An action that only asks this shell to summon one of its own plugins can be
// run in-process, skipping the bash and qs ipc spawns. Anything more than the
// bare call, such as a second command or a shell-expanded payload, is left to
// bash.
function summonAction(action) {
  var match = /^anarchy-shell shell summon ([A-Za-z0-9._-]+)(?: '([^']*)')?$/.exec(String(action || ""))
  if (!match) return null
  return { id: match[1], payload: match[2] || "{}" }
}


// Multi-select requests return stable values, without icons, in option order.
function dmenuValue(option) {
  var parts = String(option || "").split("\t")
  if (parts.length > 1) parts.shift()
  return parts.join("\t")
}

function dmenuSelections(options, selected, preserveOrder) {
  var available = options.map(dmenuValue)
  return (preserveOrder ? selected : available).filter(function(value, index, values) {
    return available.indexOf(value) !== -1 && selected.indexOf(value) !== -1 && values.indexOf(value) === index
  })
}

function toggleDmenuSelection(selected, value) {
  return selected.indexOf(value) === -1 ? selected.concat([value])
    : selected.filter(function(item) { return item !== value })
}

// Parses tab-separated records from `anarchy-menu-keybindings --records`:
// "<display>\t<dispatcher>\t<arg>". Keeps any literal tabs inside <arg>.
function parseKeybindingsRecords(raw) {
  var lines = String(raw || "").split("\n")
  var entries = []
  var options = []
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    if (!line) continue
    var firstTab = line.indexOf("\t")
    if (firstTab < 0) {
      entries.push({ label: line, dispatcher: "", arg: "" })
      options.push(line)
      continue
    }
    var label = line.slice(0, firstTab)
    var rest = line.slice(firstTab + 1)
    var secondTab = rest.indexOf("\t")
    var dispatcher = secondTab < 0 ? rest : rest.slice(0, secondTab)
    var arg = secondTab < 0 ? "" : rest.slice(secondTab + 1)
    entries.push({ label: label, dispatcher: dispatcher, arg: arg })
    options.push(label)
  }
  return { entries: entries, options: options }
}

if (typeof module !== "undefined") {
  module.exports = {
    summonAction: summonAction,
    guardReaders: GUARD_READERS,
    guardScript: guardScript,
    stripJsonc: stripJsonc,
    normalizeAliases: normalizeAliases,
    normalizeItem: normalizeItem,
    parseMenuJsonc: parseMenuJsonc,
    keepMenuRows: keepMenuRows,
    mergeMenuSources: mergeMenuSources,
    mergeAppRows: mergeAppRows,
    swapProviderRows: swapProviderRows,
    item: item,
    resolveRoute: resolveRoute,
    slugify: slugify,
    depthFor: depthFor,
    pathFor: pathFor,
    parentPathFor: parentPathFor,
    isDescendantOf: isDescendantOf,
    childCount: childCount,
    isVisible: isVisible,
    altVariant: altVariant,
    altVariantIds: altVariantIds,
    opensSettings: opensSettings,
    isDisabled: isDisabled,
    labelFor: labelFor,
    searchableToken: searchableToken,
    leafIdFor: leafIdFor,
    nameSearchText: nameSearchText,
    termInSearchWords: termInSearchWords,
    descriptionTextMatches: descriptionTextMatches,
    matchesQuery: matchesQuery,
    searchScore: searchScore,
    dmenuValue: dmenuValue,
    dmenuSelections: dmenuSelections,
    toggleDmenuSelection: toggleDmenuSelection,
    parseKeybindingsRecords: parseKeybindingsRecords,
    displayRow: displayRow,
  }
}
