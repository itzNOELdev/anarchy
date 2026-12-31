// What the Zones editor does to a set of areas. An area has its x, y, w and h
// in shares of the screen, and over when it lies on the others, which fill the
// screen between them. Nothing here changes the list it is given.

var SMALLEST = 0.08
var MOST = 20
var NEAR = 0.002

function near(a, b) {
  return Math.abs(a - b) < NEAR
}

function parse(text) {
  return String(text || "").split(" ").filter(function(area) { return area }).map(function(area) {
    var part = area.split(",")
    return { x: Number(part[0]), y: Number(part[1]), w: Number(part[2]), h: Number(part[3]), over: part[4] === "over" }
  })
}

function format(areas) {
  function share(value) { return String(Math.round(value * 100000) / 100000) }
  return areas.map(function(area) {
    // Rounded at its edges, so that areas side by side still meet.
    var x = share(area.x), y = share(area.y)
    return [x, y, share(area.x + area.w - x), share(area.y + area.h - y)].join(",") + (area.over ? ",over" : "")
  }).join(" ")
}

// A set lies on its side on an upright screen.
function flip(areas) {
  return areas.map(function(area) {
    return { x: area.y, y: area.x, w: area.h, h: area.w, over: area.over }
  })
}

function copy(areas) {
  return areas.map(function(area) { return Object.assign({}, area) })
}

function canSplit(areas, index, axis) {
  return areas.length < MOST && !areas[index].over && areas[index][axis === "x" ? "w" : "h"] >= SMALLEST * 2
}

// Axis "x" puts the halves side by side, and "y" one above the other.
function split(areas, index, axis, at) {
  if (!canSplit(areas, index, axis)) return areas
  var size = axis === "x" ? "w" : "h"
  var next = copy(areas)
  var first = next[index]
  var second = Object.assign({}, first)
  var end = first[axis] + first[size]
  at = Math.max(first[axis] + SMALLEST, Math.min(end - SMALLEST, at))
  first[size] = at - first[axis]
  second[axis] = at
  second[size] = end - at
  next.splice(index + 1, 0, second)
  return next
}

// The whole line between areas near a point: every area that ends or begins on
// it, as far as moving one of them moves the next.
function lineAt(areas, x, y, reachX, reachY) {
  var best = null
  ;["x", "y"].forEach(function(axis) {
    var size = axis === "x" ? "w" : "h"
    var along = axis === "x" ? "y" : "x"
    var length = axis === "x" ? "h" : "w"
    var point = axis === "x" ? x : y
    var beside = axis === "x" ? y : x
    var reach = axis === "x" ? reachX : reachY
    areas.forEach(function(area) {
      var at = area[axis] + area[size]
      var distance = Math.abs(at - point) / reach
      if (area.over || at > 1 - NEAR || distance > 1 || beside < area[along] || beside > area[along] + area[length]) return
      if (!best || distance < best.distance) best = { axis: axis, at: at, from: area[along], to: area[along] + area[length], distance: distance }
    })
  })
  if (!best) return null

  var axis = best.axis
  var size = axis === "x" ? "w" : "h"
  var along = axis === "x" ? "y" : "x"
  var length = axis === "x" ? "h" : "w"
  var before = [], after = []
  for (var grew = true; grew;) {
    grew = false
    areas.forEach(function(area, index) {
      if (area.over || before.indexOf(index) >= 0 || after.indexOf(index) >= 0) return
      if (area[along] > best.to - NEAR || area[along] + area[length] < best.from + NEAR) return
      if (near(area[axis] + area[size], best.at)) before.push(index)
      else if (near(area[axis], best.at)) after.push(index)
      else return
      best.from = Math.min(best.from, area[along])
      best.to = Math.max(best.to, area[along] + area[length])
      grew = true
    })
  }
  return { axis: axis, at: best.at, from: best.from, to: best.to, before: before, after: after }
}

function moveLine(areas, line, to) {
  var size = line.axis === "x" ? "w" : "h"
  var least = Math.max.apply(null, line.before.map(function(index) { return areas[index][line.axis] })) + SMALLEST
  var most = Math.min.apply(null, line.after.map(function(index) { return areas[index][line.axis] + areas[index][size] })) - SMALLEST
  if (least > most) return areas
  to = Math.max(least, Math.min(most, to))
  var next = copy(areas)
  line.before.forEach(function(index) { next[index][size] = to - next[index][line.axis] })
  line.after.forEach(function(index) {
    next[index][size] += next[index][line.axis] - to
    next[index][line.axis] = to
  })
  return next
}

// Without an area, whose room goes to the fewest neighbours that fill a whole
// side of it. Nothing when it can't be removed.
function without(areas, index) {
  var gone = areas[index]
  if (gone.over) return areas.filter(function(area, at) { return at !== index })

  var best = null
  ;["x", "y"].forEach(function(axis) {
    var size = axis === "x" ? "w" : "h"
    var along = axis === "x" ? "y" : "x"
    var length = axis === "x" ? "h" : "w"
    ;[true, false].forEach(function(before) {
      var filled = 0
      var side = []
      areas.forEach(function(area, at) {
        if (at === index || area.over) return
        if (!near(before ? area[axis] + area[size] : area[axis], before ? gone[axis] : gone[axis] + gone[size])) return
        if (area[along] < gone[along] - NEAR || area[along] + area[length] > gone[along] + gone[length] + NEAR) return
        side.push(at)
        filled += area[length]
      })
      if (side.length && near(filled, gone[length]) && (!best || side.length < best.side.length))
        best = { side: side, axis: axis, size: size, before: before }
    })
  })
  if (!best) return null

  var next = copy(areas)
  best.side.forEach(function(at) {
    next[at][best.size] += gone[best.size]
    if (!best.before) next[at][best.axis] = gone[best.axis]
  })
  next.splice(index, 1)
  return next
}

// Where a line is let go: on a half, third or quarter of the screen or of what
// is split, or level with another line, when one is close.
function snap(areas, axis, value, reach, within) {
  var size = axis === "x" ? "w" : "h"
  var spots = [1 / 4, 1 / 3, 1 / 2, 2 / 3, 3 / 4]
  if (within) spots.push(within[axis] + within[size] / 2)
  areas.forEach(function(area) { if (!area.over) spots.push(area[axis]) })
  var best = value
  spots.forEach(function(spot) {
    if (Math.abs(spot - value) < reach && (best === value || Math.abs(spot - value) < Math.abs(best - value))) best = spot
  })
  return best
}

// Small windows go last, so that the areas under them are filled first.
function addOver(areas) {
  if (areas.length >= MOST) return areas
  var step = 0.04 * (areas.filter(function(area) { return area.over }).length % 8)
  return copy(areas).concat([{ x: 0.7 - step, y: 0.65 - step, w: 0.285, h: 0.32, over: true }])
}

function moveOver(areas, index, x, y) {
  var next = copy(areas)
  next[index].x = Math.max(0, Math.min(1 - next[index].w, x))
  next[index].y = Math.max(0, Math.min(1 - next[index].h, y))
  return next
}

function sizeOver(areas, index, right, bottom) {
  var next = copy(areas)
  next[index].w = Math.max(SMALLEST, Math.min(1, right) - next[index].x)
  next[index].h = Math.max(SMALLEST, Math.min(1, bottom) - next[index].y)
  return next
}

if (typeof module !== "undefined") {
  module.exports = { parse, format, flip, split, lineAt, moveLine, without, addOver, moveOver, sizeOver }
}
