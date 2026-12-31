.pragma library

// Jill, drawn from flat pieces of paper with one hard shadow below each, on a
// 512 square. `pose` numbers move between 0 and 1 unless noted; Figure.qml
// eases them, so any mix of two poses draws.

const sin = Math.sin, cos = Math.cos, PI = Math.PI
const rad = degrees => degrees * PI / 180
const lerp = (a, b, t) => a + (b - a) * t
const times = (n, make) => Array.from({ length: n }, (_, i) => make(i))

const rest = {
  lift: 0, lx: 0, ly: 0, tilt: 0, eye: 0, wink: 0, mouth: 0, ear: 0, disc: 1, wave: 0,
  dots: 0, tag: 0, tail: 0, paw: 0, lean: 0, push: 0
}

const poses = {
  resting: {},
  hello: { lift: 1, ly: -6, eye: 1, ear: 0.4, paw: 1, tilt: -6, tail: 0.4 },
  ready: { lift: 1, ly: -5, eye: 1, ear: 0.4, tail: 0.3 },
  working: { lift: 1, lx: 14, ly: 4, tilt: 5, eye: 1, dots: 1, tail: -0.4, paw: 0.25 },
  asking: { lift: 1, lx: 5, ly: -9, tilt: 12, eye: 1.05, ear: 0.6, tag: 1, paw: 1, lean: -8 },
  speaking: { lift: 1, lx: -5, ly: -7, tilt: -5, eye: 1, mouth: 0.6, ear: 0.3, tail: 0.3, paw: 0.3 },
  pushing: { lift: 1, lx: 16, ly: 2, tilt: 7, eye: 1.05, ear: 0.5, tail: 0.8, lean: 24, push: 1 },
  pulling: { lift: 1, lx: 6, ly: 3, tilt: -10, eye: 1.05, ear: 0.5, tail: -0.8, lean: -26, push: 0.8 },
  bye: { lift: 1, ly: -6, eye: 1.05, wink: 1, ear: 0.6, paw: 1, tail: 0.8 },
  listening: { lift: 1, lx: 6, ly: -4, tilt: 11, eye: 1.08, ear: 1, tail: 0.3, paw: 0.55, lean: 6 },
  sorry: { lift: 1, ly: 9, tilt: 7, eye: 0.85, tail: -0.5 }
}

// How strongly and how calmly each number springs to its new place.
const springs = {
  lift: [260, 19], lx: [150, 19], ly: [150, 19], tilt: [120, 15], eye: [420, 36], wink: [420, 36],
  mouth: [900, 50], ear: [230, 14], disc: [190, 24], wave: [150, 22], dots: [160, 22],
  tag: [260, 17], tail: [60, 9], paw: [130, 15], lean: [260, 21], push: [520, 32]
}

function atRest() {
  const speed = {}
  for (const k in springs) speed[k] = 0
  return speed
}

// Where a pose wants every number, `u` seconds after it began.
function goal(name, u) {
  const g = Object.assign({}, rest, poses[name] || {})
  if (name === "hello") g.paw = u < 1.9 ? 0.9 + 0.17 * sin(u * 13) : 0
  else if (name === "working") {
    const a = u * 1.1 * PI - PI / 2
    g.lx = 15 * cos(a)
    g.ly = -2 + 11 * sin(a)
    g.tilt = 6 * cos(a)
    g.tail = sin(u * 4) * 0.8
    g.paw = 0.1 + 0.12 * sin(u * 11)
  } else if (name === "pushing" && u < 0.13) {
    // Winds up first.
    g.lean = -20
    g.tilt = -6
    g.lx = 8
    g.push = 0.25
  } else if (name === "pulling" && u < 0.09) {
    // Takes hold of the sheet first.
    g.lean = 22
    g.tilt = 6
    g.push = 1
  } else if (name === "bye") {
    g.paw = 0.95 + 0.4 * sin(u * 17)
    g.tilt = 7 * sin(u * 8.5)
    g.mouth = 0.45 + 0.4 * sin(u * 15)
  } else if (name === "listening") {
    g.tilt = 10 + 3 * sin(u * 1.7)
    g.ear = 0.85 + 0.15 * sin(u * 3.1)
  } else if (name === "asking") g.paw = u < 1.2 ? 0.9 + 0.12 * sin(u * 9) : 0.9
  else if (name === "speaking") {
    const loud = Math.max(0.12, Math.min(1, 0.55 + 0.35 * sin(u * 8.4) + 0.3 * sin(u * 14.6 + 1) * sin(u * 2.4)))
    g.mouth = Math.max(0, loud - 0.2) * 1.25
    g.tilt = 6 * sin(u * 2.4)
    g.lx = 5 * sin(u * 1.9)
    g.ly = -6 - 3 * loud
    g.tail = 0.4 + 0.7 * sin(u * 3)
    g.paw = 0.12 + 0.14 * sin(u * 3.1)
  }
  if (name !== "resting" && u % 2.9 > 2.76) g.eye = 0.05
  return g
}

