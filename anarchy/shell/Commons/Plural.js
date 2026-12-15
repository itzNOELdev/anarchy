// The English form of a plural catalog entry ({ "one": "%1 file", "other":
// "%1 files" }) for a whole count. A plain string is its own form.
function pick(entry, count) {
  if (typeof entry === "string") return entry
  if (!entry || typeof entry !== "object") return undefined
  var form = Math.abs(Math.trunc(Number(count) || 0)) === 1 ? entry.one : entry.other
  return typeof form === "string" && form.length > 0 ? form : entry.other
}

if (typeof module !== "undefined") {
  module.exports = { pick: pick }
}
