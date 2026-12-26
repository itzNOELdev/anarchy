.pragma library

// What an app's own icon is made of, and the tones a theme gives it, so that
// Ui/shaders/match-icon.frag can draw it as a Papercraft icon would be. The
// same is written in C++ for the titlebars (collar/iconMatch.cpp); a change to
// one goes into both, and icon-match-test.sh holds them against each other.

var STUDY_SIZE = 64
var TURN = 6.2831853

// What a study works in, kept for the next one: a launcher full of icons made
// anew for each would leave tens of megabytes to collect.
var CELLS = STUDY_SIZE * STUDY_SIZE
var red = new Uint8Array(CELLS), green = new Uint8Array(CELLS), blue = new Uint8Array(CELLS), alpha = new Uint8Array(CELLS)
var pixelL = new Float64Array(CELLS), pixelShare = new Float64Array(CELLS), pixelColored = new Float64Array(CELLS), pixelHue = new Float64Array(CELLS)
var greyRim = new Float64Array(CELLS)
var hueAbove = new Float32Array(STUDY_SIZE), coloredAbove = new Uint8Array(STUDY_SIZE)
var sums = []
for (var table = 0; table < 6; table++) sums.push(new Float64Array((STUDY_SIZE + 1) * (STUDY_SIZE + 1)))
var sample = new Float64Array(6)

function clamp(x, low, high) { return x < low ? low : x > high ? high : x }

function smoothstep(from, to, x) {
  var t = clamp((x - from) / (to - from), 0, 1)
  return t * t * (3 - 2 * t)
}

function mix(a, b, t) { return a + (b - a) * t }
function mixColor(a, b, t) { return [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)] }

var linear = []
for (var i = 0; i < 256; i++) linear.push(i / 255 <= 0.04045 ? i / 255 / 12.92 : Math.pow((i / 255 + 0.055) / 1.055, 2.4))

function toLab(r, g, b, out) {
  var l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
  var m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
  var s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
  out[0] = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
  out[1] = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
  out[2] = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
  return out
}

function parseColor(hex) {
  var parts = /^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i.exec(String(hex || ""))
  if (!parts) return null
  return toLab(linear[parseInt(parts[1], 16)], linear[parseInt(parts[2], 16)], linear[parseInt(parts[3], 16)], [0, 0, 0])
}

function hueDistance(a, b) {
  var d = Math.abs((a - b) % TURN)
  return Math.min(d, TURN - d)
}

function colored(L, chroma) {
  return smoothstep(0.02, 0.045, chroma * (1 + 0.5 * (1 - smoothstep(0.15, 0.5, L))) * (1 - 0.55 * smoothstep(0.72, 0.88, L)))
}

function solid(L, alpha) {
  var dark = 1 - smoothstep(0.12, 0.3, L)
  return mix(Math.pow(alpha, mix(1, 0.65, smoothstep(0.55, 0.8, L))), smoothstep(0.45, 0.85, alpha), dark)
}