// Moves `now` toward `to` by `dt` seconds. `speed` keeps each number's own.
function step(now, speed, to, dt) {
  const parts = Math.max(1, Math.ceil(dt * 240))
  const h = dt / parts
  for (const k in springs) {
    const pull = springs[k][0], drag = springs[k][1]
    let x = now[k], v = speed[k]
    for (let i = 0; i < parts; i++) {
      v += ((to[k] - x) * pull - v * drag) * h
      x += v * h
    }
    now[k] = x
    speed[k] = v
  }
}

function tube(P, R) {
  const n = P.length, left = [], right = []
  for (let i = 0; i < n; i++) {
    const a = P[Math.max(0, i - 1)], b = P[Math.min(n - 1, i + 1)]
    const d = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1
    const nx = -(b[1] - a[1]) / d, ny = (b[0] - a[0]) / d
    left.push([P[i][0] + nx * R[i], P[i][1] + ny * R[i]])
    right.push([P[i][0] - nx * R[i], P[i][1] - ny * R[i]])
  }
  const cap = (i, from) => {
    const start = Math.atan2(from[1] - P[i][1], from[0] - P[i][0])
    return times(9, k => [P[i][0] + R[i] * cos(start - (k + 1) * PI / 10), P[i][1] + R[i] * sin(start - (k + 1) * PI / 10)])
  }
  return left.concat(cap(n - 1, left[n - 1]), right.reverse(), cap(0, [2 * P[0][0] - left[0][0], 2 * P[0][1] - left[0][1]]))
}

function curve(a, b, c, d, n) {
  return times(n + 1, i => {
    const t = i / n, s = 1 - t
    return [0, 1].map(k => s * s * s * a[k] + 3 * s * s * t * b[k] + 3 * s * t * t * c[k] + t * t * t * d[k])
  })
}

const between = (A, B, t) => A.map((a, i) => [lerp(a[0], B[i][0], t), lerp(a[1], B[i][1], t)])

function pen(ctx, c) {
  const trace = shape => {
    if (typeof shape === "string") {
      ctx.path = shape
      return
    }
    ctx.beginPath()
    if (shape.length === 4 && typeof shape[0] === "number") {
      ctx.ellipse(shape[0] - shape[2], shape[1] - shape[3], shape[2] * 2, shape[3] * 2)
      return
    }
    ctx.moveTo(shape[0][0], shape[0][1])
    for (let i = 1; i < shape.length; i++) ctx.lineTo(shape[i][0], shape[i][1])
    ctx.closePath()
  }
  const at = (x, y, turn, sx, sy, draw) => {
    ctx.save()
    ctx.translate(x, y)
    if (turn) ctx.rotate(rad(turn))
    if (sx !== 1 || sy !== 1) ctx.scale(sx, sy)
    draw()
    ctx.restore()
  }
  const fill = (shape, color, drop) => {
    if (drop) at(0, drop, 0, 1, 1, () => {
      trace(shape)
      ctx.fillStyle = c.shadow
      ctx.fill()
    })
    trace(shape)
    ctx.fillStyle = color
    ctx.fill()
  }
  const line = (shape, color, width) => {
    trace(shape)
    ctx.strokeStyle = color
    ctx.lineWidth = width
    ctx.lineCap = "round"
    ctx.lineJoin = "round"
    ctx.stroke()
  }
  // Her coat runs from one shade to the other across the page.
  const coat = () => {
    const g = ctx.createLinearGradient(60, 120, 430, 440)
    g.addColorStop(0, c.main)
    g.addColorStop(1, c.mainEnd)
    return g
  }
  return { at, fill, line, coat }
}

const oval = (x, y, a, b) => [x, y, a, b === undefined ? a : b]

