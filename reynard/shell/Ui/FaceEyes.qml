pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes

// Face Unlock's symbol: two eyes between brackets. Set what is going on and it
// goes there from wherever it is. It moves by itself only while it looks.
// In the shell it is FaceSymbol; the login screen, which has none of the
// shell's settings, draws this one as it is.
Item {
  id: root

  // "waiting", "looking", "found" (it is you), "open" (and let in), "no"
  // (somebody else, or something is wrong) or "asleep" (it won't look now).
  property string mode: "waiting"
  property color ink
  // Nothing moves, only changes.
  property bool still: false
  // Where the eyes look, -1 to 1 each way. Whoever sets these turns the
  // glancing about off.
  property bool glances: true
  property real gazeX: 0
  property real gazeY: 0

  readonly property bool looking: mode === "looking"
  readonly property bool glancing: looking && glances && visible && !still

  // What it is made of, 0 to 1 each.
  property real lids: mode === "asleep" ? 0 : 1
  property real wide: mode === "found" || mode === "open" ? 1 : 0
  property real happy: mode === "open" ? 1 : 0
  property real flat: mode === "no" ? 1 : 0
  property real blink: 1
  property real lookX: 0
  property real lookY: 0

  Behavior on lids { NumberAnimation { duration: root.duration(160); easing.type: Easing.OutCubic } }
  Behavior on wide { NumberAnimation { duration: root.duration(180); easing.type: Easing.OutCubic } }
  Behavior on happy { NumberAnimation { duration: root.duration(180); easing.type: Easing.OutCubic } }
  Behavior on flat { NumberAnimation { duration: root.duration(180); easing.type: Easing.OutCubic } }
  Behavior on lookX { NumberAnimation { duration: root.duration(140); easing.type: Easing.OutCubic } }
  Behavior on lookY { NumberAnimation { duration: root.duration(140); easing.type: Easing.OutCubic } }

  function duration(ms) {
    return still ? 0 : ms
  }

  implicitHeight: 24
  implicitWidth: height * 60 / 44

  readonly property real unit: height / 44
  readonly property real inward: 5 * wide * (1 - happy) - 2.5 * happy

  // A quick move, a moment there, and on: as eyes do it. A blink now and then.
  Timer {
    id: glance
    property int step: 0
    readonly property var spots: [[-1, -0.2], [0.2, 0.7], [1, -0.1], [-0.5, -0.8], [0.9, 0.5], [0, 0]]
    interval: 320
    repeat: true
    running: root.glancing
    triggeredOnStart: true
    onTriggered: {
      root.lookX = spots[step % spots.length][0]
      root.lookY = spots[step % spots.length][1]
      if (step % 4 === 2) blinking.restart()
      step += 1
    }
    onRunningChanged: {
      if (running) return
      step = 0
      root.lookX = 0
      root.lookY = 0
    }
  }

  SequentialAnimation {
    id: blinking
    NumberAnimation { target: root; property: "blink"; to: 0; duration: root.duration(60); easing.type: Easing.OutCubic }
    NumberAnimation { target: root; property: "blink"; to: 1; duration: root.duration(90); easing.type: Easing.OutCubic }
    onStopped: root.blink = 1
  }

  component Bracket: Shape {
    id: bracket
    property int side: 1
    readonly property real outer: (30 + side * (26 - root.inward)) * root.unit
    readonly property real inner: outer - side * 9.5 * root.unit
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: root.ink
      strokeWidth: 4.6 * root.unit
      fillColor: "transparent"
      capStyle: ShapePath.FlatCap
      joinStyle: ShapePath.MiterJoin
      startX: bracket.inner
      startY: 4.3 * root.unit
      PathLine { x: bracket.outer; y: 4.3 * root.unit }
      PathLine { x: bracket.outer; y: 39.7 * root.unit }
      PathLine { x: bracket.inner; y: 39.7 * root.unit }
    }
  }

  // A pill that closes to a dot, and opens again as an arc or a line.
  component Eye: Shape {
    id: eye
    property int side: 1
    readonly property real open: Math.min(root.lids, root.blink)
    readonly property real shut: Math.min(1, root.happy * 2)
    readonly property real arc: Math.max(0, root.happy * 2 - 1)
    readonly property real line: Math.max(0, root.flat * 2 - 1, root.happy > 0 ? 0 : 1 - open * 2)
    readonly property real cx: 30 + side * (7.4 + 0.6 * root.wide * (1 - root.happy) + 1.2 * arc + 0.6 * line)
      + (root.glances ? root.lookX : root.gazeX) * (1 - root.wide) * 4.6
    readonly property real cy: 22 + (root.glances ? root.lookY : root.gazeY) * (1 - root.wide) * 4.2
    readonly property real tall: (3.9 + 1.2 * root.wide) * Math.max(0, open * 2 - 1) * (1 - shut) * Math.max(0, 1 - root.flat * 2) + 0.01
    readonly property real across: 5 * arc + 3 * line
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: root.ink
      strokeWidth: (7 + 0.8 * root.wide * (1 - root.happy) - 2.6 * eye.arc - 2.8 * eye.line) * root.unit
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin
      startX: (eye.cx - eye.across) * root.unit
      startY: (eye.cy - eye.tall + 2.6 * eye.arc) * root.unit
      PathQuad {
        x: (eye.cx + eye.across) * root.unit + 0.02
        y: (eye.cy + eye.tall + 2.6 * eye.arc) * root.unit
        controlX: eye.cx * root.unit
        controlY: (eye.cy - 6.4 * eye.arc) * root.unit
      }
    }
  }

  Bracket { side: -1 }
  Bracket { side: 1 }
  Eye { side: -1 }
  Eye { side: 1 }
}
