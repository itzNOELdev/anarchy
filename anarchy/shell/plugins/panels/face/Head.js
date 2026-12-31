.pragma library

// Setup's ferret: the paper pieces of Jill's head (jill/Figure.js), wrapped
// around a solid one and turned with it. In radians, `yaw` is to the right and
// `pitch` down; `gx` and `gy` are where the eyes go, and the rest is 0 to 1.

const PI = Math.PI
const cache = {}

// A path of M, C, Q and Z as points, kept for the next frame: the shapes that never change.
function points(d) {
  return cache[d] || (cache[d] = follow(d))
}

// The same, once.
function follow(d) {
  const words = d.match(/[MCQZ]|-?[\d.]+/g)
  const out = []
  let i = 0
  let verb = ""
  let last = [0, 0]
  const point = () => [Number(words[i++]), Number(words[i++])]
  while (i < words.length) {
    if (/[MCQZ]/.test(words[i])) verb = words[i++]
    if (verb === "Z") continue
    if (verb === "M") {
      last = point()
      out.push(last)
      continue
    }
    const p = [last]
    for (let k = 0; k < (verb === "C" ? 3 : 2); k++) p.push(point())
    for (let k = 1; k <= 16; k++) {
      const t = k / 16
      const s = 1 - t
      out.push([0, 1].map(j => verb === "C"
        ? s * s * s * p[0][j] + 3 * s * s * t * p[1][j] + 3 * s * t * t * p[2][j] + t * t * t * p[3][j]
        : s * s * p[0][j] + 2 * s * t * p[1][j] + t * t * p[2][j]))
    }
    last = p[p.length - 1]
  }
  return out
}

function oval(x, y, a, b) {
  const out = []
  for (let i = 0; i < 180; i++) out.push([x + a * Math.cos(i / 90 * PI), y + b * Math.sin(i / 90 * PI)])
  return out
}

// The part of one shape inside another without dents, one edge at a time.
function inside(p, hull) {
  let area = 0
  hull.forEach((a, i) => {
    const b = hull[(i + 1) % hull.length]
    area += a[0] * b[1] - b[0] * a[1]
  })
  const way = area > 0 ? 1 : -1
  for (let i = 0; i < hull.length && p.length; i++) {
    const a = hull[i]
    const b = hull[(i + 1) % hull.length]
    if (Math.abs(a[0] - b[0]) + Math.abs(a[1] - b[1]) < 1e-6) continue
    const side = q => way * ((b[0] - a[0]) * (q[1] - a[1]) - (b[1] - a[1]) * (q[0] - a[0]))
    const out = []
    p.forEach((u, k) => {
      const v = p[(k + 1) % p.length]
      const su = side(u)
      const sv = side(v)
      if (su >= 0) out.push(u)
      if ((su >= 0) !== (sv >= 0)) out.push([0, 1].map(j => u[j] + (v[j] - u[j]) * su / (su - sv)))
    })
    p = out
  }
  return p
}

