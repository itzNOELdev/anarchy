.pragma library

// Turns one drawn glyph into another by its outline: each is kept as how far
// every pixel is from the edge, and anything between two of those is a shape too.
// Perk's melt.cpp does the same for the cursor.

const PACE = 38
// Out of a point, or into one, there is further to go.
const POINT_PACE = 30
// A glyph may have nothing in its middle, so on the way to and from a point it
// is a dot, for this many seconds.
const DOT_TIME = 0.07
const FAR = 1e10

// The squared distances along one line, after Felzenszwalb and Huttenlocher.
function line(grid, start, step, side, f, at, until) {
  let k = 0
  for (let q = 0; q < side; q++) f[q] = grid[start + q * step]
  at[0] = 0
  until[0] = -Infinity
  until[1] = Infinity
  for (let q = 1; q < side; q++) {
    let from
    do {
      const r = at[k]
      from = (f[q] - f[r] + q * q - r * r) / (q - r) / 2
    } while (from <= until[k] && --k > -1)
    at[++k] = q
    until[k] = from
    until[k + 1] = Infinity
  }
  for (let q = 0, i = 0; q < side; q++) {
    while (until[i + 1] < q) i++
    grid[start + q * step] = f[at[i]] + (q - at[i]) * (q - at[i])
  }
}

function spread(grid, side) {
  const f = new Float64Array(side), at = new Int32Array(side), until = new Float64Array(side + 1)
  for (let x = 0; x < side; x++) line(grid, x, side, side, f, at, until)
  for (let y = 0; y < side; y++) line(grid, y * side, 1, side, f, at, until)
}

// How far every pixel is outside the shape, negative inside, from the RGBA of a
// drawing. How much of a pixel at the edge is covered says where in it the edge is.
function form(data, side) {
  const cells = side * side
  const outer = new Float64Array(cells), inner = new Float64Array(cells)
  for (let i = 0; i < cells; i++) {
    const covered = data[i * 4 + 3] / 255
    outer[i] = covered === 1 ? 0 : covered === 0 ? FAR : Math.pow(Math.max(0, 0.5 - covered), 2)
    inner[i] = covered === 1 ? FAR : covered === 0 ? 0 : Math.pow(Math.max(0, covered - 0.5), 2)
  }
  spread(outer, side)
  spread(inner, side)
  const distances = new Float32Array(cells)
  // A blank drawing has no edge to be near.
  for (let i = 0; i < cells; i++) distances[i] = Math.min(Math.sqrt(outer[i]), side) - Math.min(Math.sqrt(inner[i]), side)
  return distances
}

// A dot in the middle that size, or with none, nearest to being one there.
function dot(side, radius) {
  const distances = new Float32Array(side * side), middle = (side - 1) / 2
  for (let y = 0, i = 0; y < side; y++)
    for (let x = 0; x < side; x++, i++) distances[i] = Math.hypot(x - middle, y - middle) - radius
  return distances
}

// `now` follows `ahead`, which follows `to`, so it sets off as gently as it
// arrives, and can be sent elsewhere at any time without a jump. True once it is there.
function step(now, ahead, to, seconds, pace) {
  const by = 1 - Math.exp(-pace * Math.min(seconds, 0.05))
  let left = 0
  for (let i = 0; i < now.length; i++) {
    ahead[i] += (to[i] - ahead[i]) * by
    now[i] += (ahead[i] - now[i]) * by
    // Only near an edge, or in what is still to go, can the difference be seen.
    if (Math.abs(to[i]) < 1.5 || now[i] < 0.5) left = Math.max(left, Math.abs(to[i] - now[i]))
  }
  return left < 0.08
}

function covered(distance) {
  return Math.max(0, Math.min(1, 0.5 - distance))
}
