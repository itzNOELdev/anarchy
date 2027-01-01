pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import qs.Commons
import "Melt.js" as Melt

// Shows a glyph on its way to becoming another, in place of the text that is one
// or the other. It reads their shapes from the font, and draws only while `active`.
Canvas {
  id: root

  // The glyph and where its text stands in the parent: { text, family, size,
  // scale, x, baseline, native }, the last for text drawn by NativeRendering,
  // which stands on whole pixels. One with no text is a point.
  property var place: null
  property color color: Color.foreground
  readonly property bool active: now !== null

  // The glyph last at rest, or on its way.
  property var rest: null
  property var now: null
  property var ahead: null
  property var to: null
  property var next: null
  property real dotted: 0
  property real pace: Melt.PACE

  // The screen's own pixels, as many as `side` logical ones take.
  property real side: 20
  readonly property real ratio: Window.window ? Window.window.devicePixelRatio : Screen.devicePixelRatio
  readonly property int pixels: Math.ceil(side * ratio)

  width: pixels / ratio
  height: width
  visible: active
  renderTarget: Canvas.Image
  renderStrategy: Canvas.Immediate

  // The old glyph takes the text's place before the new one is seen. Where that
  // one stands is known by the next frame, when everything about it has changed.
  property bool stale: false
  onPlaceChanged: {
    if (!root.active && root.changes()) root.begin()
    if (root.active) root.stale = true
    else settling.start()
  }

  // What changes about a glyph changes piece by piece, so one is remembered
  // only once all of it has.
  Timer {
    id: settling
    interval: 0
    onTriggered: if (!root.active) root.rest = root.place
  }
  onPixelsChanged: root.stop()

  function stop() {
    root.now = root.ahead = root.to = root.next = null
    root.rest = root.place
    root.stale = false
  }

  // Settles on whole pixels of the screen, wherever the parent stands.
  function settle() {
    var middle = parent.mapToItem(null, parent.width / 2, parent.height / 2)
    root.x = Math.round((middle.x - width / 2) * ratio) / ratio - middle.x + parent.width / 2
    root.y = Math.round((middle.y - height / 2) * ratio) / ratio - middle.y + parent.height / 2
  }

  function read(place) {
    if (place.text === "") return Melt.dot(root.pixels, -1)
    var ctx = getContext("2d")
    ctx.reset()
    var top = parent.mapToItem(null, parent.width / 2, parent.height / 2).y - parent.height / 2
    var baseline = place.native ? Math.round((top + place.baseline) * ratio) / ratio - top : place.baseline
    ctx.translate(place.x - root.x, baseline - root.y)
    ctx.scale(place.scale, place.scale)
    ctx.font = place.size + "px \"" + place.family + "\""
    ctx.fillStyle = "white"
    ctx.fillText(place.text, 0, 0)
    return Melt.form(ctx.getImageData(0, 0, root.pixels, root.pixels).data, root.pixels)
  }

  function changes() {
    var from = root.rest, to = root.place
    return from !== null && to !== null && (from.text !== to.text || from.family !== to.family)
  }

  function begin() {
    if (!available || !getContext("2d") || Style.reduceMotion) return
    root.settle()
    var shape = root.read(root.rest)
    root.ahead = shape.slice()
    root.now = shape
    requestPaint()
  }

  FrameAnimation {
    running: root.active
    onTriggered: {
      if (root.stale) {
        root.stale = false
        const from = root.rest
        root.rest = root.place
        if (root.place === null) {
          root.stop()
          return
        }
        const point = from.text === "" || root.place.text === ""
        root.pace = point ? Melt.POINT_PACE : Melt.PACE
        root.next = root.read(root.place)
        root.to = Melt.dot(root.pixels, root.pixels * 0.15)
        root.dotted = point ? Melt.DOT_TIME : 0
      }
      root.dotted -= frameTime
      if (root.next && root.dotted <= 0) {
        root.to = root.next
        root.next = null
      }
      if (Melt.step(root.now, root.ahead, root.to, frameTime, root.pace) && !root.next) root.stop()
      else root.requestPaint()
    }
  }

  onPaint: {
    var ctx = getContext("2d")
    ctx.reset()
    if (!root.now) return
    ctx.scale(1 / ratio, 1 / ratio)
    ctx.fillStyle = root.color
    for (let y = 0, i = 0; y < root.pixels; y++) {
      for (let x = 0; x < root.pixels; x++, i++) {
        const covered = Melt.covered(root.now[i])
        if (covered === 0) continue
        // Whole pixels in a row are one piece.
        const from = x
        while (covered === 1 && x + 1 < root.pixels && Melt.covered(root.now[i + 1]) === 1) { x++; i++ }
        ctx.globalAlpha = covered
        ctx.fillRect(from, y, x - from + 1, 1)
      }
    }
  }
}