// The share of pixels that are detail too small for paper: those that change
// when each takes the calmest of the four squares around it.
function fineDetail(n) {
  var REACH = 2, W = n + 1, k, x, y
  // The first row and column stay zero, and every other cell is written below.
  var v = sample
  for (y = 0; y < n; y++) {
    for (x = 0; x < n; x++) {
      var at = y * n + x, a = alpha[at] / 255
      var L = (0.3 * red[at] + 0.59 * green[at] + 0.11 * blue[at]) / 255
      v[0] = red[at] * a; v[1] = green[at] * a; v[2] = blue[at] * a; v[3] = a; v[4] = L * a; v[5] = L * L * a
      var to = (y + 1) * W + x + 1
      for (k = 0; k < 6; k++) {
        var table = sums[k]
        table[to] = v[k] + table[to - W] + table[to - 1] - table[to - W - 1]
      }
    }
  }

  var changed = 0, count = 0
  var sumR = sums[0], sumG = sums[1], sumB = sums[2], sumA = sums[3], sumL = sums[4], sumLL = sums[5]
  for (y = 0; y < n; y++) {
    for (x = 0; x < n; x++) {
      var p = y * n + x
      if (alpha[p] < 128) continue
      var calmest = 1e9, area = 0, b0 = 0, b1 = 0, b2 = 0, b3 = 0
      for (var q = 0; q < 4; q++) {
        var x0 = Math.max(0, q & 1 ? x : x - REACH), x1 = Math.min(n, (q & 1 ? x + REACH : x) + 1)
        var y0 = Math.max(0, q & 2 ? y : y - REACH), y1 = Math.min(n, (q & 2 ? y + REACH : y) + 1)
        var c0 = y1 * W + x1, c1 = y0 * W + x1, c2 = y1 * W + x0, c3 = y0 * W + x0
        var cover = sumA[c0] - sumA[c1] - sumA[c2] + sumA[c3]
        if (cover < 0.5) continue
        var mean = (sumL[c0] - sumL[c1] - sumL[c2] + sumL[c3]) / cover
        var variance = (sumLL[c0] - sumLL[c1] - sumLL[c2] + sumLL[c3]) / cover - mean * mean + 0.02 * (1 - cover / ((x1 - x0) * (y1 - y0)))
        if (variance < calmest) { calmest = variance; area = cover; b0 = c0; b1 = c1; b2 = c2; b3 = c3 }
      }
      count++
      if (area === 0) continue
      var difference = Math.max(
        Math.abs(red[p] - Math.floor(Math.min(255, (sumR[b0] - sumR[b1] - sumR[b2] + sumR[b3]) / area + 0.5))),
        Math.abs(green[p] - Math.floor(Math.min(255, (sumG[b0] - sumG[b1] - sumG[b2] + sumG[b3]) / area + 0.5))),
        Math.abs(blue[p] - Math.floor(Math.min(255, (sumB[b0] - sumB[b1] - sumB[b2] + sumB[b3]) / area + 0.5))))
      if (difference > 38) changed++
    }
  }
  return count ? changed / count : 0
}

