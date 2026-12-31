// The dock's state that does not need Quickshell: where it sits, which apps it
// shows, and which window a click brings forward.

var POSITIONS = ["top", "bottom", "left", "right"]

function normalizePosition(value) {
  var position = String(value || "").trim().toLowerCase()
  return POSITIONS.indexOf(position) >= 0 ? position : "bottom"
}

// When the dock is out: always, with space of its own that windows keep off;
// always, floating over the windows; floating until the active window is where
// it stands; until the workspace has a window; only while the pointer is at its
// edge; or never. A config from before this setting said autohide instead,
// which hid it always.
var VISIBILITIES = ["always", "floating", "smart", "first-app", "hidden", "off"]

function normalizeVisibility(value, autohide) {
  var visibility = String(value || "").trim().toLowerCase()
  if (VISIBILITIES.indexOf(visibility) >= 0) return visibility
  return autohide === true ? "hidden" : "first-app"
}

// The space reserved along a screen's edges (left, top, right, bottom) by
// everything but the dock, which reserves `zone` of its own at `position`. A
// list read before the dock reserved it does not hold the zone yet.
function reservedByOthers(reserved, position, zone) {
  var out = [0, 0, 0, 0]
  for (var i = 0; i < 4; i++) out[i] = Number(reserved && reserved[i]) || 0
  var edge = ["left", "top", "right", "bottom"].indexOf(position)
  if (edge >= 0 && out[edge] >= zone) out[edge] -= zone
  return out
}

// The screen edge a point is closest to, for the dock dragged by its apps
// button. The bar's edge is left out: the dock would sit on top of the bar.
function nearestEdge(x, y, width, height, excluded) {
  var distances = { left: x, right: width - x, top: y, bottom: height - y }
  var best = ""
  for (var i = 0; i < POSITIONS.length; i++) {
    var edge = POSITIONS[i]
    if (edge === excluded) continue
    if (!best || distances[edge] < distances[best]) best = edge
  }
  return best
}

function isVertical(position) {
  var normalized = normalizePosition(position)
  return normalized === "left" || normalized === "right"
}

function normalizeId(value) {
  var id = String(value || "").trim()
  if (id.slice(-8) === ".desktop") id = id.slice(0, -8)
  return id
}

function pinnedIds(dockConfig, defaultsConfig) {
  var source = dockConfig && Array.isArray(dockConfig.pinned) ? dockConfig.pinned
    : (defaultsConfig && Array.isArray(defaultsConfig.pinned) ? defaultsConfig.pinned : [])
  var ids = []
  for (var i = 0; i < source.length; i++) {
    var id = normalizeId(source[i])
    if (id && ids.indexOf(id) === -1) ids.push(id)
  }
  return ids
}

// Only app windows on regular workspaces belong in the dock. Helpers without a
// visible desktop entry, such as the agent window, and anything parked on a
// special workspace, such as the scratchpad, stay out of it. A minimized window
// always belongs, entry or not, since the dock is the only way back to it.
function isDockWindow(window) {
  if (!window || !window.key) return false
  if (window.minimized === true) return true
  return window.hasEntry === true && window.workspaceId >= 1
}

// Minimizing moves a window to this special workspace, and the dock brings it
// back.
var MINIMIZED_WORKSPACE = "special:minimized"

function isMinimizedWorkspace(name) {
  return String(name || "") === MINIMIZED_WORKSPACE
}

// A terminal app's window carries the app id its launcher gave the terminal,
// which no desktop entry names as its class. The entry that passes that app id
// claims it, and so does a terminal entry for the command Reynard's TUI
// launcher named it after (org.reynard.nvim for nvim). Entries are
// { id, execString, command, runInTerminal }.
function claimingEntryId(appId, entries) {
  var id = String(appId || "")
  if (!id) return ""
  var list = entries || []
  var flag = "--app-id=" + id
  for (var i = 0; i < list.length; i++) {
    var words = String(list[i].execString || "").split(/\s+/)
    if (words.indexOf(flag) >= 0) return list[i].id
  }
  if (id.indexOf("org.reynard.") !== 0) return ""
  var command = id.slice("org.reynard.".length)
  for (var j = 0; j < list.length; j++) {
    var program = String((list[j].command || [])[0] || "")
    if (list[j].runInTerminal && program.slice(program.lastIndexOf("/") + 1) === command) return list[j].id
  }
  return ""
}

