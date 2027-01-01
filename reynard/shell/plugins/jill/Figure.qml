pragma ComponentBehavior: Bound
import QtQuick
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
    iconColors.running = true
    // Curled up if she is off, and otherwise on her way up.
    now = Object.assign({}, Drawing.rest, pose === "resting" ? {} : { lift: 0.6, eye: 1 })
    speed = Drawing.atRest()
    poseStart = time
    settle()
  }

  Connections {
    target: Commons.Color
    function onAccentChanged() { if (root.live) iconColors.running = true }
    function onBackgroundChanged() { if (root.live) iconColors.running = true }
  }

  // The app icons' colors, worked out where the icons' are.
  Process {
    id: iconColors
    command: ["bash", "-c", "file=$1; { reynard-theme-color --file \"$file\" --all; reynard-theme-color --file \"$file\" --raw | sed 's/^/raw_/'; } | reynard-theme-icon-palette", "bash", Commons.Color.currentThemePath + "/colors.toml"]
    stdout: StdioCollector {
      onStreamFinished: {
        var colors = Drawing.palette(text)
        if (colors) root.colors = colors
        canvas.requestPaint()
      }
    }
  }

  // Drawn on every screen refresh up to about sixty a second, and half as often
  // once she only breathes. Always whole refreshes apart: an uneven beat is
  // what reads as jitter.
  readonly property bool calm: pose !== "working" && pose !== "speaking" && time - poseStart > 2.5
  FrameAnimation {
    property int skipped: 0
    property real waited: 0
    running: root.live && !root.still && root.colors !== null
    onTriggered: {
      waited += Math.min(frameTime, 0.05)
      var every = Math.max(1, Math.round((root.calm ? 1 / 30 : 1 / 60) / Math.max(0.002, smoothFrameTime)))
      if (++skipped < every) return
      root.time += waited
      Drawing.step(root.now, root.speed, Drawing.goal(root.pose, root.time - root.poseStart), waited)
      skipped = 0
      waited = 0
      canvas.requestPaint()
    }
  }

  Canvas {
    id: canvas
    // Canvas draws at a whole-number scale, which blurs on a screen at 1.6.
    // So it is as large as the screen's own pixels, and shrunk back.
    readonly property real ratio: Window.window ? Window.window.devicePixelRatio : Screen.devicePixelRatio
    width: Math.round(root.width * ratio)
    height: Math.round(root.height * ratio)
    scale: 1 / ratio
    transformOrigin: Item.TopLeft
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
