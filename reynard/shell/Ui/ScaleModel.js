// What ScaleChooser.qml does with the scales reynard-hyprland-monitor-scales
// worked out for a screen: it only looks things up in them, so what a screen
// can be scaled to is decided in one place.

// Two scales closer than this read the same with two decimals: 1.33 is 1.3333.
var SAME = 0.006

function same(a, b) {
  return Math.abs(Number(a) - Number(b)) < SAME
}

function indexOf(scales, scale) {
  for (var i = 0; scales && i < scales.length; i++)
    if (same(scales[i], scale)) return i
  return -1
}

function rounded(scale) {
  return Math.round(Number(scale) * 100) / 100
}

// A scale as people write it: 1.5, 1,5, 1.5x, 1.5× or 150%. NaN when it isn't one.
function parse(text) {
  var match = /^\s*(\d+(?:[.,]\d+)?|[.,]\d+)\s*([x×%]?)\s*$/i.exec(String(text))
  if (!match) return NaN
  var number = Number(match[1].replace(",", "."))
  return match[2] === "%" ? number / 100 : number
}

// The scales either side of one, leaving it out itself; 0 where there is none.
function around(all, scale) {
  var found = { below: 0, above: 0 }
  for (var i = 0; all && i < all.length; i++) {
    if (same(all[i], scale)) continue
    if (all[i] < scale) found.below = all[i]
    else if (!found.above) found.above = all[i]
  }
  return found
}

// What typing that means: { scale } where the screen can take it, or why not,
// with the scales either side: { problem: "number" | "small" | "large" | "fit" }.
function read(all, text) {
  var wanted = parse(text)
  if (!isFinite(wanted)) return { problem: "number", below: 0, above: 0 }
  var index = indexOf(all, wanted)
  if (index >= 0) return { scale: all[index] }
  var near = around(all, wanted)
  return {
    problem: !near.below ? "small" : (!near.above ? "large" : "fit"),
    wanted: wanted,
    below: near.below,
    above: near.above
  }
}

function comfortable(scales, scale) {
  return !scales || (scale >= scales.comfortable[0] - 0.001 && scale <= scales.comfortable[1] + 0.001)
}

// Cells sit three to a row, and a last row with fewer shares its width out, so
// the grid is even on both sides however many there are.
var COLUMNS = 3

function cell(index, count, width, height, gap) {
  var row = Math.floor(index / COLUMNS)
  var inRow = Math.min(COLUMNS, count - row * COLUMNS)
  var w = (width - gap * (inRow - 1)) / inRow
  return { x: (index - row * COLUMNS) * (w + gap), y: row * (height + gap), w: w }
}

function rows(count) {
  return Math.ceil(count / COLUMNS)
}

// The cell above or below, or -1 past the first or last row.
function vertical(index, delta, count) {
  var row = Math.floor(index / COLUMNS) + delta
  if (row < 0 || row >= rows(count)) return -1
  return Math.min(row * COLUMNS + index % COLUMNS, count - 1)
}

if (typeof module !== "undefined") {
  module.exports = {
    same: same, indexOf: indexOf, rounded: rounded, parse: parse, around: around, read: read,
    comfortable: comfortable, cell: cell, rows: rows, vertical: vertical
  }
}