// A web app's window is named after the address it opened at, and its launcher
// names only the window the app starts at. One opened further into the app,
// such as Gmail's compose window from an email link or a Zoom meeting, is no
// entry's class, so the entry whose own window is on the same host claims it.
// Entries are { id, startupClass }.
function webAppEntryId(appId, entries) {
  var id = String(appId || "")
  var end = id.indexOf("__")
  if (id.indexOf("chrome-") !== 0 || end <= "chrome-".length) return ""
  var host = id.slice(0, end + 2)
  var list = entries || []
  for (var i = 0; i < list.length; i++) {
    if (String(list[i].startupClass || "").indexOf(host) === 0) return list[i].id
  }
  return ""
}

// Icon names to try for a dock slot in order, matching the titlebars plugin:
// the claiming entry's icon if it has one, else the window's app id, and for
// unclaimed Reynard windows (org.reynard.<name> or Reynard) the suffix and
// then Reynard's own icon.
function iconCandidates(entryIcon, key) {
  var icon = String(entryIcon || "").trim()
  if (icon) return [icon]
  var id = String(key || "").trim()
  if (!id) return []
  var names = [id]
  if (id.indexOf("org.reynard.") === 0) {
    var suffix = id.slice("org.reynard.".length)
    if (suffix && suffix !== "reynard") names.push(suffix)
    names.push("reynard")
  } else if (id.toLowerCase() === "reynard" && id !== "reynard") {
    names.push("reynard")
  }
  return names
}

// The launcher's Terminal and Browser open the default terminal and browser,
// whose windows carry that app's own id. A pinned Terminal or Browser claims
// the windows of any app in its category, unless that app is pinned itself.
var STAND_INS = [
  { id: "reynard-terminal", category: "TerminalEmulator" },
  { id: "reynard-browser", category: "WebBrowser" },
  { id: "reynard-files", category: "FileManager" }
]

// Whether an entry opens the default app of its kind, and this app is of it.
function standsFor(id, categories) {
  return STAND_INS.some(function(standIn) { return standIn.id === id && (categories || []).indexOf(standIn.category) >= 0 })
}

function standInKey(key, categories, pinned) {
  var pins = pinned || []
  if (pins.indexOf(key) >= 0) return key
  for (var i = 0; i < STAND_INS.length; i++) {
    var standIn = STAND_INS[i]
    if (key !== standIn.id && pins.indexOf(standIn.id) >= 0 && (categories || []).indexOf(standIn.category) >= 0)
      return standIn.id
  }
  return key
}

// Pinned apps come first, in pin order, whether or not they run. Running apps
// that are not pinned follow in the order their first window appeared. Each
// window is { key, hasEntry, workspaceId, ... } where key is the desktop id of
// the entry that claims it.
function buildItems(pinned, windows) {
  var items = []
  var byKey = {}

  function itemFor(key, isPinned) {
    if (!byKey[key]) {
      byKey[key] = { key: key, pinned: isPinned, windows: [] }
      items.push(byKey[key])
    }
    return byKey[key]
  }

  for (var i = 0; i < (pinned || []).length; i++) {
    if (pinned[i]) itemFor(pinned[i], true)
  }

  for (var j = 0; j < (windows || []).length; j++) {
    var window = windows[j]
    if (isDockWindow(window)) itemFor(window.key, false).windows.push(window)
  }

  return items
}

// Puts the items in the dock's own order, which the dock keeps for the
// session: an app keeps its slot while it stays in the dock, and an app that
// joins goes at the end. Items the order does not know yet follow in the order
// buildItems gave them.
function orderItems(items, order) {
  var byKey = {}
  for (var i = 0; i < (items || []).length; i++) byKey[items[i].key] = items[i]
  var result = []
  var placed = {}
  for (var j = 0; j < (order || []).length; j++) {
    var key = order[j]
    if (byKey[key] && !placed[key]) {
      result.push(byKey[key])
      placed[key] = true
    }
  }
  for (var k = 0; k < (items || []).length; k++) {
    if (!placed[items[k].key]) result.push(items[k])
  }
  return result
}

// The pinned apps, then the ones only running, each in the order given.
function inSections(items) {
  var list = items || []
  return list.filter(function(item) { return item.pinned }).concat(list.filter(function(item) { return !item.pinned }))
}

