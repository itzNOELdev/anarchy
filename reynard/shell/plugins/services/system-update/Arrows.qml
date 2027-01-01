pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import qs.Commons

// The two arrows of an update. They wind out of the middle onto their ring, each
// along a spiral of its own, and wind on into the middle again to leave.
Item {
  id: root

  // 0 in the middle, 1 on the ring, 2 in the middle again.
  property real journey: 1
  property color color: Color.foreground

  onJourneyChanged: canvas.requestPaint()
  onColorChanged: canvas.requestPaint()

  Canvas {
    id: canvas

    // The screen's own pixels, shrunk back, as in jill/Figure.qml.
    readonly property real ratio: Window.window ? Window.window.devicePixelRatio : Screen.devicePixelRatio

    // In units of a 24 square, and angles in radians, clockwise from the top.
    readonly property real ring: 7.7
    readonly property real thick: 1.45
    readonly property real wide: 4.1
    readonly property real head: 6.4
    // From the head's foot to the end of the tail, and where the foot rests.
    readonly property real tail: 1.75
    readonly property real foot: 0.72
    // How far round an arrow goes on its way between the middle and the ring.
    readonly property real winding: 5.2

    width: Math.round(root.width * ratio)
    height: width
    scale: 1 / ratio
    transformOrigin: Item.TopLeft

    // How far from the middle the path is after going round so far: out to the
    // ring, on it, and in again from where the foot rests.
    function out(way) {
      var left = Math.min(way, winding * 2 + tail - way)
      return left <= 0 ? 0 : left >= winding ? ring : ring * Math.sin(left / winding * Math.PI / 2)
    }

    // A place on the path: where it is, which way it goes there, and how small
    // what stands there is, as everything in the middle is one point.
    function on(way, turned) {
      var r = out(way), slope = (out(way + 0.01) - out(way - 0.01)) / 0.02
      var angle = turned + foot + way - winding - tail
      var x = slope * Math.sin(angle) + r * Math.cos(angle), y = r * Math.sin(angle) - slope * Math.cos(angle)
      var length = Math.hypot(x, y) || 1
      return { x: 12 + r * Math.sin(angle), y: 12 - r * Math.cos(angle), along: x / length, down: y / length, size: Math.min(1, r / ring * 1.3) }
    }

    function arrow(ctx, turned) {
      var way = root.journey * (winding + tail)
      // The tail stretches in flight, and tapers off.
      var flight = Math.sin(root.journey * Math.PI)
      flight *= flight
      var length = tail * (1 + 1.1 * flight), steps = 30, sides = []
      for (let i = 0; i <= steps; i++) {
        const p = on(way - length * i / steps, turned)
        const half = thick * p.size * (1 - 0.75 * flight * i / steps)
        sides.push([p.x - p.down * half, p.y + p.along * half, p.x + p.down * half, p.y - p.along * half])
      }
      ctx.beginPath()
      for (let i = 0; i <= steps; i++) ctx.lineTo(sides[i][0], sides[i][1])
      for (let i = steps; i >= 0; i--) ctx.lineTo(sides[i][2], sides[i][3])
      ctx.closePath()
      ctx.fill()

      var at = on(way, turned), spread = wide * at.size, reach = head * at.size
      ctx.beginPath()
      ctx.moveTo(at.x + at.along * reach, at.y + at.down * reach)
      ctx.lineTo(at.x - at.down * spread, at.y + at.along * spread)
      ctx.lineTo(at.x + at.down * spread, at.y - at.along * spread)
      ctx.closePath()
      ctx.fill()
    }

    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      if (root.journey <= 0 || root.journey >= 2) return
      ctx.scale(width / 24, height / 24)
      ctx.fillStyle = root.color
      arrow(ctx, 0)
      arrow(ctx, Math.PI)
    }
  }
}
