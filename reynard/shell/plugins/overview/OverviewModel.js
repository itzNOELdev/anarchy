.pragma library

// Where the cards of the workspaces go, and the windows on them. A card is a
// workspace made smaller, so everything on it is in the workspace's own pixels
// and only the card is scaled.

// The largest scale at which so many cards fit in the room, and in how many
// columns. `around` is what a card has besides its picture, `gap` the least there
// is above and below, and twice that beside, where there is more to spare.
function fit(count, area, room, around, gap) {
  var best = { scale: 0, columns: 1, rows: 1 }
  for (var columns = 1; columns <= count; columns++) {
    var rows = Math.ceil(count / columns)
    var scale = Math.min(((room.w - (columns + 1) * gap * 2) / columns - around.w) / area.w, ((room.h - (rows + 1) * gap) / rows - around.h) / area.h)
    if (scale > best.scale) best = { scale: scale, columns: columns, rows: rows }
  }
  return best
}

// Cards smaller than this can't be read, so the rest go on another page.
var SMALLEST = 0.26
// More than this at once is hard to take in, however large the screen. A large
// one has room for two more.
var MOST = 4, MOST_LARGE = 6, LARGE = 2000
// One or two needn't fill the screen.
var LARGEST = 0.5

// What is left over is shared out evenly: as much beside the cards as between
// them, and as much above and below. `edge` is how far a card goes past its
// picture, `label` what is under that, and `foot` what several pages have below.
function arrange(count, area, whole, foot, label, edge, gap) {
  var room = { x: whole.x, y: whole.y, w: whole.w, h: whole.h - foot }
  var around = { w: edge * 2, h: edge * 2 + label }
  var most = Math.max(area.w, area.h) >= LARGE ? MOST_LARGE : MOST
  var perPage = 1
  while (perPage < Math.min(count, most) && fit(perPage + 1, area, room, around, gap).scale >= SMALLEST) perPage++
  var paged = count > perPage
  if (!paged) room = whole
  var grid = fit(Math.min(count, perPage), area, room, around, gap)
  // No page but the last has a gap in it.
  if (paged) perPage = grid.columns * grid.rows
  var scale = Math.min(LARGEST, grid.scale)
  var w = area.w * scale + around.w, h = area.h * scale + around.h
  var across = (room.w - grid.columns * w) / (grid.columns + 1)
  var cards = []
  for (var i = 0; i < count; i++) {
    var page = Math.floor(i / perPage), spot = i % perPage, row = Math.floor(spot / grid.columns)
    var onPage = Math.min(perPage, count - page * perPage)
    var rows = Math.ceil(onPage / grid.columns), inRow = Math.min(grid.columns, onPage - row * grid.columns)
    var left = room.x + (room.w - inRow * w - (inRow - 1) * across) / 2
    var down = (room.h - rows * h) / (rows + 1)
    cards.push({ page: page, x: left + spot % grid.columns * (w + across) + edge, y: room.y + down + row * (h + down) + edge })
  }
  return { cards: cards, scale: scale, columns: grid.columns, perPage: perPage, pages: Math.ceil(count / perPage) }
}

// One of them large in the middle, with some of the next on either side: `x` and
// `y` are where that one is, and `step` how far it is to another.
var ROW = 0.74
function row(area, foot, label, edge, gap) {
  var scale = Math.min(ROW, (area.h - edge * 2 - label - Math.max(foot, gap) * 2) / area.h)
  return { scale: scale, x: area.w * (1 - scale) / 2, y: (area.h - area.h * scale - label) / 2, step: area.w * scale + edge * 2 + gap }
}

// Of a row of round marks, where one is from the middle of them all, and how
// much it is the one meant, which is the longest. That may be between two.
function mark(index, count, meant, size, longer, gap) {
  meant = Math.max(0, Math.min(count - 1, meant))
  var lit = Math.max(0, 1 - Math.abs(index - meant)), whole = count * size + (count - 1) * gap + longer
  return { x: index * (size + gap) + longer * Math.max(0, Math.min(1, index - meant)) - whole / 2, width: size + longer * lit, lit: lit, whole: whole }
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

// The tabs a window's bar has, its own among them, or none.
function tabs(list, window) {
  if (!window.tab) return []
  return list.filter(function(other) { return other.tab && other.x === window.x && other.y === window.y && other.w === window.w })
    .sort(function(a, b) { return a.tab - b.tab })
}

// "address:x:y:w:h:bar:behind:full:tab;…", from the corner of the area.
function windows(text, area) {
  return String(text || "").split(";").filter(function(part) { return part !== "" }).map(function(part) {
    var fields = part.split(":"), n = fields.slice(1).map(Number)
    return { address: fields[0], x: n[0] - area.x, y: n[1] - area.y, w: Math.max(1, n[2]), h: Math.max(1, n[3]), bar: n[4], behind: n[5] === 1, full: n[6] === 1, tab: n[7] || 0 }
  })
}