function head(p, c, lx, ly, eyes, wink, mouth, ear) {
  for (const s of [-1, 1]) p.at(s * 60 - lx * 0.35, -33 - ear * 7 - ly * 0.45, s * (24 - ear * 10), 1, 1, () => {
    p.fill("M-19 14C-23 -10 -12 -22 0 -22C12 -22 23 -10 19 14Z", c.mark, 5)
    p.fill("M-11 12C-13 -5 -7 -13 0 -13C7 -13 13 -5 11 12Z", c.paper)
  })
  p.fill("M0 -54C36 -55 68 -42 76 -10C81 14 62 30 44 45C30 57 16 62 0 62C-16 62 -30 57 -44 45C-62 30 -81 14 -76 -10C-68 -42 -36 -55 0 -54Z", p.coat(), 6)
  p.at(lx * 0.4, ly * 0.4, 0, 1, 1, () => p.fill("M0 -20C10 -36 36 -40 54 -28C70 -16 70 6 54 22C40 38 24 54 0 54C-24 54 -40 38 -54 22C-70 6 -70 -16 -54 -28C-36 -40 -10 -36 0 -20Z", c.paper))
  p.at(lx * 0.6, ly * 0.6, 0, 1, 1, () => {
    p.fill("M3 -5C10 -20 30 -25 46 -15C60 -5 58 12 46 19C34 25 22 19 14 10C9 5 4 5 3 3Z", c.mask)
    p.fill("M-3 -5C-10 -20 -30 -25 -46 -15C-60 -5 -58 12 -46 19C-34 25 -22 19 -14 10C-9 5 -4 5 -3 3Z", c.mask)
  })
  let a = lx * 0.72, b = ly * 0.72
  for (const s of [-1, 1]) {
    const X = s * 35 + a, Y = 1 + b, eye = s > 0 ? eyes * (1 - wink) : eyes
    if (eye < 0.25) {
      p.line(`M${X - 11} ${Y - 1}Q${X} ${Y + 9} ${X + 11} ${Y - 1}`, c.paper, 4.6)
      continue
    }
    p.fill(oval(X, Y, 13.5, 13.5 * Math.min(1.08, eye)), c.eye)
    p.fill(oval(X - 4 + lx * 0.1, Y - 5 * eye, 4.9, 4.9 * Math.min(1, eye)), c.paper)
    p.fill(oval(X + 4.5, Y + 5 * eye, 2.2), c.paper)
  }
  a = lx * 1.05
  b = ly * 1.05
  for (const s of [-1, 1]) for (const q of [0, 1])
    p.line(`M${a + s * 22} ${33 + b + q * 6}Q${a + s * 44} ${31 + b + q * 10} ${a + s * 68} ${27 + b + q * 17 - ear * 3}`, c.ink, 1.8)
  if (mouth > 0.03) {
    p.fill(oval(a, 45 + b + mouth * 2, 10, 5 + mouth * 8), c.contrast)
    p.fill(oval(a, 48 + b + mouth * 6, 6.5, 2 + mouth * 3.5), c.nose)
  }
  p.at(a, b, 0, 1, 1, () => p.fill("M0 15C17 13 29 24 27 36C25 46 8 48 0 42C-8 48 -25 46 -27 36C-29 24 -17 13 0 15Z", c.paper, 3))
  p.at(lx * 1.25, ly * 1.25, 0, 1, 1, () => {
    p.fill("M-13 20C-10 12 10 12 13 20C14 27 5 31 0 31C-5 31 -14 27 -13 20Z", c.nose)
    if (mouth <= 0.03) p.line("M-9 37Q-4 42 0 36Q4 42 9 37", c.ink, 3.2)
  })
}

const nightStars = [[190, 146, 19, "mark"], [322, 128, 14, "paper"], [262, 196, 11, "paper"], [368, 206, 17, "mark"], [140, 226, 10, "paper"]]
const nightDots = [[250, 102], [150, 184], [222, 238], [312, 232], [404, 262], [376, 160], [292, 166]]

function backdrop(p, c, n, time) {
  const ph = time * 2.4
  p.fill(oval(256, 256, 190), c.body, 9)
  // Paper stars over her while she sleeps.
  const night = Math.max(0, 1 - n.lift * 2.4)
  if (night > 0.02) {
    nightStars.forEach(([x, y, r, color], i) => {
      const q = r * night * (1 + 0.2 * sin(ph * 0.9 + i * 1.9)), e = q * 0.2
      p.at(x, y, 8 * sin(ph * 0.45 + i * 2), 1, 1, () => p.fill(`M0 ${-q}Q${e} ${-e} ${q} 0Q${e} ${e} 0 ${q}Q${-e} ${e} ${-q} 0Q${-e} ${-e} 0 ${-q}Z`, c[color], 4))
    })
    nightDots.forEach(([x, y], i) => p.fill(oval(x, y, 3.4 * night * (1 + 0.3 * sin(ph * 1.1 + i * 2.3))), c.speck))
  }
  if (n.dots > 0.01) for (let i = 0; i < 14; i++) {
    const a = i / 14 * 2 * PI - PI / 2, turn = time * 0.55 - i / 14
    const g = Math.max(0, 1 - (turn - Math.floor(turn)) * 2.6) * n.dots
    p.fill(oval(256 + 216 * cos(a), 256 + 216 * sin(a), (6 + 8 * g) * n.dots), g > 0.05 ? c.mark : c.edge, 4)
  }
}

