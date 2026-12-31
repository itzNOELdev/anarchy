// What the panel, the bar and the dock make of the helper's lines (backstage/src/engine/talk.rs).
// `t` is I18n.t and `tn` is I18n.tn.

var TABS = ["apps", "processor", "saved"]
var MEGABYTE = 1048576
var GIGABYTE = 1073741824
// How long the chart is, in hours.
var HOURS = 24

function parse(line) {
  try {
    var said = JSON.parse(line)
    if (!said || !Array.isArray(said.apps)) return null
    said.apps = said.apps.filter(function(app) { return app && typeof app === "object" })
    return said
  } catch (e) {
    return null
  }
}

function number(value) {
  var n = Number(value)
  return isFinite(n) && n > 0 ? n : 0
}

// ---- the bar and the dock

// What the bar's icon counts: apps, or parked cores while no app is.
function count(brief) {
  if (!brief || !brief.on) return 0
  return number(brief.paused) + number(brief.slowed) || number(brief.parked)
}

// "3 paused, 2 slowed down", or what else there is to say.
function summary(brief, t, tn) {
  if (!brief) return t("backstage.notRunning")
  if (!brief.on) return t("backstage.isOff")
  if (brief.resting) return t("backstage.isResting")
  var parts = []
  if (brief.hold) parts.push(brief.hold)
  if (brief.paused) parts.push(tn("backstage.countPaused", brief.paused).arg(brief.paused))
  if (brief.slowed) parts.push(tn("backstage.countSlowed", brief.slowed).arg(brief.slowed))
  if (brief.parked) parts.push(tn("backstage.countParked", brief.parked).arg(brief.parked))
  return parts.length ? parts.join(", ") : t("backstage.nothing")
}

function address(value) {
  return String(value || "").replace(/^0x/, "").toLowerCase()
}

// The level of an app's windows together, for the dock: paused only when each of them is.
function levelOf(brief, addresses) {
  if (!brief || !addresses || !addresses.length) return "full"
  var wanted = addresses.map(address)
  var found = 0
  for (var app of brief.apps) {
    var here = (app.windows || []).filter(function(window) { return wanted.indexOf(address(window)) !== -1 }).length
    if (here > 0 && app.level !== "paused") return "full"
    found += here
  }
  return found === wanted.length ? "paused" : "full"
}

// Whether all of these windows are of apps that always run at full speed.
function alwaysFull(brief, addresses) {
  if (!brief || !addresses || !addresses.length) return false
  var always = (brief.always || []).map(address)
  return addresses.every(function(one) { return always.indexOf(address(one)) !== -1 })
}

function appWith(brief, windowAddress) {
  var wanted = address(windowAddress)
  if (!brief || !wanted) return null
  for (var app of brief.apps) if ((app.windows || []).some(function(window) { return address(window) === wanted })) return app
  return null
}

// ---- the Apps tab

function byName(a, b) {
  return String(a.name).localeCompare(String(b.name)) || number(a.copy) - number(b.copy) || (a.key < b.key ? -1 : 1)
}

// Paused, slowed down, running, and what has no window, each by name, so that no row
// changes places because of what it happens to use.
function groups(full) {
  var out = { paused: [], slowed: [], running: [], background: [] }
  if (!full) return out
  for (var app of full.apps) (app.level === "paused" ? out.paused : app.level === "slowed" ? out.slowed : out.running).push(app)
  out.background = (full.background || []).slice()
  for (var name in out) out[name].sort(byName)
  return out
}

// The rows from top to bottom, for the keyboard and for where each is drawn.
function rows(full) {
  var sorted = groups(full)
  var out = []
  for (var name of ["paused", "slowed", "running", "background"]) {
    sorted[name].forEach(function(app, at) {
      out.push({ key: app.key || app.unit, group: name, first: at === 0 })
    })
  }
  return out
}

function move(at, by, length) {
  if (length < 1) return -1
  if (at < 0) return by > 0 ? 0 : length - 1
  return Math.max(0, Math.min(length - 1, at + by))
}

function nextTab(tab, by) {
  return TABS[(Math.max(0, TABS.indexOf(tab)) + by + TABS.length) % TABS.length]
}