// `data` is STUDY_SIZE squared pixels of straight red, green, blue and alpha.
function study(data) {
  var n = STUDY_SIZE, BINS = 36, x, y, i, k
  for (i = 0; i < n * n; i++) {
    red[i] = data[4 * i]; green[i] = data[4 * i + 1]; blue[i] = data[4 * i + 2]; alpha[i] = data[4 * i + 3]
  }
  function alphaAt(px, py) { return px < 0 || py < 0 || px >= n || py >= n ? 0 : alpha[py * n + px] }

  var pixels = 0, greys = 0, c = [0, 0, 0]
  coloredAbove.fill(0)
  var bins = [], histogram = []
  for (i = 0; i < BINS; i++) bins.push(0)
  for (i = 0; i < 20; i++) histogram.push(0)
  var total = 0, vivid = 0, x0 = n, y0 = n, x1 = 0, y1 = 0
  var rim = 0, rimLight = 0, rimDark = 0, gradual = 0, turning = 0

  for (y = 0; y < n; y++) {
    for (x = 0; x < n; x++) {
      var at = y * n + x
      if (alpha[at] < 26) continue
      toLab(linear[red[at]], linear[green[at]], linear[blue[at]], c)
      var a = solid(c[0], alpha[at] / 255)
      if (a < 0.3) continue
      if (x < x0) x0 = x
      if (x >= x1) x1 = x + 1
      if (y < y0) y0 = y
      if (y >= y1) y1 = y + 1

      var chroma = Math.hypot(c[1], c[2]), w = colored(c[0], chroma), hue = Math.atan2(c[2], c[1])
      if (hue < 0) hue += TURN

      if (alphaAt(x - 3, y) < 60 || alphaAt(x + 3, y) < 60 || alphaAt(x, y - 3) < 60 || alphaAt(x, y + 3) < 60) {
        rim++
        if (w < 0.5) {
          if (c[0] > 0.75) rimLight++
          if (c[0] < 0.42) rimDark++
          greyRim[greys++] = c[0]
        }
      }

      // How much of the change from one hue to the next is gradual.
      if (w > 0.5) {
        for (var beside = Math.max(0, x - 1); beside <= x; beside++) {
          if (!coloredAbove[beside]) continue
          var turn = hueDistance(hue, hueAbove[beside])
          if (turn < 0.45) gradual += turn
          turning += turn
        }
        hueAbove[x] = hue
        coloredAbove[x] = 1
      } else {
        coloredAbove[x] = 0
      }

      pixelL[pixels] = c[0]
      pixelShare[pixels] = a
      pixelColored[pixels] = w
      pixelHue[pixels++] = hue
      total += a
      vivid += Math.min(chroma, 0.2) * a * w
      bins[Math.min(BINS - 1, Math.floor(hue / TURN * BINS))] += a * w * Math.min(chroma, 0.2)
      histogram[clamp(Math.floor(c[0] * 20), 0, 19)] += a
    }
  }
  if (pixels === 0) return null

  // Up to four hues, each clear of the ones before it.
  var wide = [], hues = [], most = 0
  for (i = 0; i < BINS; i++)
    wide.push(bins[i] + 0.8 * (bins[(i + 1) % BINS] + bins[(i + BINS - 1) % BINS]) + 0.4 * (bins[(i + 2) % BINS] + bins[(i + BINS - 2) % BINS]))
  while (hues.length < 4) {
    var best = -1
    for (i = 0; i < BINS; i++) {
      var candidate = (i + 0.5) * TURN / BINS, clear = true
      for (k = 0; k < hues.length; k++) clear = clear && hueDistance(candidate, hues[k]) > (hues.length < 2 ? 0.96 : 0.8)
      if (clear && (best < 0 || wide[i] > wide[best])) best = i
    }
    if (best < 0 || wide[best] <= 0) break
    if (hues.length === 0) most = wide[best]
    else if (wide[best] < (hues.length === 1 ? 0.022 : 0.13) * most) break
    hues.push((best + 0.5) * TURN / BINS)
  }

  var tone = 0, commonest = -1
  for (i = 0; i < 20; i++) {
    var t = histogram[i] + 0.6 * ((i ? histogram[i - 1] : 0) + (i < 19 ? histogram[i + 1] : 0))
    if (t > commonest) { commonest = t; tone = i }
  }
  tone = (tone + 0.5) / 20

  // Each hue's own lightness, and how far it ranges.
  var mean = [0, 0, 0, 0], squares = [0, 0, 0, 0], weight = [0, 0, 0, 0]
  var grey = 0, lightGreys = 0, plateGreys = 0, above = 0
  for (i = 0; i < pixels; i++) {
    var L = pixelL[i], share = pixelShare[i]
    if (L > tone + 0.18) above += share
    if (pixelColored[i] > 0.5 && hues.length) {
      var closest = 0
      for (k = 1; k < hues.length; k++) if (hueDistance(pixelHue[i], hues[k]) < hueDistance(pixelHue[i], hues[closest])) closest = k
      mean[closest] += L * share
      squares[closest] += L * L * share
      weight[closest] += share
    } else {
      grey += share
      if (L > 0.7) lightGreys += share
      if (L > 0.75) plateGreys += share
    }
  }
  var lightness = [], spread = []
  for (k = 0; k < 4; k++) {
    lightness.push(weight[k] ? mean[k] / weight[k] : 0.5)
    spread.push(weight[k] ? Math.sqrt(Math.max(0, squares[k] / weight[k] - lightness[k] * lightness[k])) : 0)
  }

  var mono = 1 - smoothstep(0.0115, 0.0135, vivid / total)
  if (mono > 0.5) {
    rimDark = 0
    for (i = 0; i < greys; i++) if (greyRim[i] < Math.max(0.42, tone - 0.3) && greyRim[i] < tone - 0.12) rimDark++
  }

  // A rainbow: most of the color wheel is there, and one hue runs smoothly into
  // the next.
  var thirds = [], strongest = 0, present = 0
  for (i = 0; i < 12; i++) {
    thirds.push(bins[3 * i] + bins[3 * i + 1] + bins[3 * i + 2])
    strongest = Math.max(strongest, thirds[i])
  }
  for (i = 0; i < 12; i++) if (thirds[i] > 0.08 * strongest) present++

  return {
    hues: hues.length,
    hue: hues.concat([0, 0, 0, 0]).slice(0, 4),
    lightness: lightness,
    spread: spread,
    mono: mono,
    tone: tone,
    light: grey ? lightGreys / grey : 0,
    plate: Math.min(1, plateGreys / total * 2) * (rim ? smoothstep(0.2, 0.5, rimLight / rim) : 0),
    busy: smoothstep(0.15, 0.21, fineDetail(n)),
    rimDark: rim ? smoothstep(0.15, 0.45, rimDark / rim) : 0,
    rainbow: smoothstep(8, 11, present) * smoothstep(0.45, 0.7, turning > 0 ? gradual / turning : 0),
    above: above / total,
    centerX: (x0 + x1) / 2 / n,
    centerY: (y0 + y1) / 2 / n,
    extent: Math.max(x1 - x0, y1 - y0) / n
  }
}

