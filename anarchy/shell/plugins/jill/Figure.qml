import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "Figure.js" as Drawing

// Jill herself. She moves only while she is on screen, and holds each pose
// still when animations are off.
Item {
  id: root

  // One of Drawing.poses.
  property string pose: "resting"
  // Whether she is on screen.
  property bool live: false

  readonly property bool still: Style.reduceMotion
  property var colors: null
  property var now: Object.assign({}, Drawing.rest)
  property var speed: Drawing.atRest()
  property real time: 0
  property real poseStart: 0

  function settle() {
    if (!still) return
    now = Drawing.goal(pose, 2.2)
    canvas.requestPaint()
  }

  onPoseChanged: {
    poseStart = time
    settle()
  }
  onStillChanged: settle()
  onLiveChanged: {
    if (!live) return
    palette.running = true
    // She was curled up while nobody looked.
    now = Object.assign({}, Drawing.rest)
    speed = Drawing.atRest()
    poseStart = time
    settle()
  }

  Connections {
    target: Commons.Color
    function onAccentChanged() { if (root.live) palette.running = true }
    function onBackgroundChanged() { if (root.live) palette.running = true }
  }

  // The app icons' colors, worked out where the icons' are.
  Process {
    id: palette
    command: ["bash", "-c", "file=$1; { anarchy-theme-color --file \"$file\" --all; anarchy-theme-color --file \"$file\" --raw | sed 's/^/raw_/'; } | anarchy-theme-icon-palette", "bash", Commons.Color.currentThemePath + "/colors.toml"]
    stdout: StdioCollector {
      onStreamFinished: {
        var colors = Drawing.palette(text)
        if (colors) root.colors = colors
        canvas.requestPaint()
      }
    }
  }

  // Thirty drawings a second are enough for paper, and ten once she only
  // breathes: each is drawn on the processor.
  readonly property bool calm: (pose === "resting" || pose === "hello" || pose === "ready" || pose === "sorry") && time - poseStart > 2.5
  Timer {
    interval: root.calm ? 100 : 33
    repeat: true
    running: root.live && !root.still && root.colors !== null
    onTriggered: {
      var passed = interval / 1000
      root.time += passed
      Drawing.step(root.now, root.speed, Drawing.goal(root.pose, root.time - root.poseStart), passed)
      canvas.requestPaint()
    }
  }

  Canvas {
    id: canvas
    anchors.fill: parent
    canvasSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
    renderStrategy: Canvas.Immediate
    visible: root.colors !== null
    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      if (!root.colors) return
      var scale = Math.min(width, height) / 556
      ctx.scale(scale, scale)
      ctx.translate(22, 22)
      Drawing.draw(ctx, root.colors, root.now, root.time)
    }
  }
}
