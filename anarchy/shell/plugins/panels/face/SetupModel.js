// What face setup makes of what Face Unlock's helper says. The helper is
// `mask ask` (see mask/src/wire.rs): one line of JSON for each thing it says.

// The parts of the ring, clockwise from the top.
var PARTS = 24
// A face can be kept in this many looks.
var MOST_LOOKS = 3

function parse(line) {
  try {
    var said = JSON.parse(String(line || ""))
    return said && typeof said.state === "string" ? said : null
  } catch (e) {
    return null
  }
}

// Which parts of the ring are done, from the helper's "0110…".
function ring(parts) {
  var out = []
  for (var i = 0; i < PARTS; i++) out.push(String(parts || "").charAt(i) === "1" ? 1 : 0)
  return out
}

// How the ferret's head follows the owner's: a little further than theirs, so
// a slight turn shows, and never so far that its face is gone.
function pose(turn) {
  function bound(value, most) {
    var number = Number(value)
    return isFinite(number) ? Math.max(-most, Math.min(most, number)) : 0
  }
  turn = Array.isArray(turn) ? turn : [0, 0]
  return { yaw: bound(turn[0] * 1.3, 0.55), pitch: bound(turn[1] * 1.2, 0.34) }
}

// What a new look is called when nobody named it: the first number not taken.
function newName(looks, usual, another) {
  if (looks.length === 0) return usual
  for (var i = 2; ; i++) {
    var name = another.replace("%1", i)
    if (looks.indexOf(name) === -1) return name
  }
}

// Why setup can't begin, from the helper's answer about how things are, or "".
function obstacle(said, adding) {
  if (!said || said.state !== "is") return "broken"
  if (!said.best && !said.camera) return "camera-missing"
  return adding && looksOf(said).length >= MOST_LOOKS ? "too-many" : ""
}

function looksOf(said) {
  return said && Array.isArray(said.looks) ? said.looks : []
}

// What the helper would say, `at` milliseconds into a setup that nobody sits
// for: to look at the panel without a camera or a password.
function pretend(at) {
  var round = Math.max(0, Math.min(1, (at - 1600) / 6000))
  if (round >= 1) return { state: "learned" }
  var angle = round * 2 * Math.PI
  var out = Math.min(1, round * 8)
  var parts = ""
  for (var i = 0; i < PARTS; i++) parts += round > 0 && i / PARTS <= round ? "1" : "0"
  return {
    state: "learning",
    hint: at < 1600 ? "look-straight" : "turn-slowly",
    turn: [0.36 * Math.sin(angle) * out, -0.26 * Math.cos(angle) * out],
    parts: parts
  }
}

if (typeof module !== "undefined") {
  module.exports = { PARTS: PARTS, parse: parse, ring: ring, pose: pose, newName: newName, obstacle: obstacle, looksOf: looksOf, pretend: pretend }
}
