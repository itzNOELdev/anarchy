// What the lock screen makes of what Face Unlock's helper says. The helper is
// `mask ask` (see mask/src/wire.rs): one line of JSON for each thing it says.

// Somebody who comes back has been away from the keys and the mouse for at
// least this long. Less is whoever just locked it, on the way out.
var AWAY_MS = 3000
// How long the reason for turning somebody away stays in the field.
var SHOW_MS = 4000

function parse(line) {
  try {
    var said = JSON.parse(String(line || ""))
    return said && typeof said.state === "string" ? said : null
  } catch (e) {
    return null
  }
}

// Whether to show the symbol at all, from the answer to whether it is ready.
// What passes, such as a closed lid or a lockout, keeps it there, asleep.
function configured(said) {
  if (!said) return false
  return said.state === "ready" || (said.state === "not" && ["off", "refused", "broken"].indexOf(said.why) === -1)
}

// The catalog's word for a reason, or "" for one that needs none.
var REASONS = {
  "not-recognized": "notRecognized",
  "eyes-closed": "eyesClosed",
  "look-here": "lookHere",
  "too-dark": "tooDark",
  "too-far": "tooFar",
  "more-than-one": "moreThanOne",
  "camera-busy": "cameraBusy",
  "camera-missing": "cameraMissing",
  "locked-out": "lockedOut",
  "password-due": "passwordDue"
}

function reason(why) {
  return REASONS.hasOwnProperty(why) ? REASONS[why] : ""
}

// Whether input at `now` is somebody coming back.
function cameBack(now, lastInput, lockedAt) {
  return now - Math.max(lastInput, lockedAt) >= AWAY_MS
}

if (typeof module !== "undefined") {
  module.exports = { AWAY_MS: AWAY_MS, SHOW_MS: SHOW_MS, parse: parse, configured: configured, reason: reason, cameBack: cameBack }
}