// Draws her on a context already scaled to the 512 square.
function draw(ctx, c, n, time) {
  const p = pen(ctx, c)
  const breath = 1.6 * sin(time * 2 * PI / 3.2), N = 36
  const lift = Math.max(0, n.lift), awake = lift >= 0.5, L = awake ? 1 : 0
  if (n.disc > 0.01) p.at(256, 256, 0, n.disc, n.disc, () => p.at(-256, -256, 0, 1, 1, () => backdrop(p, c, n, time)))

  // She uncurls in two halves, squashed where they meet.
  const wide = awake ? lerp(1.14, 1, (lift - 0.5) * 2) : lerp(1, 1.09, lift * 2)
  const tall = awake ? lerp(0.55, 1, (lift - 0.5) * 2) : lerp(1, 0.86, lift * 2)
  p.at(256, 446, 0, wide, tall, () => p.at(-256, -446, 0, 1, 1, () => {
    const t = n.tail * 14
    // One long spine from the rump to the neck: wound up asleep, upright awake.
    const spine = awake ? curve([262, 398], [296, 330], [222 + n.lean, 280], [256 + n.lean, 196], N)
      : times(N + 1, i => [262 + 74 * cos(rad(lerp(35, -196, i / N))), 374 + 34 * sin(rad(lerp(35, -196, i / N)))])
    const girth = times(N + 1, i => (awake ? lerp(59, 46, Math.min(1, i / N * 1.35)) : lerp(58, 52, i / N)) + breath * 0.8)
    const tail = awake ? curve([292, 418], [436, 462], [470 - t * 0.3, 340], [404 + t, 262 - t * 0.5], N)
      : curve([366, 398], [338, 462], [210, 466], [120 + t * 0.5, 424 - t * 0.3], N)
    const tailGirth = times(N + 1, i => lerp(15, 22, sin(Math.min(1, i / 22) * PI / 2)) * (i < 25 ? 1 : lerp(1, 0.45, (i - 25) / 11)))
    const drawTail = () => {
      p.fill(tube(tail, tailGirth), c.mark, 6)
      p.fill(tube(tail.slice(25), tailGirth.slice(25)), c.ink)
    }

    if (awake) drawTail()
    p.fill(tube(spine, girth), p.coat(), 8)
    if (awake) {
      const bib = spine.slice(9)
      p.fill(tube(bib.map(([x, y]) => [x + n.lx * 0.2 - 3, y]), bib.map((_, i) => girth[i + 9] * 0.6 * Math.min(1, 0.45 + i / 9))), c.paper)
      for (const s of [-1, 1]) {
        p.fill(oval(spine[2][0] + s * 50 - 6, 404, 39, 41), p.coat(), 6)
        p.fill(oval(spine[2][0] + s * 42 - 6, 437, 34, 16), c.ink, 5)
      }
      const [sx, sy] = spine[22]
      for (const s of [-1, 1]) {
        const up = Math.max(-0.2, Math.min(1.15, s > 0 ? n.paw : n.paw * 0.18)), v = Math.max(0, up)
        const turn = rad(lerp(160, 296, up)), reach = lerp(37, 62, v)
        const bx = sx + s * lerp(53, 76, v), by = sy + lerp(38, 20, v), ex = bx + s * reach * cos(turn), ey = by + reach * sin(turn)
        const bent = [[sx + s * 47, sy + 2 + lerp(16, 24, v)], [bx - s * 14 * v, by - 14 + v * 20], [bx, by], [bx + (ex - bx) * 0.3 + s * 7 * v, by + (ey - by) * 0.3 + 5 - v * 4], [ex, ey]]
        // Pushing, both arms reach out to her side, one above the other.
        const far = s > 0 ? 128 : 112, low = s > 0 ? 18 : 62
        const out = [[sx + s * 40, sy + 20], [sx + far * 0.35, sy + low + 14], [sx + far * 0.55, sy + low + 8], [sx + far * 0.8, sy + low], [sx + far, sy + low - 4]]
        const [c1, c2, elbow, c3, hand] = bent.map((q, i) => `${lerp(q[0], out[i][0], n.push)} ${lerp(q[1], out[i][1], n.push)}`)
        const arm = `M${sx + s * 37} ${sy + 2}C${c1} ${c2} ${elbow}Q${c3} ${hand}`
        p.at(0, 5, 0, 1, 1, () => p.line(arm, c.shadow, 27))
        p.line(arm, c.ink, 27)
      }
    } else {
      p.fill(oval(248, 398, 60, 34), p.coat())
      p.fill(oval(326, 388, 50 + breath, 42 + breath), p.coat(), 6)
      p.fill(oval(292, 422, 28, 12), c.ink, 4)
      drawTail()
    }
    const x = (awake ? 256 + n.lean : 178) + n.lx * 0.6, y = (awake ? 152 : 382 + breath) + n.ly * 0.5
    const k = awake ? 1.2 : 1
    p.at(x, y, (awake ? 0 : -7) + n.tilt, k, k, () => head(p, c, n.lx, n.ly, n.eye, n.wink, Math.max(0, n.mouth), n.ear))
  }))
  if (n.tag > 0.01) p.at(388, 126, 8 * sin(time * 1.2), n.tag, n.tag, () => {
    p.fill(oval(0, 0, 44), c.tag, 8)
    p.line("M-15 -11Q-15 -26 0 -26Q15 -26 15 -12Q15 -3 6 2Q0 5 0 12", c.body, 9.5)
    p.fill(oval(0, 26, 5.6), c.body)
  })
}

