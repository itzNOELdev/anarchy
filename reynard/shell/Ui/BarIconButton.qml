pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Commons

WidgetButton {
  id: root

  property Component iconComponent: null
  property real slotSize: Style.bar.iconSlot
  property real opticalSize: Style.bar.iconCanvas
  property real iconSize: Math.min(Style.bar.iconSize, opticalSize)
  readonly property real visualIconSize: Style.bar.iconSize
  readonly property real canvasSize: Math.max(visualIconSize, opticalSize)
  property string labelText: ""
  // For an icon from a font that has no figures.
  property string labelFamily: fontFamily
  // As it arrives and leaves, how far its mark turns, and how far it swings
  // from its top, in degrees.
  property real turn: 0
  property real swing: 0
  readonly property bool here: !arrival || arrival.here
  readonly property real journey: arrival ? arrival.journey : 1
  property bool debugOpticalBounds: Quickshell.env("REYNARD_DEBUG_BAR_ICONS") === "1"
  // The empty canvas either side of a full-size icon, and of a narrow one
  // (the battery).
  readonly property real labelInset: (canvasSize - visualIconSize) / 2
  readonly property real iconInset: (canvasSize - (glyph.visible ? glyph.paintedWidth : customIcon.paintedWidth)) / 2
  // The label starts where a full-size icon's ink would, so the gap to the
  // neighbour is an icon's, and sits a fixed gap from this icon's ink however
  // narrow it is. Whole pixels, so the slot's neighbours stay on the pixel grid.
  readonly property real labelExtent: label.visible ? Math.round(label.implicitWidth + Style.space(6) + labelInset - iconInset) : 0
  // From the label's left edge to the icon's right, for marks that span both.
  readonly property real paintedContentWidth: content.width - labelInset - iconInset
  // A label shifts the icon within the centered group.
  readonly property real opticalCenterErrorX:
    content.x + opticalCanvas.x + (glyph.visible ? glyph.paintedCenterX : customIcon.width / 2 + customIcon.centerErrorX) - root.width / 2
      - labelExtent / 2
  readonly property real opticalCenterErrorY:
    content.y + (glyph.visible ? glyph.paintedCenterY : customIcon.height / 2 + customIcon.centerErrorY) - root.height / 2
  readonly property real glyphPaintedWidth: glyph.visible ? glyph.paintedWidth : 0
  readonly property real glyphPaintedHeight: glyph.visible ? glyph.paintedHeight : 0
  readonly property real glyphBaselineY: glyph.visible ? glyph.baselineY : 0
  readonly property int glyphFontSize: glyph.visible ? glyph.renderedFontSize : 0
  readonly property real componentPaintedWidth: customIcon.visible ? customIcon.paintedWidth : 0
  readonly property real componentPaintedHeight: customIcon.visible ? customIcon.paintedHeight : 0
  readonly property rect componentSourceBounds: customIcon.sourceBounds

  // An icon that changes shape turns into its next one.
  labelVisible: false
  hasVisualContent: text !== "" || iconComponent !== null || labelText !== ""
  fontSize: Style.bar.iconFont
  // A label widens the slot by what it adds, so the margins stay an icon's.
  fixedWidth: vertical ? -1 : slotSize + labelExtent
  fixedHeight: vertical ? slotSize : -1

  Item {
    id: content
    // Exact coordinates preserve the center of odd-width slots.
    x: (root.width - width) / 2
    y: (root.height - height) / 2
    // The icon draws here rather than in WidgetButton's own label, so it takes
    // the press scale here too.
    scale: root.pressScale
    width: root.canvasSize + root.labelExtent
    height: root.canvasSize

    Text {
      id: label
      visible: root.labelText !== ""
      textFormat: Text.PlainText
      text: root.labelText
      font.family: root.labelFamily
      font.pixelSize: root.fontSize
      color: root.active && root.useActiveColor ? root.activeColor : root.foreground
      x: root.labelInset
      // The figures center on the icon, measured as OpticalGlyph measures.
      y: parent.height / 2 - (baselineOffset + (figureMetrics.tightBoundingRect.y + figureMetrics.tightBoundingRect.height / 2) / 100)
      renderType: Text.NativeRendering
      opacity: root.arrival ? root.arrival.presence : 1
    }

    TextMetrics {
      id: figureMetrics
      font.family: label.font.family
      font.pixelSize: label.font.pixelSize * 100
      text: "0"
    }

    Item {
      id: opticalCanvas
      x: root.labelExtent
      width: root.canvasSize
      height: root.canvasSize
      // One that turns back early has no time to become a point.
      opacity: root.arrival ? root.arrival.fade : 1
      transform: Rotation {
        origin { x: root.canvasSize / 2; y: root.swing !== 0 ? 0 : root.canvasSize / 2 }
        angle: root.turn * (root.journey - 1)
          + (root.journey < 1 ? root.swing * Math.sin(root.journey * Math.PI * 4) * (1 - root.journey) : 0)
      }

      OpticalGlyph {
        id: glyph
        anchors.fill: parent
        visible: root.iconComponent === null
        text: root.text
        fontFamily: root.fontFamily
        fontSize: root.fontSize
        paintedSize: root.visualIconSize
        color: root.active && root.useActiveColor ? root.activeColor : root.foreground
        rotation: root.textRotation
        opacity: melt.active || !root.here ? 0 : 1
        debugBounds: root.debugOpticalBounds
      }

      MeltingGlyph {
        id: melt
        color: glyph.color
        rotation: root.textRotation
        place: !glyph.visible ? null : !root.here ? { text: "", family: glyph.fontFamily } : { text: glyph.text, family: glyph.fontFamily, size: glyph.renderedFontSize, scale: glyph.paintedScale, x: glyph.originX, baseline: glyph.baselineY, native: false }
      }

      BarIconContent {
        id: customIcon
        anchors.fill: parent
        visible: root.iconComponent !== null
        sourceComponent: root.iconComponent
        sourceSize: root.opticalSize
      }

      Rectangle {
        visible: root.debugOpticalBounds && root.iconComponent !== null
        anchors.fill: parent
        color: "transparent"
        border.width: 1
        border.color: "#4488ff"
      }
    }
  }

  Rectangle {
    visible: root.debugOpticalBounds
    anchors.fill: parent
    color: "transparent"
    border.width: 1
    border.color: "#ff4455"
  }
}
