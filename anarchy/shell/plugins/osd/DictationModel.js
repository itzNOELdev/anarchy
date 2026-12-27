// What dictation is doing, as voxtype's daemon writes it in its runtime
// folder: `state` holds one word, recording.json the recording under way and
// outcome.json how the last one ended.

var warnSeconds = 10
var freshMs = 3000

function stateFrom(text) {
  var word = String(text || "").trim()
  if (word === "recording" || word === "streaming") return "recording"
  return word === "transcribing" ? "transcribing" : "idle"
}

function parse(text) {
  try {
    var value = JSON.parse(text || "null")
    return value && typeof value === "object" ? value : null
  } catch (e) {
    return null
  }
}

function clock(seconds) {
  var whole = Math.max(0, Math.floor(seconds))
  return Math.floor(whole / 60) + ":" + String(whole % 60).padStart(2, "0")
}

// How long the recording has run, or how long it has left once that is little.
function timing(startedAt, limitSeconds, now) {
  var elapsed = Math.max(0, (now - startedAt) / 1000)
  var left = limitSeconds > 0 ? Math.ceil(limitSeconds - elapsed) : Infinity
  return left <= warnSeconds
    ? { ending: true, clock: clock(left) }
    : { ending: false, clock: clock(elapsed) }
}

// What to say about how a dictation ended, or "" for nothing: the text turning
// up says it went well, and one the user cancelled or barely began needs no
// word. An old outcome is left over from before the shell started.
function resultFor(outcome, now) {
  if (!outcome || outcome.suppressed || !(outcome.at_ms > 0) || now - outcome.at_ms > freshMs) return ""
  switch (outcome.outcome) {
  case "no_speech":
  case "empty":
    return "noSpeech"
  case "no_input":
    return "noInput"
  case "copied_no_text_field":
  case "copied_password_field":
    return "copied"
  case "output_failed":
    return "notTyped"
  case "error":
    return "failed"
  case "ok":
    return outcome.limit_reached ? "limit" : ""
  }
  return ""
}

// The loudness a full bar stands for: the loudest of late, so a soft voice moves
// the bars as much as a strong one, but never so low that a quiet room does.
function referenceFor(reference, peak) {
  return Math.max(0.05, peak, reference * 0.98)
}

// A bar's height, 0 to 1. Above 1, the power pulls loud and quiet apart, so
// syllables and the gaps between them show.
function barFor(peak, reference) {
  return Math.pow(Math.max(0, Math.min(1, peak / reference)), 1.25)
}

// Loudness frames, a hundred a second, that make one bar.
var framesPerBar = 5

// Moves the bars on by a frame, at the speed they arrive and a little faster or
// slower to stay one and a half behind: arrivals are uneven, and this keeps
// that out of the movement.
function glide(travelled, arrived, seconds) {
  var behind = arrived - travelled
  if (behind > 4) return arrived - 1.5
  var speed = 100 / framesPerBar * (1 + 0.12 * (behind - 1.5))
  return Math.min(arrived, travelled + Math.max(0, speed) * Math.min(seconds, 0.1))
}

if (typeof module !== "undefined") {
  module.exports = {
    stateFrom: stateFrom,
    parse: parse,
    timing: timing,
    resultFor: resultFor,
    referenceFor: referenceFor,
    barFor: barFor,
    glide: glide
  }
}