// Curled up in a ring: her smallest size, in one color, for the bar. `cut`
// parts the pieces by clearing a line around each new one.
function mark(ctx, color) {
  const p = pen(ctx, {})
  const ring = (from, to) => times(41, i => [262 + 142 * cos(rad(lerp(from, to, i / 40))), 250 + 142 * sin(rad(lerp(from, to, i / 40)))])
  const girth = (from, to) => times(41, i => lerp(from, to, i / 40))
  const clear = draw => {
    ctx.globalCompositeOperation = "destination-out"
    draw()
    ctx.globalCompositeOperation = "source-over"
  }
  const piece = shape => {
    clear(() => p.line(shape, "#000000", 26))
    p.fill(shape, color)
  }
  p.fill(tube(ring(-200, 62), girth(56, 64)), color)
  piece(tube(ring(40, 128), girth(60, 30)))
  p.at(152, 322, -10, 1, 1, () => {
    const ears = [oval(-78, -60, 30), oval(78, -60, 30)]
    ears.forEach(piece)
    piece("M0 -78C50 -80 100 -60 108 -14C112 22 82 46 58 64C40 80 20 86 0 86C-20 86 -40 80 -58 64C-82 46 -112 22 -108 -14C-100 -60 -50 -80 0 -78Z")
    ears.forEach(ear => p.fill(ear, color))
    clear(() => {
      for (const s of [-1, 1]) p.line(`M${s * 50 - 22} -6Q${s * 50} 16 ${s * 50 + 22} -6`, "#000000", 17)
      p.fill(oval(0, 36, 21, 15), "#000000")
    })
  })
}

const byte = (hex, i) => parseInt(hex.substr(1 + i * 2, 2), 16)
const mix = (a, b, t) => "#" + [0, 1, 2].map(i => Math.round(lerp(byte(a, i), byte(b, i), t)).toString(16).padStart(2, "0")).join("")

// Her colors from the app icons' (reynard-theme-icon-palette), one
// "icon_main<tab>#rrggbb" to a line. Null until every one is there.
function palette(text) {
  const icon = {}
  for (const line of String(text).split("\n")) {
    const [key, value] = line.split("\t")
    if (/^#[0-9a-f]{6}/i.test(value || "")) icon[key.replace(/^icon_/, "")] = value.slice(0, 7)
  }
  for (const key of ["main", "main_end", "mark", "paper", "ink", "body", "edge", "shadow", "contrast", "orange", "red"])
    if (!icon[key]) return null
  const light = key => byte(icon[key], 0) + byte(icon[key], 1) + byte(icon[key], 2) > 380
  const onLight = light("paper") && light("body")
  const ink = onLight ? mix(icon.ink, icon.contrast, 0.5) : icon.ink
  return {
    main: icon.main, mainEnd: icon.main_end, mark: icon.mark, paper: icon.paper, ink: ink, body: icon.body,
    edge: icon.edge, shadow: icon.shadow, contrast: icon.contrast, tag: icon.orange, nose: icon.red,
    mask: onLight ? ink : mix(ink, icon.contrast, 0.22),
    eye: onLight ? mix(icon.contrast, "#000000", 0.5) : icon.contrast,
    speck: onLight ? icon.main : icon.paper
  }
}