function duration(seconds, t) {
  seconds = Math.floor(number(seconds))
  if (seconds < 60) return t("backstage.seconds").arg(seconds)
  var minutes = Math.floor(seconds / 60)
  if (minutes < 60) return t("backstage.minutes").arg(minutes)
  var hours = Math.floor(minutes / 60)
  if (hours < 48) return t("backstage.hours").arg(hours).arg(("0" + minutes % 60).slice(-2))
  return t("backstage.days").arg(Math.floor(hours / 24))
}

function bytes(value) {
  var n = number(value)
  if (n >= GIGABYTE) {
    var big = n / GIGABYTE
    return (big >= 10 ? Math.round(big) : Math.round(big * 10) / 10) + " GB"
  }
  return Math.round(n / MEGABYTE) + " MB"
}

// The helper counts in percent of one core. Everything here is a share of the whole processor.
function threads(full) {
  var all = full && full.cores && full.cores.all || []
  return Math.max(1, all.reduce(function(sum, core) { return sum + (core.threads || []).length }, 0))
}

function share(percent, full) {
  var of = number(percent) / threads(full)
  return (of >= 10 ? Math.round(of) : Math.round(of * 10) / 10) + "%"
}

// Why an app is kept running, in a few words.
function why(app, t) {
  var code = String(app.why || "")
  var at = code.indexOf(":")
  var kind = at < 0 ? code : code.slice(0, at)
  var name = at < 0 ? "" : code.slice(at + 1)
  switch (kind) {
  case "shown": return app.active ? t("backstage.why.active") : t("backstage.why.shown")
  case "leaving": return t("backstage.why.leaving")
  case "woken": return t("backstage.why.woken")
  case "full": return t("backstage.why.full")
  case "left": return t("backstage.why.left")
  case "outside": return t("backstage.why.outside")
  case "off": return t("backstage.why.off")
  case "shared": return t("backstage.why.shared")
  case "sound": return t("backstage.why.sound")
  case "microphone": return t("backstage.why.microphone")
  case "camera": return t("backstage.why.camera")
  case "sharing": return t("backstage.why.sharing")
  case "serving": return name ? t("backstage.why.servingName").arg(name) : t("backstage.why.serving")
  case "server": return t("backstage.why.server")
  case "command": return name ? t("backstage.why.command").arg(name) : t("backstage.why.working")
  case "agent": return name ? t("backstage.why.agentName").arg(name) : t("backstage.why.agent")
  case "working": return t("backstage.why.working")
  case "copied": return t("backstage.why.copied")
  case "asked": return t("backstage.why.asked")
  case "downloads": return t("backstage.why.downloads")
  }
  return ""
}

function limits(app) {
  var out = {}
  for (var from of [app.rule, app.once]) for (var name in from || {}) out[name] = String(from[name])
  return out
}

function limitText(app, t) {
  var has = limits(app)
  var parts = []
  if (has.cores) parts.push(has.cores === "fast" ? t("backstage.limit.fast") : has.cores === "slow" ? t("backstage.limit.slow") : t("backstage.limit.cores").arg(has.cores))
  if (has.priority) parts.push(has.priority === "low" ? t("backstage.limit.low") : t("backstage.limit.high"))
  if (has.processor) parts.push(t("backstage.limit.processor").arg(parseInt(has.processor)))
  if (has.memory) parts.push(t("backstage.limit.memory").arg(bytes(toBytes(has.memory))))
  return parts.join(" · ")
}

function toBytes(text) {
  var match = /^\s*([\d.]+)\s*([MG]?)i?B?\s*$/i.exec(String(text))
  if (!match) return 0
  var unit = match[2].toUpperCase()
  return number(match[1]) * (unit === "G" ? GIGABYTE : unit === "M" ? MEGABYTE : 1)
}

