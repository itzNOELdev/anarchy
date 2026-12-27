// The app launcher's five looks and what each has until the user chooses
// otherwise: icon size in pixels, columns, whole rows shown, and whether it
// starts with the apps launched last and offers the categories.
var STYLES = {
  compact: { icon: 58, columns: 5, rows: 3, recent: true, categories: false },
  grid: { icon: 56, columns: 7, rows: 4, recent: false, categories: false },
  list: { icon: 32, columns: 1, rows: 9, recent: true, categories: false },
  details: { icon: 32, columns: 1, rows: 9, recent: true, categories: false },
  drawer: { icon: 52, columns: 7, rows: 3, recent: false, categories: true }
}

// shell.json's launcher section, with anything missing or out of range as the
// style has it.
function settings(config) {
  var chosen = config || {}
  var name = Object.prototype.hasOwnProperty.call(STYLES, String(chosen.style)) ? String(chosen.style) : "compact"
  var look = STYLES[name]
  var lines = name === "list" || name === "details"
  var size = Number(chosen.iconSize)
  var columns = Number(chosen.columns)
  return {
    style: name,
    lines: lines,
    icon: look.icon * (size >= 50 && size <= 200 ? size : 100) / 100,
    columns: !lines && Number.isInteger(columns) && columns >= 3 && columns <= 10 ? columns : look.columns,
    rows: look.rows,
    recent: typeof chosen.recent === "boolean" ? chosen.recent : look.recent,
    categories: typeof chosen.categories === "boolean" ? chosen.categories : look.categories,
    names: lines || chosen.names !== false
  }
}

var CATEGORIES = ["all", "work", "media", "games", "system"]

// Desktop entries list several categories, general and particular, so the first
// of these to match decides: Steam is a game before it is a network app, and an
// editor is for work before it is a utility.
var RULES = [
  ["games", ["Game"]],
  ["work", ["Office", "Development", "Education", "Science"]],
  ["media", ["AudioVideo", "Audio", "Video", "Graphics"]],
  ["system", ["System", "Settings"]],
  ["work", ["Network"]],
  ["system", ["Utility"]]
]

function category(categories) {
  var list = categories || []
  for (var i = 0; i < RULES.length; i++) {
    if (RULES[i][1].some(function(name) { return list.indexOf(name) >= 0 })) return RULES[i][0]
  }
  return ""
}

// The apps launched last, newest first, of those still installed.
function recentEntries(ids, entries, most) {
  var byId = {}
  entries.forEach(function(entry) { byId[String(entry.id)] = entry })
  return (ids || []).map(function(id) { return byId[id] }).filter(Boolean).slice(0, most)
}

function withRecent(ids, id, most) {
  return [id].concat((ids || []).filter(function(other) { return other !== id })).slice(0, most)
}

// Where an arrow key takes the selection. The apps count from 0, and the row of
// recent ones above them from -recents to -1.
function moved(index, dx, dy, columns, recents, count) {
  if (dx !== 0) return Math.max(-recents, Math.min(count - 1, index + dx))
  if (index < 0) return dy > 0 && count > 0 ? Math.min(count - 1, index + recents) : index
  if (dy < 0 && index < columns) return recents > 0 ? Math.min(-1, index - recents) : 0
  return Math.max(0, Math.min(count - 1, index + dy * columns))
}

if (typeof module !== "undefined") {
  module.exports = {
    CATEGORIES: CATEGORIES,
    settings: settings,
    category: category,
    recentEntries: recentEntries,
    withRecent: withRecent,
    moved: moved
  }
}
