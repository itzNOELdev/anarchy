// What the lock screen decides, kept free of Qt so it can be tested under node
// (test/shell.d/lock-model-test.sh).

var SCREEN_OFF_SECONDS = 30
// How long nobody has to touch anything for the lock screen to settle.
var SETTLE_MS = 6000
var HINT_LENGTH = 120
var SHAPES = ["theme", "square", "rounded", "squircle", "circle"]

function seconds(value, fallback, least) {
  var number = Number(value)
  if (value === null || value === undefined || value === "" || !isFinite(number) || number < 0) return fallback
  if (number === 0) return 0
  return Math.max(least, Math.round(number))
}

function share(value, fallback) {
  var number = Number(value)
  if (value === null || value === undefined || value === "" || !isFinite(number)) return fallback
  return Math.min(1, Math.max(0, number))
}

// The `lock` section of shell.json. Whatever is missing or isn't usable takes
// its default by itself, so one bad value doesn't cost the others.
function settings(config) {
  var from = config && typeof config === "object" && !Array.isArray(config) ? config : {}
  return {
    hint: hintText(from.hint),
    media: from.media !== false,
    layout: from.layout !== false,
    power: from.power !== false,
    picture: from.picture !== false,
    pictureShape: SHAPES.indexOf(from.pictureShape) !== -1 ? from.pictureShape : "theme",
    rest: from.rest !== false,
    blur: share(from.blur, 1),
    dim: share(from.dim, 0.3),
    timeFormat: typeof from.timeFormat === "string" ? from.timeFormat : "",
    dateFormat: typeof from.dateFormat === "string" ? from.dateFormat : "",
    screenOff: seconds(from.screenOff, SCREEN_OFF_SECONDS, 5),
    sleep: seconds(from.sleep, 0, 60)
  }
}

// A hint is one line, however it was written.
function hintText(value) {
  if (typeof value !== "string") return ""
  return value.replace(/[\x00-\x1f\x7f-\x9f\u2028\u2029]+/g, " ").trim().substring(0, HINT_LENGTH)
}

// Whether the hint gives the password away. Capitals and spaces don't hide it.
function hintTells(hint, password) {
  var plain = function(text) { return String(text || "").toLowerCase().replace(/\s+/g, "") }
  var secret = plain(password)
  return secret !== "" && plain(hint).indexOf(secret) !== -1
}

// The region's long date without its year, which nobody asks a lock screen for.
function dateFormat(longFormat) {
  var text = String(longFormat || "")
    .replace(/^y+[^\w']*\s*/, "")
    .replace(/[\s,./-]*('[^']*'\s*)?y+(\s*'[^']*')?\.?\s*$/, "")
    .trim()
  return text === "" || /y/.test(text.replace(/'[^']*'/g, "")) ? "dddd, d MMMM" : text
}

// Hours the way the bar's clock writes them, so the two never disagree; the
// region's own way when there is no clock on the bar. `layout` is bar.layout.
function timeFormat(layout, regional) {
  var sections = layout && typeof layout === "object" ? layout : {}
  for (var section in sections) {
    var entries = Array.isArray(sections[section]) ? sections[section] : []
    for (var i = 0; i < entries.length; i++) {
      var entry = entries[i]
      if (!entry || (entry.id !== "anarchy.clock" && !/\.clock$/.test(String(entry.id || "")))) continue
      var format = String(entry.format || "HH").replace(/'[^']*'/g, "")
      if (/H/.test(format)) return "HH:mm"
      if (/h/.test(format)) return /ap/i.test(format) ? "h:mm AP" : "h:mm"
    }
  }
  return regional || "HH:mm"
}

// Whether Caps Lock is on, told from a letter just typed: true, false, or null
// for a key that says nothing about it.
function capsFromKey(text, shift) {
  if (typeof text !== "string" || text.length !== 1 || text.toLowerCase() === text.toUpperCase()) return null
  return (text === text.toUpperCase()) !== !!shift
}

// A picture from the computer itself. One at a web address would tell its server
// when the locked computer is on, and to whom.
function localPicture(url) {
  var text = String(url || "")
  return /^(file:\/\/\/|data:image\/)/i.test(text) ? text : ""
}

// What xkbcli lists, by layout and variant: { "us|colemak": { brief, name } }.
function layoutNames(text) {
  var names = {}
  var entry = null
  String(text || "").split("\n").forEach(function(line) {
    if (/^\S/.test(line)) entry = null
    var start = line.match(/^- layout: (.*)$/)
    if (start) {
      entry = { layout: unquoted(start[1]), variant: "", brief: "" }
      return
    }
    if (/^- /.test(line)) entry = null
    var field = entry && line.match(/^  (variant|brief|description): (.*)$/)
    if (!field) return
    if (field[1] === "description") {
      names[entry.layout + "|" + entry.variant] = { brief: entry.brief, name: unquoted(field[2]) }
      entry = null
    } else {
      entry[field[1]] = unquoted(field[2])
    }
  })
  return names
}

function unquoted(text) {
  var value = String(text).trim()
  return /^'.*'$/.test(value) ? value.slice(1, -1).replace(/''/g, "'") : value
}

// The layouts to choose from, in Hyprland's order: [{ code, name }].
function layoutList(keyboard, names) {
  if (!keyboard || !keyboard.layout) return []
  var layouts = String(keyboard.layout).split(",")
  var variants = String(keyboard.variant || "").split(",")
  return layouts.map(function(layout, i) {
    var id = layout.trim()
    var variant = String(variants[i] || "").trim()
    var known = names && Object.prototype.hasOwnProperty.call(names, id + "|" + variant) ? names[id + "|" + variant] : null
    var brief = known && known.brief ? known.brief.split("-")[0] : id
    return {
      code: brief.substring(0, 3).toUpperCase(),
      name: known ? known.name : (variant ? id + " " + variant : id)
    }
  })
}

// The next thing Tab stops at, "" being the password. `spots` holds what is on
// the screen now, in order.
function nextSpot(spots, current, step) {
  var ring = [""].concat(spots)
  var at = Math.max(0, ring.indexOf(current))
  return ring[(at + step + ring.length) % ring.length]
}

// One command for hyprctl that moves every keyboard sharing the list. A name
// that could end the command early is left out.
function switchCommand(names, index) {
  return (names || []).filter(function(name) { return /^[^;\s]+$/.test(name) })
    .map(function(name) { return "switchxkblayout " + name + " " + Number(index) }).join(" ; ")
}

if (typeof module !== "undefined") {
  module.exports = {
    settings: settings, hintText: hintText, hintTells: hintTells, dateFormat: dateFormat, timeFormat: timeFormat, capsFromKey: capsFromKey, localPicture: localPicture,
    layoutNames: layoutNames, layoutList: layoutList, nextSpot: nextSpot, switchCommand: switchCommand
  }
}