// The line under an app's name.
function line(app, t) {
  var parts = []
  if (app.problem) return String(app.problem)
  if (app.level === "paused") {
    parts.push(app.byHand ? t("backstage.pausedByHand") : t("backstage.pausedFor").arg(duration(app.hiddenFor, t)))
  } else if (app.level === "slowed") {
    var busy = ["slowed", "hand", "paused", "leaving", ""].indexOf(String(app.why || "")) < 0 ? why(app, t) : ""
    if (busy) parts.push(t("backstage.slowedBusy").arg(busy.charAt(0).toLowerCase() + busy.slice(1)))
    else if (typeof app.due === "number") parts.push(t("backstage.slowedDue").arg(duration(app.due, t)))
    else parts.push(t("backstage.slowedHidden"))
  } else parts.push(why(app, t))
  parts.push(limitText(app, t))
  return parts.filter(function(part) { return part }).join(" · ")
}

// Whether it would be paused at all, once hidden.
function pauses(app, full) {
  var settings = full && full.settings || {}
  var usual = settings[full && (full.battery || full.saver) ? "battery" : "plugged"] || ""
  return /pause/.test(limits(app).hidden || usual)
}

// How much of the wait for a pause is over, or -1 while it isn't waiting for one.
function waited(app) {
  if (app.level !== "slowed" || typeof app.due !== "number" || !(app.wait > 0)) return -1
  return Math.max(0, Math.min(1, 1 - app.due / app.wait))
}

// ---- its limits

// A little more than half of what it uses, up to what the computer has.
function memorySteps(app, all) {
  var least = Math.max(number(app.memory) * 0.55, 256 * MEGABYTE)
  var out = []
  for (var gigabytes of [0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4, 6, 8, 12, 16, 24, 32, 48, 64, 96, 128]) {
    var step = gigabytes * GIGABYTE
    if (step >= least && step < all) out.push(step)
  }
  // The last is no limit at all.
  return out.concat([0])
}

function memoryAt(app, all) {
  var steps = memorySteps(app, all)
  var has = toBytes(limits(app).memory || 0)
  if (!has) return steps.length - 1
  for (var i = 0; i < steps.length - 1; i++) if (steps[i] >= has) return i
  return Math.max(0, steps.length - 2)
}

// Whether what it has is only for this time.
function onlyNow(app) {
  return !Object.keys(app.rule || {}).length
}

function limitWords(app, name, value, once) {
  return ["limit", app.key, "--" + name, String(value)].concat(once ? ["--once"] : [])
}

// Everything it has, kept from now on, or only for this time.
function keepWords(app, once) {
  var has = limits(app)
  var names = Object.keys(has)
  if (!names.length) return []
  var all = ["limit", app.key]
  var none = ["limit", app.key]
  for (var name of names) {
    all.push("--" + name, has[name])
    none.push("--" + name, "none")
  }
  return once ? [none, all.concat(["--once"])] : [all]
}

// ---- the Processor tab

function cores(full) {
  var given = full && full.cores
  var all = given && given.all || []
  if (!given || !given.mixed) return [{ kind: "all", cores: all }]
  return [
    { kind: "fast", cores: all.filter(function(core) { return core.fast }) },
    { kind: "slow", cores: all.filter(function(core) { return !core.fast }) }
  ].filter(function(kind) { return kind.cores.length })
}

function allParked(kind) {
  return kind.cores.length > 0 && kind.cores.every(function(core) { return core.parked })
}

// [0,1,2,5] as "0-2,5".
function list(numbers) {
  var sorted = numbers.slice().sort(function(a, b) { return a - b })
  var out = []
  for (var i = 0; i < sorted.length; i++) {
    var from = sorted[i]
    while (sorted[i + 1] === sorted[i] + 1) i++
    out.push(from === sorted[i] ? String(from) : from + "-" + sorted[i])
  }
  return out.join(",")
}

function unlist(text) {
  var out = []
  for (var part of String(text || "").split(",")) {
    var ends = /^\s*(\d+)(?:-(\d+))?\s*$/.exec(part)
    if (!ends) continue
    for (var i = Number(ends[1]); i <= Math.min(Number(ends[2] || ends[1]), 4096); i++) if (out.indexOf(i) < 0) out.push(i)
  }
  return out
}

function threadsOf(wanted) {
  return wanted.reduce(function(all, core) { return all.concat(core.threads) }, [])
}

