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

// A bar's height, 0 to 1. Loudness is heard on a curve, and a linear one would
// leave quiet speech flat.
function barFor(peak) {
  return Math.sqrt(Math.max(0, Math.min(1, Number(peak) || 0)))
}

if (typeof module !== "undefined") {
  module.exports = {
    stateFrom: stateFrom,
    parse: parse,
    timing: timing,
    resultFor: resultFor,
    barFor: barFor
  }
}
