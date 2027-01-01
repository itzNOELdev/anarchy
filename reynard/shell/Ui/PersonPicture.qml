pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell.Widgets

// Somebody's picture, or the first letter of their name, in one of `shapes`.
// The login screen, which has none of the shell's settings, draws it as it is.
Item {
  id: root

  property string letter: ""
  property string family: ""
  property color ink
  property color paper
  // "theme" rounds it as much as the desktop's windows, for its size; the rest
  // are what they are called.
  property string shape: "theme"
  property real corner: 0
  readonly property bool squircle: shape === "squircle"
  readonly property real radius: shape === "circle" ? width / 2
    : shape === "square" ? 0
    : shape === "rounded" ? width * 0.2
    : Math.min(width / 2, corner * Math.max(1, width / 72))
  // The picture, or what shows it in its place and whether that has one.
  property url source
  default property alias picture: holder.data
  property bool ready: plain.status === Image.Ready
  property bool lettered: true

  implicitWidth: 100
  implicitHeight: width

  // A superellipse: sides that never quite run straight into its corners.
  component Squircle: Shape {
    id: curve
    property color fill
    property color line: "transparent"
    property real thick: 0
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      fillColor: curve.fill
      strokeColor: curve.thick > 0 ? curve.line : "transparent"
      strokeWidth: curve.thick
      joinStyle: ShapePath.RoundJoin
      PathPolyline {
        path: {
          var points = [], a = (curve.width - curve.thick) / 2, c = curve.width / 2
          if (a <= 0) return points
          for (let i = 0; i <= 128; i++) {
            const t = (i / 128 * 2 + 0.25) * Math.PI, x = Math.cos(t), y = Math.sin(t)
            points.push(Qt.point(c + a * Math.sign(x) * Math.pow(Math.abs(x), 0.42), c + a * Math.sign(y) * Math.pow(Math.abs(y), 0.42)))
          }
          return points
        }
      }
    }
  }

  Rectangle {
    visible: !root.squircle
    anchors.fill: parent
    radius: root.radius
    antialiasing: true
    color: root.paper
    border.width: 2
    border.color: Qt.alpha(root.ink, 0.25)
  }
  Loader {
    anchors.fill: parent
    active: root.squircle
    sourceComponent: Squircle { fill: root.paper; line: Qt.alpha(root.ink, 0.25); thick: 2 }
  }

  Text {
    objectName: "avatarLetter"
    textFormat: Text.PlainText
    anchors.centerIn: parent
    opacity: root.lettered && !root.ready ? 1 : 0
    text: root.letter
    color: root.ink
    font.family: root.family
    font.pixelSize: Math.max(1, Math.round(root.width * 0.44))
    renderType: Text.QtRendering
  }

  ClippingRectangle {
    id: clip
    anchors.fill: parent
    radius: root.squircle ? 0 : root.radius
    color: "transparent"
    opacity: root.ready ? 1 : 0
    layer.enabled: root.squircle
    layer.smooth: true
    layer.effect: MultiEffect {
      maskEnabled: true
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1
      maskSource: mask
    }
    Image {
      id: plain
      anchors.fill: parent
      source: root.source
      sourceSize: Qt.size(400, 400)
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      // The accounts service keeps every picture under the same name.
      cache: false
      mipmap: true
    }
    Item { id: holder; anchors.fill: parent }
  }
  Item {
    id: mask
    anchors.fill: parent
    visible: false
    layer.enabled: root.squircle
    layer.smooth: true
    Loader {
      anchors.fill: parent
      active: root.squircle
      sourceComponent: Squircle { fill: "black" }
    }
  }
}