// What to park so that these change, the others staying as they are.
function parkWords(full, changed) {
  var all = full.cores.all
  var park = !changed.every(function(core) { return core.parked })
  var ids = changed.map(function(core) { return core.id })
  var parked = all.filter(function(core) { return ids.indexOf(core.id) >= 0 ? park : core.parked })
  return ["park", parked.length ? list(threadsOf(parked)) : "none"]
}

// The cores an app may use, with one of them changed. All of them is any.
function chosen(full, app, core) {
  var all = full.cores.all
  var now = coresOf(full, app)
  var had = now.some(function(one) { return one.id === core.id })
  var next = all.filter(function(one) { return one.id === core.id ? !had : now.some(function(other) { return other.id === one.id }) })
  return next.length === 0 ? "" : next.length === all.length ? "any" : list(threadsOf(next))
}

function coresOf(full, app) {
  var all = full && full.cores && full.cores.all || []
  var has = limits(app).cores || ""
  if (has === "fast" || has === "slow") return all.filter(function(core) { return core.fast === (has === "fast") })
  var some = unlist(has)
  return some.length ? all.filter(function(core) { return core.threads.some(function(thread) { return some.indexOf(thread) >= 0 }) }) : all
}

function busiest(full, most) {
  var apps = (full && full.apps || []).slice()
  apps.sort(function(a, b) { return number(b.processor) - number(a.processor) || byName(a, b) })
  return apps.filter(function(app) { return number(app.processor) > 0 }).slice(0, most)
}

// ---- the Saved tab

// The last 24 hours, the one it is now last. Those with nothing in them are there too.
function hours(saved, now) {
  var last = Math.floor(now / 3600)
  var known = {}
  for (var hour of saved && saved.hours || []) if (hour) known[hour.hour] = hour
  var out = []
  for (var at = last - HOURS + 1; at <= last; at++) {
    var had = known[at] || {}
    out.push({ at: at, processor: number(had.processor), battery: number(had.battery), paused: number(had.paused), apps: had.apps || {} })
  }
  return out
}

function heights(list) {
  var most = Math.max.apply(null, list.map(function(hour) { return hour.processor }))
  return list.map(function(hour) { return most > 0 ? hour.processor / most : 0 })
}

// Since midnight, here.
function today(list, now) {
  var day = new Date(now * 1000).toDateString()
  var out = { processor: 0, battery: 0, paused: 0 }
  for (var hour of list) {
    if (new Date(hour.at * 3600000).toDateString() !== day) continue
    for (var name in out) out[name] += hour[name]
  }
  return out
}

// The apps that were backstage the longest in those hours, in minutes.
function longest(list, most) {
  var sums = {}
  for (var hour of list) for (var name in hour.apps) sums[name] = (sums[name] || 0) + number(hour.apps[name])
  return Object.keys(sums).map(function(name) { return { class: name, minutes: sums[name] } })
    .filter(function(app) { return app.minutes >= 1 })
    .sort(function(a, b) { return b.minutes - a.minutes || (a.class < b.class ? -1 : 1) }).slice(0, most)
}

function waitWhy(code, t) {
  switch (code) {
  case "often": return t("backstage.wait.often")
  case "seldom": return t("backstage.wait.seldom")
  case "restless": return t("backstage.wait.restless")
  case "heavy": return t("backstage.wait.heavy")
  case "low": return t("backstage.wait.low")
  case "battery": return t("backstage.wait.battery")
  case "fullscreen": return t("backstage.wait.fullscreen")
  }
  return ""
}

if (typeof module !== "undefined") {
  module.exports = {
    parse: parse, count: count, summary: summary, levelOf: levelOf, alwaysFull: alwaysFull, appWith: appWith, groups: groups, rows: rows, move: move,
    nextTab: nextTab, duration: duration, bytes: bytes, share: share, why: why, limitText: limitText, toBytes: toBytes, line: line,
    waited: waited, pauses: pauses, memorySteps: memorySteps, memoryAt: memoryAt, onlyNow: onlyNow, limitWords: limitWords, keepWords: keepWords,
    cores: cores, allParked: allParked, list: list, unlist: unlist, parkWords: parkWords, chosen: chosen, coresOf: coresOf,
    busiest: busiest, hours: hours, heights: heights, today: today, longest: longest, waitWhy: waitWhy
  }
}
