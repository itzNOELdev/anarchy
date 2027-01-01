pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons
import "../../Commons/BorderGeometry.js" as Geometry
import "Outline.js" as Outline

// The card's body in the theme's menu colors, border and corners: Jill's circle
// melted into the sheet that holds the words. The circle never moves; the sheet
// is beside it in the small card, and grows down from behind it in the large.
// The card opens as the circle alone, and the sheet comes out of it.
Item {
  id: root

  property bool expanded: false
  property size small
  property size large

  readonly property real circleRadius: Style.space(92)
  // Where the sheet comes to rest, for whatever lies on it.
  readonly property rect sheet: at(expanded ? 1 : 0)

  // How far it has grown, from 0 to 1.
  property real grown: expanded ? 1 : 0
  Behavior on grown {
    NumberAnimation {
      // It covers hundreds of pixels, so unlike a popup it needs a soft start:
      // the usual curve would jump a quarter of the way in one frame.
      duration: Style.duration(300)
      easing.type: Easing.Bezier
      easing.bezierCurve: [0.3, 0, 0.1, 1, 1, 1]
    }
  }
  // How far the sheet is out of the circle: 0 is not at all, and a little over
  // 1 is a push that carries it too far before it settles.
  property real out: 1
  readonly property rect sheetNow: emerging(at(grown), out)

  function emerging(rest, p) {
    if (p === 1) return rest
    var mix = (a, b, q) => a + (b - a) * Math.max(0, Math.min(1, q)), R = circleRadius
    var top = mix(R * 0.7, rest.y, p * 1.5), bottom = mix(R * 1.3, rest.y + rest.height, p * 1.5)
    var x = mix(R, rest.x, (p - 0.4) / 0.6)
    return Qt.rect(x, top, R * 2 + (rest.x + rest.width - R * 2) * p - x, bottom - top)
  }

  function at(p) {
    var mix = (a, b) => a + (b - a) * p
    var x = mix(circleRadius * 2 + Style.space(9), Style.space(52)), y = mix(0, Style.space(68))
    return Qt.rect(x, y, mix(small.width, large.width) - x, mix(small.height, large.height) - y)
  }

  readonly property var spec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))
  readonly property real borderWidth: Geometry.maxWidth(spec.widths)
  readonly property var colors: spec.gradient && spec.gradient.enabled ? spec.gradient.colors : [Border.color(spec), Border.color(spec)]
  readonly property var ends: Geometry.gradientEndpoints(width, height, spec.gradient ? spec.gradient.angle || 0 : 0)

  function outline(inset) {
    var s = sheetNow
    if (s.width < 1 || s.height < 1) return ""
    var joined = Style.space(10) + Style.space(16) * grown
    return Outline.melted(circleRadius, out > 0 ? { x0: s.x, y0: s.y, x1: s.x + s.width, y1: s.y + s.height } : null,
      Math.min(Style.cornerRadius, Style.space(28)), joined + (Style.space(26) - joined) * Math.max(0, 1 - out), inset)
  }

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      strokeWidth: -1
      fillColor: Commons.Color.menu.background
      // Under the middle of the border, so no light shows between the two.
      PathSvg { path: root.outline(root.borderWidth / 2) }
    }
    ShapePath {
      strokeWidth: -1
      fillRule: ShapePath.OddEvenFill
      fillGradient: LinearGradient {
        x1: root.ends.x1
        y1: root.ends.y1
        x2: root.ends.x2
        y2: root.ends.y2
        GradientStop { position: Geometry.stopPosition(root.colors, 0); color: Geometry.stopColor(root.colors, 0) }
        GradientStop { position: Geometry.stopPosition(root.colors, 1); color: Geometry.stopColor(root.colors, 1) }
        GradientStop { position: Geometry.stopPosition(root.colors, 2); color: Geometry.stopColor(root.colors, 2) }
        GradientStop { position: Geometry.stopPosition(root.colors, 3); color: Geometry.stopColor(root.colors, 3) }
      }
      PathSvg { path: root.borderWidth > 0 ? root.outline(0) + root.outline(root.borderWidth) : "" }
    }
  }
}