// Where everything along the dock stands: the apps button's slot, the pinned
// apps' and the running ones', then the trash's if it has one, and the lines
// that part them. A line takes `room` of its own, and there is none before a
// section with nothing in it.
function layout(pinned, running, trash, size, room) {
  var starts = []
  var at = 0
  var line = -1
  for (var i = 0; i < 1 + pinned + running; i++) {
    if (running > 0 && i === 1 + pinned) {
      line = at + room / 2
      at += room
    }
    starts.push(at)
    at += size
  }
  var trashLine = -1
  if (trash) {
    trashLine = at + room / 2
    at += room
    starts.push(at)
    at += size
  }
  return { starts: starts, apps: pinned + running, line: line, trashLine: trashLine, length: at }
}

// Where an app dragged from its slot lands, by how far the pointer has taken
// it: the index it gets, and whether it is among the pinned there. It passes a
// neighbor once it is halfway over it, and crosses the line with its middle.
// An app that isn't running has no place past the line.
function dropSpot(from, offset, plan, size, pinned, running) {
  var count = plan.apps
  if (from < 0 || from >= count) return { index: from, pinned: from < pinned }
  var middle = plan.starts[from + 1] + size / 2 + offset
  var kept = plan.line < 0 ? from < pinned : middle < plan.line || (from < pinned && !running)
  var index = kept ? 0 : from < pinned ? pinned - 1 : pinned
  for (var i = kept ? 0 : pinned; i < (kept ? pinned : count); i++) {
    if (i === from) continue
    var start = plan.starts[i + 1]
    if (middle >= start + (i > from ? 0 : size)) index++
  }
  return { index: index, pinned: kept }
}

// Whether the session order still shows the pins in the order they are saved
// in. Pins set from outside the dock, such as a reset to the defaults, can
// disagree with it.
function orderKeepsPins(order, pins) {
  var items = (pins || []).map(function(key) { return { key: key } })
  var shown = orderItems(items, order)
  for (var i = 0; i < shown.length; i++) {
    if (shown[i].key !== pins[i]) return false
  }
  return true
}

// The order with key moved to index, counted once key has left its old slot.
function orderWithKeyAt(order, key, index) {
  var keys = (order || []).filter(function(other) { return other !== key })
  keys.splice(Math.max(0, Math.min(keys.length, index)), 0, key)
  return keys
}

// The pins to save for the dock's order: the pinned apps in that order, then
// pins the dock is not showing, because their app is not installed, as they
// were. pinned holds the pinned desktop ids as keys.
function pinsInOrder(order, pinned, allPinned) {
  var result = (order || []).filter(function(key) { return pinned[key] === true })
  for (var i = 0; i < (allPinned || []).length; i++) {
    if (result.indexOf(allPinned[i]) === -1 && (order || []).indexOf(allPinned[i]) === -1) result.push(allPinned[i])
  }
  return result
}

// The window a click on an app brings forward. Windows on the workspace in
// front of the user come first, then minimized ones, which come back to it,
// and only then those on other workspaces. Clicking again while one of them
// is focused moves on to the next in that order. Windows are
// { workspaceId, minimized, activated }.
function pickWindow(windows, workspaceId) {
  var list = windows || []
  if (list.length === 0) return -1

  function rank(window) {
    if (window.minimized) return 1
    return window.workspaceId === workspaceId ? 0 : 2
  }

  var order = list.map(function(window, index) { return index })
  order.sort(function(a, b) { return rank(list[a]) - rank(list[b]) || a - b })

  for (var i = 0; i < order.length; i++) {
    if (list[order[i]].activated) return order[(i + 1) % order.length]
  }
  return order[0]
}

// How large the dock is, in percent of its usual size.
function normalizeSize(value) {
  var percent = Number(value === undefined || value === null ? 100 : value)
  return isNaN(percent) ? 100 : Math.max(50, Math.min(200, Math.round(percent)))
}

// The gap between the icons, or the glass around them, in percent of the usual.
function normalizeRoom(value, least) {
  var percent = Number(value === undefined || value === null ? 100 : value)
  return isNaN(percent) ? 100 : Math.max(least, Math.min(200, Math.round(percent)))
}

