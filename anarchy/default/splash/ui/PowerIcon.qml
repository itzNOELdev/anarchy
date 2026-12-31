import QtQuick
import QtQuick.Shapes

// The power button's ring and stroke, drawn as the padlock is (Lock.qml) and
// not from a font, which the login screen's doesn't carry. On a 16x16 grid.
Shape {
  id: icon

  property color color

  readonly property real unit: height / 16

  width: height
  preferredRendererType: Shape.CurveRenderer

  ShapePath {
    strokeColor: icon.color
    strokeWidth: 2 * icon.unit
    fillColor: "transparent"
    capStyle: ShapePath.FlatCap

    PathAngleArc {
      centerX: 8 * icon.unit
      centerY: 9 * icon.unit
      radiusX: 6 * icon.unit
      radiusY: 6 * icon.unit
      startAngle: -50
      sweepAngle: 280
    }
  }

  ShapePath {
    strokeColor: icon.color
    strokeWidth: 2 * icon.unit
    fillColor: "transparent"
    capStyle: ShapePath.FlatCap
    startX: 8 * icon.unit
    startY: 0

    PathLine { x: 8 * icon.unit; y: 8 * icon.unit }
  }
}
