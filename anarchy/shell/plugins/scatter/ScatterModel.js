.pragma library

// Where the pictures go: { x, y, w, h } for each, x and y being the middle. With
// 3, 5 or 7 windows the one in use is in the middle and the others mirror each
// other beside it. Any other number is a grid whose last row is centered. Both
// are even left and right.
function slots(count, width, height) {
  var sx = width / 1280, sy = height / 800, size = Math.min(sx, sy)
  var cx = width / 2, cy = height / 2
  function slot(dx, dy, w) { return { x: cx + dx * sx, y: cy + dy * sy, w: w * size, h: w * 0.625 * size } }
  if (count === 3) return [slot(0, 0, 520), slot(-430, 0, 300), slot(430, 0, 300)]
  if (count === 5) return [slot(0, 0, 480), slot(-430, -175, 320), slot(430, -175, 320), slot(-430, 175, 320), slot(430, 175, 320)]
  if (count === 7) return [slot(0, 0, 440), slot(-430, -235, 280), slot(430, -235, 280), slot(-430, 0, 280), slot(430, 0, 280),
    slot(-430, 235, 280), slot(430, 235, 280)]

  var best = { w: 0, columns: 1, rows: 1 }
  for (var columns = 1; columns <= count; columns++) {
    var rows = Math.ceil(count / columns)
    var w = Math.min(width * 0.94 / columns, height * 0.9 / rows * 1.6)
    if (w > best.w) best = { w: w, columns: columns, rows: rows }
  }
  // One alone needn't fill the screen.
  var cell = Math.min(best.w, 760 * size)
  var result = []
  for (var i = 0; i < count; i++) {
    var row = Math.floor(i / best.columns)
    var inRow = Math.min(best.columns, count - row * best.columns)
    result.push({
      x: cx + (i % best.columns - (inRow - 1) / 2) * cell,
      y: cy + (row - (best.rows - 1) / 2) * cell * 0.625,
      w: cell * 0.9,
      h: cell * 0.625 * 0.9
    })
  }
  return result
}

// A picture of that shape under a bar, as large as fits its slot. Answers the
// top left corner.
function fitted(slot, aspect, bar) {
  var h = Math.min(slot.h - bar, slot.w / aspect)
  var w = h * aspect
  return { x: slot.x - w / 2, y: slot.y - (h + bar) / 2 + bar, w: w, h: h }
}

// The nearest one that way, counting a step aside double. -1 when there is none.
function neighbour(slots, from, direction) {
  var best = -1, least = Infinity
  for (var i = 0; i < slots.length; i++) {
    var dx = slots[i].x - slots[from].x, dy = slots[i].y - slots[from].y
    var ahead = direction === "l" ? -dx : direction === "r" ? dx : direction === "u" ? -dy : dy
    var aside = Math.abs(direction === "l" || direction === "r" ? dy : dx)
    if (i === from || ahead < 1) continue
    if (ahead + aside * 2 < least) { best = i; least = ahead + aside * 2 }
  }
  return best
}

// "address:x:y:w:h;address", the later ones without their place.
function windows(text) {
  return String(text || "").split(";").filter(function(part) { return part !== "" }).map(function(part) {
    var fields = part.split(":")
    var numbers = fields.slice(1).map(Number)
    var placed = numbers.length === 4 && numbers.every(isFinite) && numbers[2] > 0 && numbers[3] > 0
    return { address: fields[0], place: placed ? { x: numbers[0], y: numbers[1], w: numbers[2], h: numbers[3] } : null }
  })
}