// The scale the dock is drawn at: the one asked for, or less where that many
// slots, each `slot` long at a scale of 1, would run past the length there is.
// Two pixels a slot are left for the rounding of what is in it.
function fitScale(wanted, slots, slot, lines, length) {
  if (length <= 0) return wanted
  return Math.max(0.1, Math.min(wanted, (Math.floor((length - lines) / slots) - 2) / slot))
}

// How large the icon under the pointer grows, in percent: 100 is not at all.
function normalizeMagnification(value) {
  var percent = Number(value === undefined || value === null ? 115 : value)
  return isNaN(percent) ? 115 : Math.max(100, Math.min(200, Math.round(percent)))
}

// The layout with the slots about the pointer grown, the one under it by
// `grow` and those beside it by less the further off they are. What is under
// the pointer stays there and the rest make way to both sides, so a slot that
// grows never slides out from under it.
function magnify(plan, size, grow, pointer) {
  var at = Math.max(0, Math.min(plan.length, pointer))
  var grown = plan.starts.map(function(start) {
    var off = Math.min(1, Math.abs(start + size / 2 - at) / (size * 2.5))
    return grow * (1 + Math.cos(Math.PI * off)) / 2
  })
  function before(point) {
    var sum = 0
    for (var i = 0; i < grown.length; i++) sum += grown[i] * Math.max(0, Math.min(1, (point - plan.starts[i]) / size))
    return sum
  }
  var held = before(at)
  function moved(point) { return point + before(point) - held }
  return {
    grown: grown,
    starts: plan.starts.map(moved),
    line: moved(plan.line),
    trashLine: moved(plan.trashLine),
    start: moved(0),
    length: moved(plan.length) - moved(0)
  }
}

// The window a turn of the wheel over an app goes to: the next or the previous
// one, round and round. Minimized ones stay where they are, unless there is
// nothing else.
function cycleWindow(windows, step) {
  var list = windows || []
  var open = []
  for (var i = 0; i < list.length; i++) if (!list[i].minimized) open.push(i)
  if (open.length === 0) return list.length > 0 ? 0 : -1
  for (var j = 0; j < open.length; j++)
    if (list[open[j]].activated) return open[(j + step + open.length) % open.length]
  return open[step > 0 ? 0 : open.length - 1]
}

// The window a click on the app brings forward, or -1 to launch it instead.
// The mode is the app's X-Reynard-Dock-Click: "new" launches, since each
// window is wanted fresh, and "workspace" brings back a window only from the
// workspace in front of the user, since one elsewhere was opened for other
// work. Either way a minimized window comes back first, since the dock is
// the only way back to it. Any other mode picks among all the app's windows.
function pickClickWindow(mode, windows, workspaceId) {
  var list = windows || []
  if (mode !== "new" && mode !== "workspace") return pickWindow(list, workspaceId)

  var candidates = []
  for (var i = 0; i < list.length; i++) {
    if (list[i].minimized || (mode === "workspace" && list[i].workspaceId === workspaceId)) candidates.push(i)
  }
  var picked = pickWindow(candidates.map(function(index) { return list[index] }), workspaceId)
  return picked < 0 ? -1 : candidates[picked]
}

if (typeof module !== "undefined") {
  module.exports = {
    normalizePosition: normalizePosition,
    normalizeVisibility: normalizeVisibility,
    isVertical: isVertical,
    nearestEdge: nearestEdge,
    reservedByOthers: reservedByOthers,
    normalizeId: normalizeId,
    pinnedIds: pinnedIds,
    isDockWindow: isDockWindow,
    isMinimizedWorkspace: isMinimizedWorkspace,
    claimingEntryId: claimingEntryId,
    webAppEntryId: webAppEntryId,
    iconCandidates: iconCandidates,
    standInKey: standInKey,
    standsFor: standsFor,
    buildItems: buildItems,
    orderItems: orderItems,
    orderKeepsPins: orderKeepsPins,
    orderWithKeyAt: orderWithKeyAt,
    inSections: inSections,
    layout: layout,
    dropSpot: dropSpot,
    pinsInOrder: pinsInOrder,
    pickWindow: pickWindow,
    pickClickWindow: pickClickWindow,
    cycleWindow: cycleWindow,
    normalizeSize: normalizeSize,
    normalizeRoom: normalizeRoom,
    fitScale: fitScale,
    normalizeMagnification: normalizeMagnification,
    magnify: magnify
  }
}
