.pragma library

// The card's outline: a circle with Jill in it and a rectangle for the words,
// melted into one line. A small arc of radius `soft` touches both on either
// side of where they meet, wherever that is: beside each other it makes the
// bridge, and with the circle over the rectangle's corner it rounds the joins.
// So one card can grow into the other without the line ever breaking.
//
// `inset` draws it that much further in, so the border is what lies between
// two of them. Every arc keeps its center, which keeps the border even.

const point = (x, y) => `${x.toFixed(2)} ${y.toFixed(2)}`
const arc = (r, to, sweep, large) => r > 0.01 ? `A${r.toFixed(2)} ${r.toFixed(2)} 0 ${large ? 1 : 0} ${sweep} ${point(to[0], to[1])}` : `L${point(to[0], to[1])}`
const between = (low, x, high) => Math.max(low, Math.min(high, x))

// How far a point is from a rectangle with round corners.
function away(x, y, box, k) {
  const dx = Math.max(box.x0 + k - x, x - box.x1 + k), dy = Math.max(box.y0 + k - y, y - box.y1 + k)
  return Math.hypot(Math.max(dx, 0), Math.max(dy, 0)) + Math.min(Math.max(dx, dy), 0) - k
}

// The center of the arc that touches both, going from the circle's far left
// around the top (way 1) or the bottom (way -1).
function meeting(R, box, k, soft, way) {
  const reach = R + soft
  const at = turn => [R - reach * Math.cos(turn), R - way * reach * Math.sin(turn)]
  const gap = turn => { const [x, y] = at(turn); return away(x, y, box, k) - soft }
  let low = 0, high = 0
  while (high < Math.PI && gap(high) > 0) { low = high; high += 0.05 }
  if (high >= Math.PI) return null
  for (let i = 0; i < 18; i++) {
    const middle = (low + high) / 2
    if (gap(middle) > 0) low = middle
    else high = middle
  }
  return { turn: low, center: at(low) }
}

// The circle has its radius R and sits in the top left corner; `box` is the
// rectangle's x0, y0, x1, y1, and `corner` how round the theme's corners are.
function melted(R, box, corner, soft, inset) {
  const r = R - inset, alone = `M${point(R - r, R)}` + arc(r, [R + r, R], 1) + arc(r, [R - r, R], 1) + "Z"
  if (!box) return alone
  const up = meeting(R, box, corner, soft, 1), down = meeting(R, box, corner, soft, -1)
  if (!up || !down) return alone
  const f = soft + inset, k = Math.max(0, corner - inset)
  const x0 = box.x0 + inset, y0 = box.y0 + inset, x1 = box.x1 - inset, y1 = box.y1 - inset
  const onCircle = c => [R + (c[0] - R) * r / (R + soft), R + (c[1] - R) * r / (R + soft)]
  const onBox = c => {
    const x = between(x0 + k, c[0], x1 - k), y = between(y0 + k, c[1], y1 - k)
    const d = Math.hypot(c[0] - x, c[1] - y) || 1
    return k > 0 ? [x + (c[0] - x) * k / d, y + (c[1] - y) * k / d] : [x, y]
  }
  const a = onCircle(up.center), b = onBox(up.center), c = onBox(down.center), d = onCircle(down.center)
  let path = `M${point(a[0], a[1])}` + arc(f, b, 0)
  // Whatever of the left corners the circle has not swallowed.
  if (b[0] < x0 + k || k === 0 && b[0] <= x0) path += (b[1] > y0 + k ? `V${(y0 + k).toFixed(2)}` : "") + arc(k, [x0 + k, y0], 1)
  // Barely out of the circle, the arcs land on the right corners themselves.
  if (b[0] < x1 - k) path += `H${(x1 - k).toFixed(2)}`
  path += arc(k, [x1, y0 + k], 1) + `V${(y1 - k).toFixed(2)}` + arc(k, c[0] > x1 - k ? c : [x1 - k, y1], 1)
  if (c[0] < x0 + k || k === 0 && c[0] <= x0) path += `H${(x0 + k).toFixed(2)}` + arc(k, c[1] < y1 - k ? [x0, y1 - k] : c, 1)
  return path + `L${point(c[0], c[1])}` + arc(f, d, 0) + arc(r, a, 1, up.turn + down.turn > Math.PI) + "Z"
}