// How far the head stands out at a place on its front: a round skull, and the muzzle on it.
function depth(x, y) {
  const skull = 62 * Math.sqrt(Math.max(0, 1 - (x / 86) * (x / 86) - ((y - 2) / 74) * ((y - 2) / 74)))
  return skull + 30 * Math.exp(-((x / 27) * (x / 27) + ((y - 31) / 19) * ((y - 31) / 19)))
}
function draw(ctx, c, o) {
  const sy = Math.sin(o.yaw)
  const cy = Math.cos(o.yaw)
  const sp = Math.sin(o.pitch)
  const cp = Math.cos(o.pitch)
  const turn = (x, y, z) => {
    const deep = z * cy - x * sy
    return [x * cy + z * sy, y * cp + deep * sp]
  }
  const on = (p, lift) => p.map(q => turn(q[0], q[1], depth(q[0], q[1]) + (lift || 0)))
  const trace = p => {
    ctx.beginPath()
    p.forEach((q, i) => i ? ctx.lineTo(q[0], q[1]) : ctx.moveTo(q[0], q[1]))
  }
  let within = null
  const fill = (p, color, drop) => {
    if (within) p = inside(p, within)
    if (p.length < 3) return
    if (drop) {
      ctx.save()
      ctx.translate(0, drop)
      trace(p)
      ctx.closePath()
      ctx.fillStyle = c.shadow
      ctx.fill()
      ctx.restore()
    }
    trace(p)
    ctx.closePath()
    ctx.fillStyle = color
    ctx.fill()
  }
  const line = (p, color, width) => {
    trace(p)
    ctx.strokeStyle = color
    ctx.lineWidth = width
    ctx.lineCap = "round"
    ctx.lineJoin = "round"
    ctx.stroke()
  }
  const coat = ctx.createLinearGradient(-90, -70, 90, 80)
  coat.addColorStop(0, c.main)
  coat.addColorStop(1, c.mainEnd)

  // Neck and shoulders, which stay where they are, cut off by the disc.
  const nx = sy * 10
  within = oval(0, 18.5, 126, 126)
  fill(follow(`M${-40 + nx} 10C${-46 + nx * 0.6} 60 -52 92 -72 122C-92 150 -98 176 -98 210C-40 214 40 214 98 210C98 176 92 150 72 122C52 92 ${46 + nx * 0.6} 60 ${40 + nx} 10Z`), coat, 7)
  fill(follow(`M${-24 + nx * 1.4} 30C${-28 + nx} 90 -36 120 -34 210C-20 212 20 212 34 210C36 120 ${28 + nx} 90 ${24 + nx * 1.4} 30Z`), c.paper)
  within = null

  // Ears stand on the sides, a little behind.
  for (const s of [-1, 1]) {
    const at = turn(s * 60, -33 - o.ear * 5, -6)
    const lean = s * (24 - o.ear * 10) * PI / 180
    const wide = 0.72 + 0.28 * Math.max(0, Math.min(1.2, cy - s * sy * 0.55))
    const put = p => p.map(q => [
      at[0] + q[0] * wide * Math.cos(lean) - q[1] * Math.sin(lean),
      at[1] + q[0] * wide * Math.sin(lean) + q[1] * Math.cos(lean)
    ])
    fill(put(points("M-19 14C-23 -10 -12 -22 0 -22C12 -22 23 -10 19 14Z")), c.mark, 5)
    fill(put(points("M-11 12C-13 -5 -7 -13 0 -13C7 -13 13 -5 11 12Z").map(q => [q[0] + sy * 3, q[1]])), c.paper)
  }

  // The head's edge: a solid one keeps its outline, and leans a little toward
  // where it looks. The face is cut off by it.
  const skull = points("M0 -54C36 -55 68 -42 76 -10C81 14 62 30 44 45C30 57 16 62 0 62C-16 62 -30 57 -44 45C-62 30 -81 14 -76 -10C-68 -42 -36 -55 0 -54Z").map(q => {
    const low = Math.max(0, (q[1] + 5) / 67)
    return [
      q[0] * (1 - 0.05 * Math.abs(sy)) + sy * (6 + 30 * low * low),
      q[1] * (1 - 0.06 * Math.abs(sp)) + sp * (6 + 14 * low)
    ]
  })
  fill(skull, coat, 6)
  within = skull
  fill(on(points("M0 -20C10 -36 36 -40 54 -28C70 -16 70 6 54 22C40 38 24 54 0 54C-24 54 -40 38 -54 22C-70 6 -70 -16 -54 -28C-36 -40 -10 -36 0 -20Z")), c.paper)
  for (const s of [-1, 1])
    fill(on(points("M3 -5C10 -20 30 -25 46 -15C60 -5 58 12 46 19C34 25 22 19 14 10C9 5 4 5 3 3Z").map(q => [q[0] * s, q[1]])), c.mask)

  for (const s of [-1, 1]) {
    const x = s * 35
    if (o.eye < 0.25) {
      line(on(points(o.happy ? `M${x - 12} 6Q${x} -8 ${x + 12} 6` : `M${x - 11} 0Q${x} 10 ${x + 11} 0`)), c.paper, 4.8)
      continue
    }
    const at = on([[x + o.gx * 3, 1 + o.gy * 3]])[0]
    const wide = Math.max(0.72, Math.cos(o.yaw - s * 0.12))
    fill(oval(at[0], at[1], 13.5 * wide, 13.5 * Math.min(1.08, o.eye)), c.eye)
    fill(oval(at[0] - 4 + o.gx * 2.5, at[1] - 5 * o.eye + o.gy * 2, 4.9 * wide, 4.9 * Math.min(1, o.eye)), c.paper)
    fill(oval(at[0] + 4.5 + o.gx * 2, at[1] + 5 * o.eye + o.gy * 2, 2.2, 2.2), c.paper)
  }
  within = null

  // Whiskers, which reach past the edge.
  for (const s of [-1, 1]) {
    for (const low of [0, 1]) {
      const from = turn(s * 22, 33 + low * 6, 66)
      const by = turn(s * 46, 31 + low * 10, 60)
      const to = turn(s * 72, 27 + low * 17, 40)
      line(follow(`M${from[0].toFixed(2)} ${from[1].toFixed(2)}Q${by[0].toFixed(2)} ${by[1].toFixed(2)} ${to[0].toFixed(2)} ${to[1].toFixed(2)}`), c.ink, 1.8)
    }
  }
  fill(on(points("M0 15C17 13 29 24 27 36C25 46 8 48 0 42C-8 48 -25 46 -27 36C-29 24 -17 13 0 15Z")), c.paper, 3)
  fill(on(points("M-13 20C-10 12 10 12 13 20C14 27 5 31 0 31C-5 31 -14 27 -13 20Z"), 6), c.nose)
  line(on(points("M-9 37Q-4 42 0 36Q4 42 9 37"), 2), c.ink, 3.2)
}

