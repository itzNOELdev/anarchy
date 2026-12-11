import QtQuick
import QtQuick.Shapes

// The Anarchy wordmark from logo.svg, shaded into five horizontal bands from
// the theme's accent to match the shutdown icon (anarchy-theme-logo-colors).
// At the SVG's own size its 10-unit pixels sit on a 10px grid (84x18), the
// size of Plymouth's logo.png.
Item {
  id: logo

  property color color

  width: 840
  height: 180

  readonly property string wordmarkPath: "M30 10L30 20L20 20L20 80L0 80L0 90L10 90L10 100L20 100L20 160L50 160L50 100L90 100L90 160L100 160L100 150L110 150L110 140L120 140L120 0L40 0L40 10ZM50 20L90 20L90 80L50 80ZM130 0L130 140L140 140L140 150L150 150L150 160L160 160L160 30L190 30L190 160L200 160L200 150L210 150L210 140L220 140L220 30L210 30L210 20L200 20L200 10L160 10L160 0ZM250 20L250 80L230 80L230 90L240 90L240 100L250 100L250 160L280 160L280 100L320 100L320 160L330 160L330 150L340 150L340 140L350 140L350 0L270 0L270 10L260 10L260 20ZM280 20L320 20L320 80L280 80ZM360 80L360 90L380 90L380 100L360 100L360 110L370 110L370 120L380 120L380 180L410 180L410 120L450 120L450 180L480 180L480 100L410 100L410 90L460 90L460 80L470 80L470 70L480 70L480 0L400 0L400 10L390 10L390 20L380 20L380 70L370 70L370 80ZM450 20L450 70L410 70L410 20ZM590 0L510 0L510 10L500 10L500 20L490 20L490 160L570 160L570 150L580 150L580 140L590 140L590 120L580 120L580 110L570 110L570 100L560 100L560 140L520 140L520 20L560 20L560 60L570 60L570 50L580 50L580 40L590 40ZM620 20L620 70L610 70L610 80L600 80L600 90L620 90L620 160L650 160L650 90L690 90L690 160L700 160L700 150L710 150L710 140L720 140L720 90L730 90L730 80L740 80L740 70L720 70L720 20L710 20L710 10L700 10L700 0L690 0L690 70L650 70L650 0L640 0L640 10L630 10L630 20ZM750 10L750 70L810 70L810 140L780 140L780 80L760 80L760 90L750 90L750 140L760 140L760 150L770 150L770 160L820 160L820 150L830 150L830 140L840 140L840 30L830 30L830 20L820 20L820 10L810 10L810 50L780 50L780 0L760 0L760 10Z"

  // Same five-step lightness and saturation curve as anarchy-theme-logo-colors,
  // mapped onto the wordmark's 18-row pixel grid (rows 0..4, 5..6, 7..10, 11..13, 14..17).
  readonly property var bands: {
    const h = color.hslHue < 0 ? 0 : color.hslHue
    const l = color.hslLightness
    const s = color.hslSaturation
    const mid = Math.max(0.45, Math.min(0.72, l))
    const l0 = Math.min(0.92, mid + (1 - mid) * 0.62)
    const l1 = Math.min(0.84, mid + (1 - mid) * 0.30)
    const l3 = Math.max(0.28, mid * 0.66)
    const l4 = Math.max(0.18, mid * 0.38)
    return [
      { start: 0, end: 5, color: Qt.hsla(h, s, l0, 1) },
      { start: 5, end: 7, color: Qt.hsla(h, s, l1, 1) },
      { start: 7, end: 11, color: Qt.hsla(h, s, mid, 1) },
      { start: 11, end: 14, color: Qt.hsla(h, s * 0.65, l3, 1) },
      { start: 14, end: 18, color: Qt.hsla(h, s * 0.50, l4, 1) }
    ]
  }

  Repeater {
    model: logo.bands

    Item {
      required property var modelData

      x: 0
      y: logo.height * modelData.start / 18
      width: logo.width
      height: logo.height * modelData.end / 18 - y
      clip: true

      Shape {
        y: -parent.y
        width: logo.width
        height: logo.height

        ShapePath {
          fillColor: modelData.color
          strokeColor: "transparent"
          fillRule: ShapePath.OddEvenFill
          scale: Qt.size(logo.width / 840, logo.height / 180)

          PathSvg {
            path: logo.wordmarkPath
          }
        }
      }
    }
  }
}
