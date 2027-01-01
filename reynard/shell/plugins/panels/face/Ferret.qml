pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "../../jill/Figure.js" as Jill
import "Head.js" as Head

// The ferret of face setup: it turns its head as the owner turns theirs, its
// eyes a little ahead, inside a ring that fills. Every change is eased here,
// as the camera sees fewer pictures than the screen shows.
Item {
  id: root

  property bool live: false
  // Where the head is turned, in radians: to the right, and down.
  property real yaw: 0
  property real pitch: 0
  property bool happy: false
  // It looks down, at what is typed below it.
  property bool reading: false
  // How far each part of the ring is filled, 0 to 1, clockwise from the top.
  property var ring: []

  // Null until the theme's colors are known.
  property var colors: null
  readonly property bool still: Style.duration(1) <= 0

  property var now: ({ yaw: 0, pitch: 0, gx: 0, gy: 0, eye: 1, ear: 0.25, done: 0, happy: false, ring: [] })
  property real time: 0
  property real nextBlink: 2

  function goal() {
    return {
      yaw: happy ? 0 : yaw,
      pitch: happy ? 0 : pitch + (reading ? 0.12 : 0),
      gx: happy ? 0 : Math.max(-1, Math.min(1, yaw * 2.4)),
      gy: happy ? 0 : Math.max(-1, Math.min(1, pitch * 3.4 + (reading ? 0.9 : 0))),
      eye: happy ? 0 : 1,
      ear: happy ? 0.85 : 0.25,
      done: happy ? 1 : 0
    }
  }

  // Each goes a share of what is left, by how long it has been: the eyes soon,
  // the head after them, the ring gently.
  readonly property var speeds: ({ yaw: 9, pitch: 9, gx: 16, gy: 16, eye: 22, ear: 12, done: 13 })

  function step(seconds) {
    var to = goal()
    var next = {}
    for (let key in speeds) next[key] = now[key] + (to[key] - now[key]) * (still ? 1 : 1 - Math.exp(-speeds[key] * seconds))
    next.ring = ring.map(function(full, i) {
      var is = now.ring[i] || 0
      return is + (full - is) * (still ? 1 : 1 - Math.exp(-8 * seconds))
    })
    // Closing the eyes, it shuts them flat and only then smiles with them.
    next.happy = happy
    if (!happy && !still) {
      time += seconds
      const into = time - nextBlink
      if (into > 0.16) nextBlink = time + 2.4 + Math.random() * 2.4
      else if (into > 0) next.eye = Math.min(next.eye, Math.abs(into - 0.08) / 0.08)
    }
    now = next
    canvas.requestPaint()
  }

  function reset() {
    now = { yaw: 0, pitch: 0, gx: 0, gy: 0, eye: 1, ear: 0.25, done: 0, happy: false, ring: [] }
    time = 0
    nextBlink = 2
    canvas.requestPaint()
  }

  onLiveChanged: {
    if (!live) return
    iconColors.running = true
    reset()
    if (still) step(1)
  }
  onYawChanged: if (still) step(1)
  onHappyChanged: if (still) step(1)
  onRingChanged: if (still) step(1)
  onReadingChanged: if (still) step(1)

  FrameAnimation {
    running: root.live && !root.still && root.colors !== null
    onTriggered: root.step(Math.min(frameTime, 0.05))
  }

  // The app icons' colors, worked out where the icons' are.
  Process {
    id: iconColors
    command: ["bash", "-c", "file=$1; { reynard-theme-color --file \"$file\" --all; reynard-theme-color --file \"$file\" --raw | sed 's/^/raw_/'; } | reynard-theme-icon-palette", "bash", Commons.Color.currentThemePath + "/colors.toml"]
    stdout: StdioCollector {
      onStreamFinished: {
        var colors = Jill.palette(text)
        if (colors) root.colors = colors
        canvas.requestPaint()
      }
    }
  }

  Canvas {
    id: canvas
    // As large as the screen's own pixels, and shrunk back: Canvas draws at a
    // whole-number scale, which blurs on a screen at 1.6.
    readonly property real ratio: Window.window ? Window.window.devicePixelRatio : Screen.devicePixelRatio
    width: Math.round(root.width * ratio)
    height: Math.round(root.height * ratio)
    scale: 1 / ratio
    transformOrigin: Item.TopLeft
    renderStrategy: Canvas.Immediate
    // It comes with its colors, rather than all at once a moment later.
    opacity: root.colors !== null ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }
    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      if (!root.colors) return
      ctx.scale(width / 512, width / 512)
      Head.scene(ctx, root.colors, root.now)
    }
  }
}