// The disc, the ring around it, and the head on it, in a 512 square. `ring` is
// how far each part of the ring is filled, clockwise from the top.
function scene(ctx, c, o) {
  const circle = (x, y, r, color) => {
    ctx.beginPath()
    ctx.ellipse(x - r, y - r, 2 * r, 2 * r)
    ctx.fillStyle = color
    ctx.fill()
  }
  const arc = (from, to, color, dy) => {
    ctx.beginPath()
    ctx.arc(256, 256 + dy, 236, from, to, false)
    ctx.strokeStyle = color
    ctx.lineWidth = 15
    ctx.lineCap = "round"
    ctx.stroke()
  }
  // A part grows out of the one beside it that is further, or from its middle.
  const parts = (color, dy) => {
    const n = o.ring.length
    const wide = 2 * PI / n
    o.ring.forEach((full, i) => {
      if (full < 0.01) return
      const before = o.ring[(i + n - 1) % n]
      const after = o.ring[(i + 1) % n]
      const rest = wide * (1 - full) * (before > full && before >= after ? 0 : after > full ? 1 : 0.5)
      const from = wide * (i - 0.5) - PI / 2 + rest
      arc(from, from + wide * full, color, dy)
    })
  }

  circle(256, 264, 204, c.shadow)
  circle(256, 256, 204, c.body)
  arc(0, PI * 1.99999, c.body, 0)
  parts(c.shadow, 5)
  parts(c.mark, 0)

  ctx.save()
  ctx.translate(256, 226)
  ctx.scale(1.62, 1.62)
  draw(ctx, c, o)
  ctx.restore()

  if (o.done < 0.01) return
  ctx.save()
  ctx.translate(256 + 236 * Math.SQRT1_2, 256 + 236 * Math.SQRT1_2)
  ctx.scale(o.done, o.done)
  circle(0, 7, 40, c.shadow)
  circle(0, 0, 40, c.tag)
  ctx.beginPath()
  ctx.moveTo(-16, 1)
  ctx.lineTo(-5, 13)
  ctx.lineTo(17, -12)
  ctx.strokeStyle = c.body
  ctx.lineWidth = 9.5
  ctx.lineCap = "round"
  ctx.lineJoin = "round"
  ctx.stroke()
  ctx.restore()
}