var ROLES = ["main", "main_end", "mark", "paper", "ink", "shadow", "orange", "red", "contrast", "background"]

// The theme's icon roles as colors, or null when one of them can't be read.
function parseTheme(roles) {
  var theme = {}
  for (var i = 0; i < ROLES.length; i++) {
    var color = parseColor(roles[ROLES[i]])
    if (!color) return null
    theme[ROLES[i]] = color
  }
  return theme
}

// Everything the shader needs that depends only on the icon and the theme.
function tones(icon, theme) {
  var main = theme.main
  function hueApart(a, b) { return Math.hypot(a[1] - b[1], a[2] - b[2]) }

  // Some themes highlight in nearly their main color: the clearest other one
  // goes second then.
  var colors = [main, theme.mark, theme.orange, main]
  if (hueApart(theme.mark, main) < 0.07) {
    var other = hueApart(theme.orange, main) > hueApart(theme.red, main) ? theme.orange : theme.red
    if (hueApart(other, main) > 0.1) {
      colors[1] = other
      colors[2] = theme.mark
    }
  }

  var paper = theme.paper
  var dark = mixColor(theme.contrast, theme.ink, 0.25)
  var flip = Math.abs(dark[0] - main[0]) < 0.2
  var plate = smoothstep(0.2, 0.4, icon.plate) * (1 - icon.mono)

  var roles = []
  for (var i = 0; i < 4; i++) {
    var c = colors[i].slice()
    if (i && i < icon.hues) {
      // Colors that were light and dark beside each other stay so.
      var apart = icon.lightness[i] - icon.lightness[0], side = apart > 0 ? 1 : -1
      var want = (main[0] < 0.35 ? 0.36 : 0.18) * smoothstep(0.25, 0.45, Math.abs(apart))
      if ((c[0] - main[0]) * side < want) c[0] = main[0] + side * want
      if (Math.abs(c[0] - main[0]) < 0.06 && hueApart(c, main) < 0.06) c[0] += main[0] > 0.6 ? -0.12 : 0.12
    }
    if (plate > 0) {
      var away = paper[0] > 0.6 ? -1 : 1, need = 0.2 * plate
      if ((c[0] - paper[0]) * away < need) c = [paper[0] + away * need, c[1] * 0.95, c[2] * 0.95]
    }
    roles.push(c)
  }

  var low = flip ? mixColor(paper, theme.ink, smoothstep(0.02, 0.08, icon.above)) : dark
  if (flip) {
    dark = icon.plate > 0.5 ? dark : mixColor(paper, mixColor(main, paper, 0.5), smoothstep(0.03, 0.1, icon.light))
    dark = mixColor(dark, theme.ink, icon.rimDark * smoothstep(0.03, 0.1, icon.light))
  }

  // A plate as dark, or as light, as what it lies on takes a tone that shows.
  var background = theme.background
  var showing = mixColor(background, theme.ink, background[0] < 0.5 ? 0.42 : 0.38)
  function lift(color, amount) {
    return mixColor(color, showing, (1 - smoothstep(0.06, 0.16, Math.abs(color[0] - background[0]))) * amount)
  }
  dark = lift(dark, icon.rimDark)
  low = lift(low, flip ? icon.rimDark * 0.6 : icon.rimDark)
  paper = lift(paper, icon.plate)

  var mark = colors[1].slice()
  if (Math.abs(mark[0] - main[0]) < 0.12) mark[0] = main[0] + (main[0] > 0.7 ? -0.1 : 0.1)

  return { roles: roles, dark: dark, paper: paper, low: low, main: main, mark: mark, flip: flip, plate: plate, shadow: theme.shadow,
    gradient: [theme.main_end[0] - main[0], theme.main_end[1] - main[1], theme.main_end[2] - main[2]] }
}
