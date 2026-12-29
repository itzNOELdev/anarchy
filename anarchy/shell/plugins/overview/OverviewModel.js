.pragma library

// Where the cards of the workspaces go, and the windows on them. A card is a
// workspace made smaller, so everything on it is in the workspace's own pixels
// and only the card is scaled.

// The largest scale at which so many cards fit in the room, and in how many
// columns. `label` is what each has under it.
function fit(count, area, room, label, gap) {
  var best = { scale: 0, columns: 1, rows: 1 }
  for (var columns = 1; columns <= count; columns++) {
    var rows = Math.ceil(count / columns)
    var scale = Math.min((room.w - (columns - 1) * gap) / columns / area.w, (room.h - rows * label - (rows - 1) * gap) / rows / area.h)
    if (scale > best.scale) best = { scale: scale, columns: columns, rows: rows }
  }
  return best
}

// Cards smaller than this can't be read, so the rest go on another page.
var SMALLEST = 0.26
// One or two needn't fill the screen.
var LARGEST = 0.5

function arrange(count, area, room, label, gap) {
  var perPage = 1
  while (perPage < count && fit(perPage + 1, area, room, label, gap).scale >= SMALLEST) perPage++
  var paged = count > perPage
  var grid = fit(Math.min(count, perPage), area, room, label, gap)
  // A full last row, for every page to have the same places.
  if (paged) perPage = grid.columns * grid.rows
  var scale = Math.min(LARGEST, grid.scale)
  var w = area.w * scale, h = area.h * scale
  var top = room.y + (room.h - grid.rows * (h + label) - (grid.rows - 1) * gap) / 2
  var cards = []
  for (var i = 0; i < count; i++) {
    var spot = i % perPage, row = Math.floor(spot / grid.columns)
    var inRow = paged ? grid.columns : Math.min(grid.columns, count - row * grid.columns)
    var left = room.x + (room.w - inRow * w - (inRow - 1) * gap) / 2
    cards.push({ page: Math.floor(i / perPage), x: left + spot % grid.columns * (w + gap), y: top + row * (h + label + gap) })
  }
  return { cards: cards, scale: scale, columns: grid.columns, perPage: perPage, pages: Math.ceil(count / perPage) }
}

// Whether any of a window is on its workspace's screen.
function within(window, area) {
  return window.x < area.w && window.y - window.bar < area.h && window.x + window.w > 0 && window.y + window.h > 0
}

// What is left of a box once another lies over part of it, in up to four pieces.
function uncovered(box, over) {
  var left = Math.max(box.l, over.l), top = Math.max(box.t, over.t), right = Math.min(box.r, over.r), bottom = Math.min(box.b, over.b)
  if (left >= right || top >= bottom) return [box]
  return [
    { l: box.l, t: box.t, r: box.r, b: top }, { l: box.l, t: bottom, r: box.r, b: box.b },
    { l: box.l, t: top, r: left, b: bottom }, { l: right, t: top, r: box.r, b: bottom }
  ].filter(function(piece) { return piece.r > piece.l && piece.b > piece.t })
}

// Whether none of a window can be seen: the front card of a Deck lies over all
// the others, and a few floating windows may together. The later ones in the
// list are above. Gaps and borders of a few pixels don't count.
function buried(list, index, area) {
  var under = list[index], slack = 4
  // One that has just closed is still asked about once.
  if (!under) return true
  var seen = [{ l: Math.max(0, under.x), t: Math.max(0, under.y), r: Math.min(area.w, under.x + under.w), b: Math.min(area.h, under.y + under.h) }]
  for (var i = index + 1; i < list.length && seen.length > 0; i++) {
    var over = list[i]
    if (over.behind) continue
    var box = { l: over.x - slack, t: over.y - over.bar - slack, r: over.x + over.w + slack, b: over.y + over.h + slack }
    seen = seen.reduce(function(rest, piece) { return rest.concat(uncovered(piece, box)) }, [])
  }
  return seen.length === 0
}

// Where a window is shown on its card. One that fills the screen, the bar's part
// too, is made to fit as far as the card has gone from being the desktop.
function placed(window, area, far) {
  if (!window.full || far === 0) return window
  var scale = 1 + (Math.min(area.w / window.w, area.h / window.h) - 1) * far
  return {
    x: window.x * (1 - far) + (area.w - window.w * scale) / 2 * far,
    y: window.y * (1 - far) + (area.h - window.h * scale) / 2 * far,
    w: window.w * scale, h: window.h * scale, bar: 0
  }
}

// The windows that have every word of what is typed in their title or their
// app's name, in order.
function found(spaces, typed, textOf) {
  var words = String(typed).toLowerCase().split(/\s+/).filter(function(word) { return word !== "" })
  if (words.length === 0) return []
  return spaces.reduce(function(all, space) {
    return all.concat(space.windows.filter(function(window) {
      var text = textOf(window.address).toLowerCase()
      return words.every(function(word) { return text.indexOf(word) >= 0 })
    }).map(function(window) { return { address: window.address, space: space.id } }))
  }, [])
}

// "address:x:y:w:h:bar:behind:full;…", from the corner of the area.
function windows(text, area) {
  return String(text || "").split(";").filter(function(part) { return part !== "" }).map(function(part) {
    var fields = part.split(":"), n = fields.slice(1).map(Number)
    return { address: fields[0], x: n[0] - area.x, y: n[1] - area.y, w: Math.max(1, n[2]), h: Math.max(1, n[3]), bar: n[4], behind: n[5] === 1, full: n[6] === 1 }
  })
}
