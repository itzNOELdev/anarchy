// Hyprland repeats activewindow and activewindowv2 each time the focused window's
// title changes, right after windowtitle and windowtitlev2. A terminal with a
// spinner in its title does that many times a second, and nothing moved.
//
// Takes the state so far, null at first, and the next event, and returns the new
// state: `titled` is the window whose title just changed, `focused` whether this
// event says the focus may have moved.
function next(state, name, data) {
  var titled = state ? state.titled : ""
  if (name === "windowtitlev2") {
    var comma = data.indexOf(",")
    return { titled: comma < 0 ? data : data.slice(0, comma), focused: false }
  }
  if (name === "activewindow") return { titled: titled, focused: false }
  if (name === "activewindowv2") return { titled: "", focused: titled === "" || titled !== data }
  return { titled: "", focused: false }
}

if (typeof module !== "undefined") module.exports = { next: next }
