pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Ui
import qs.Commons
import "../components"
import "../ControlCenterModel.js" as Model

Flickable {
  id: page
  required property var root
  required property var theme

  property bool editingScale: false
  property string scaleDraft: ""

  readonly property var activeMon: root.selectedMonitorSegment
  readonly property var activeHdr: activeMon && root.monitorHdrMap && root.monitorHdrMap[activeMon.name]
    ? root.monitorHdrMap[activeMon.name]
    : ({ capable: false, enabled: false })
  readonly property int curTextPx: Style.font.baseSize
  readonly property var textLockstep: Model.textSizeLockstepInfo(textSlider.dragging ? textSlider.liveValue : curTextPx)

  readonly property bool matchesRecommendedScale: !!(activeMon && activeMon.recommendedScale && activeMon.scale === activeMon.recommendedScale)
  readonly property bool matchesRecommendedText: !!(activeMon && curTextPx === activeMon.recommendedTextPx)
  readonly property bool isOptimal: matchesRecommendedScale && matchesRecommendedText

  readonly property var resolutionItems: {
    var m = activeMon
    if (!m || !m.resolutions || m.resolutions.length === 0) return []
    var out = []
    for (let i = 0; i < m.resolutions.length; i++) {
      const res = String(m.resolutions[i])
      out.push({ label: Model.resolutionLabel(res), value: res })
    }
    return out
  }
  readonly property var refreshItems: {
    var m = activeMon
    if (!m || !m.refreshes || m.refreshes.length === 0) return []
    var out = []
    for (let i = 0; i < m.refreshes.length; i++) {
      out.push({
        label: String(m.refreshes[i].label),
        value: String(m.refreshes[i].rate),
        whole: Number(m.refreshes[i].whole)
      })
    }
    return out
  }
  readonly property int activeRefreshIndex: {
    var m = activeMon
    if (!m || refreshItems.length === 0) return -1
    var cur = Math.round(Number(m.refreshRate || 0))
    var best = -1
    var bestDiff = 999
    for (let i = 0; i < refreshItems.length; i++) {
      const d = Math.abs(refreshItems[i].whole - cur)
      if (d < bestDiff) { bestDiff = d; best = i }
    }
    return bestDiff <= 2 ? best : -1
  }
  readonly property var scaleTiles: {
    var m = activeMon
    var list = m && m.scales && m.scales.length > 0 ? m.scales : ["1", "1.25", "1.5", "1.6", "2"]
    var w = m ? m.width : 3840
    var h = m ? m.height : 2160
    var t = m ? m.transform : 0
    var rec = m ? String(m.recommendedScale || "") : ""
    var out = []
    for (let i = 0; i < list.length; i++) {
      const sv = String(list[i])
      const lr = Model.logicalResolution(w, h, sv, t)
      out.push({
        value: sv,
        label: sv + "×",
        logicalShort: lr.h + "p",
        logicalFull: lr.label,
        recommended: rec !== "" && sv === rec
      })
    }
    return out
  }
  readonly property var textQuickStops: {
    var rec = activeMon ? Number(activeMon.recommendedTextPx || 12) : 12
    var base = [10, 12, 13, 14, 16]
    if (base.indexOf(rec) < 0) base.push(rec)
    base.sort(function(a, b) { return a - b })
    return base
  }
  readonly property var rotationItems: [
    { label: "0°", value: "0" },
    { label: "90°", value: "90" },
    { label: "180°", value: "180" },
    { label: "270°", value: "270" }
  ]
  readonly property var monitorPickerItems: {
    var segs = root.monitorSegments || []
    var out = []
    for (let i = 0; i < segs.length; i++) {
      out.push({
        label: segs[i].title,
        value: segs[i].name,
        icon: segs[i].builtIn ? "󰌢" : "󰍹"
      })
    }
    return out
  }

  function submitCustomScale(raw) {
    page.editingScale = false
    var s = parseFloat(String(raw || "").replace(/[^0-9.]/g, ""))
    if (!isFinite(s)) return
    // Allow users typing either "150" (percent) or "1.5" (multiplier)
    if (s >= 100 && s <= 400) s = s / 100.0
    s = Math.max(1.0, Math.min(4.0, s))
    var m = page.activeMon
    var clean = m ? (Model.cleanScale(s, m.width, m.height) || String(s)) : String(s)
    root.setDisplayScale(clean, m ? m.name : "")
  }

  function stepScale(delta) {
    var m = page.activeMon
    var cur = m ? m.scale : root.monitorScale
    var next = Model.stepCleanScale(m ? m.cleanScales : [], cur, delta)
    if (next && next !== cur) root.setDisplayScale(next, m ? m.name : "")
  }

  function applyRecommended() {
    var m = page.activeMon
    if (!m) return
    if (m.recommendedScale && m.scale !== m.recommendedScale) {
      root.setDisplayScale(m.recommendedScale, m.name)
    }
    if (m.recommendedTextPx && page.curTextPx !== m.recommendedTextPx) {
      root.setTextSizePx(m.recommendedTextPx)
    }
  }

  width: parent ? parent.width : Style.space(356)
  implicitHeight: Math.min(col.implicitHeight, root.pageRoom)
  contentWidth: width
  contentHeight: col.implicitHeight
  clip: true
  interactive: !dispBrightSlider.dragging && !textSlider.dragging && !nlSlider.dragging
  boundsBehavior: Flickable.StopAtBounds
  ScrollBar.vertical: PanelScrollBar { parent: page.parent; x: page.width + Style.space(2); height: page.height }
  TouchpadScroll { flickable: page }

  Column {
    id: col
    width: parent.width
    spacing: Style.space(10)

    // --- 1. Smart Monitor Hero + Ergonomic Recommendation Card ---
    BentoCard {
      visible: page.activeMon !== null
      theme: page.theme
      width: parent.width
      implicitHeight: heroCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: heroCol
        width: parent.width
        spacing: Style.space(8)

        RowLayout {
          width: parent.width
          spacing: Style.space(10)

          IconBadge {
            theme: page.theme
            size: Style.space(34)
            iconText: page.activeMon && page.activeMon.builtIn ? "󰌢" : "󰍹"
            active: true
            interactive: false
            Layout.alignment: Qt.AlignVCenter
          }

          Column {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            RowLayout {
              width: parent.width
              spacing: Style.space(6)

              Text {
                textFormat: Text.PlainText
                text: page.activeMon ? page.activeMon.title : I18n.t("hob.display.screen")
                color: page.theme.fg
                font.family: page.theme.uiFontFamily
                font.pixelSize: Style.font.body
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
              }

              Text {
                visible: !!(page.activeMon && page.activeMon.hasEdid)
                textFormat: Text.PlainText
                text: page.activeMon && page.activeMon.hasEdid
                  ? (page.activeMon.diagonal + "\" · " + page.activeMon.nativePpi + " PPI")
                  : ""
                color: page.theme.accent
                font.family: page.theme.fontFamily
                font.pixelSize: Style.font.caption - 1
                font.weight: Font.DemiBold
              }
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: page.activeMon
                ? (page.activeMon.name + " · " + page.activeMon.currentRes + " @ " + page.activeMon.refreshWhole + " Hz")
                : ""
              color: page.theme.dimFg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.caption - 1
              elide: Text.ElideRight
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: page.activeMon
                ? (I18n.t("hob.display.looksLike").arg(page.activeMon.logicalLabel)
                  + (page.activeMon.effectivePpi > 0 ? (" · " + page.activeMon.effectivePpi + " eff. PPI") : ""))
                : ""
              color: page.theme.subtleFg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.caption - 1
              elide: Text.ElideRight
            }
          }
        }

        Rectangle {
          width: parent.width
          height: 1
          color: page.theme.cardBorder
        }

        // Smart Ergonomic Recommendation Strip
        RowLayout {
          width: parent.width
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: page.isOptimal ? "󰄬" : "󰌵"
            color: page.isOptimal ? page.theme.secondaryAccent : page.theme.accent
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.body
            Layout.alignment: Qt.AlignVCenter
          }

          Text {
            textFormat: Text.PlainText
            text: !page.activeMon ? "" : (
              page.isOptimal
                ? I18n.t("hob.display.optimal").arg(page.activeMon.recommendedScale + "×").arg(page.activeMon.recommendedTextPx)
                : I18n.t("hob.display.recommended").arg(page.activeMon.recommendedScale + "× (" + page.activeMon.recommendedLogical + ")").arg(page.activeMon.recommendedTextPx)
            )
            color: page.isOptimal ? page.theme.dimFg : page.theme.fg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption
            font.weight: page.isOptimal ? Font.Normal : Font.Medium
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
          }

          PillButton {
            visible: !page.isOptimal && page.activeMon !== null
            theme: page.theme
            text: I18n.t("hob.display.apply")
            active: true
            Layout.alignment: Qt.AlignVCenter
            onClicked: page.applyRecommended()
          }
        }

        SegmentedPills {
          visible: page.monitorPickerItems.length > 1
          theme: page.theme
          width: parent.width
          items: page.monitorPickerItems
          currentValue: page.activeMon ? page.activeMon.name : ""
          onSelected: function(idx, val) { page.root.selectedMonitorName = String(val) }
        }
      }
    }

    // --- 2. Brightness Slider Card ---
    BentoCard {
      visible: page.activeMon ? page.activeMon.brightnessAvailable : page.root.brightnessAvailable
      theme: page.theme
      width: parent.width
      implicitHeight: brCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: brCol
        width: parent.width
        spacing: Style.space(8)

        Text {
          textFormat: Text.PlainText
          text: I18n.t("hob.display.brightness").arg(Math.round(dispBrightSlider.dragging ? dispBrightSlider.liveValue : page.root.activeMonitorBrightness))
          color: page.theme.dimFg
          font.family: page.theme.uiFontFamily
          font.pixelSize: Style.font.caption
          font.weight: Font.Bold
          font.letterSpacing: 0.8
        }

        Row {
          width: parent.width
          spacing: Style.space(10)

          IconBadge {
            id: brBadge
            theme: page.theme
            anchors.verticalCenter: parent.verticalCenter
            size: Style.space(28)
            iconText: "󰃟"
            active: page.root.activeMonitorBrightness >= 50
            onClicked: page.root.setBrightness(page.root.activeMonitorBrightness >= 75 ? 35 : 100, page.activeMon ? page.activeMon.name : "")
          }

          ControlSlider {
            id: dispBrightSlider
            bar: page.root.bar
            width: parent.width - brBadge.width - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            minimum: 1
            maximum: 100
            step: 5
            integer: true
            value: page.root.activeMonitorBrightness
            onMoved: function(v) { page.root.setBrightness(v, page.activeMon ? page.activeMon.name : "") }
          }
        }
      }
    }

    // --- 3. Smart Display Scale Card (macOS "Looks like" + Custom Clean-Grid Stepper) ---
    BentoCard {
      theme: page.theme
      width: parent.width
      implicitHeight: scaleCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: scaleCol
        width: parent.width
        spacing: Style.space(8)

        RowLayout {
          width: parent.width
          spacing: Style.space(6)

          Text {
            textFormat: Text.PlainText
            text: I18n.t("hob.display.scale").arg(page.activeMon ? page.activeMon.scale : page.root.monitorScale)
            color: page.theme.dimFg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption
            font.weight: Font.Bold
            font.letterSpacing: 0.8
            Layout.fillWidth: true
          }

          Text {
            visible: page.activeMon !== null
            textFormat: Text.PlainText
            text: page.activeMon ? I18n.t("hob.display.looksLike").arg(page.activeMon.logicalLabel) : ""
            color: page.theme.dimFg
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.caption - 1
          }
        }

        // 2-Line "Looks like" Scale Preset Tiles
        Row {
          id: scaleTilesRow
          width: parent.width
          spacing: Style.space(5)
          readonly property int count: Math.max(1, page.scaleTiles.length)
          readonly property real tileW: Math.floor((width - spacing * (count - 1)) / count)

          Repeater {
            model: page.scaleTiles
            delegate: Rectangle {
              id: scaleChoice
              required property var modelData
              readonly property bool isCurrent: page.activeMon
                ? (page.activeMon.scale === modelData.value)
                : (page.root.monitorScale === modelData.value)

              width: scaleTilesRow.tileW
              height: Style.space(40)
              radius: Math.min(page.theme.radius, Style.space(4))
              color: isCurrent
                ? page.theme.badgeOnFill
                : (stMouse.containsMouse ? page.theme.cardHoverFill : Qt.rgba(page.theme.fg.r, page.theme.fg.g, page.theme.fg.b, 0.06))
              border.width: isCurrent ? 0 : 1
              border.color: stMouse.containsMouse && !isCurrent
                ? page.theme.cardHoverBorder
                : (modelData.recommended && !isCurrent ? Qt.rgba(page.theme.accent.r, page.theme.accent.g, page.theme.accent.b, 0.45) : page.theme.cardBorder)

              Behavior on color { ColorAnimation { duration: Style.duration(110) } }

              // Subtle recommended indicator dot in top-right corner
              Rectangle {
                visible: scaleChoice.modelData.recommended
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: Style.space(4)
                width: Style.space(4)
                height: Style.space(4)
                radius: 2
                color: scaleChoice.isCurrent ? page.theme.badgeOnText : page.theme.accent
              }

              Column {
                anchors.centerIn: parent
                spacing: 1

                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  textFormat: Text.PlainText
                  text: scaleChoice.modelData.label
                  color: scaleChoice.isCurrent ? page.theme.badgeOnText : page.theme.fg
                  font.family: page.theme.fontFamily
                  font.pixelSize: Style.font.caption
                  font.weight: scaleChoice.isCurrent ? Font.Bold : Font.DemiBold
                }

                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  textFormat: Text.PlainText
                  text: scaleChoice.modelData.logicalShort
                  color: scaleChoice.isCurrent ? Qt.rgba(page.theme.badgeOnText.r, page.theme.badgeOnText.g, page.theme.badgeOnText.b, 0.78) : page.theme.subtleFg
                  font.family: page.theme.fontFamily
                  font.pixelSize: Style.font.caption - 2
                }
              }

              MouseArea {
                id: stMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.root.setDisplayScale(scaleChoice.modelData.value, page.activeMon ? page.activeMon.name : "")
              }
            }
          }
        }

        // Fine Custom Scale Stepper + Editable Input (every Hyprland clean 120-grid step)
        RowLayout {
          width: parent.width
          spacing: Style.space(6)

          Rectangle {
            Layout.preferredWidth: Style.space(28)
            Layout.preferredHeight: Style.space(26)
            radius: Math.min(page.theme.radius, Style.space(4))
            color: scaleDecMouse.containsMouse ? page.theme.cardHoverFill : Qt.rgba(page.theme.fg.r, page.theme.fg.g, page.theme.fg.b, 0.06)
            border.width: 1
            border.color: scaleDecMouse.containsMouse ? page.theme.cardHoverBorder : page.theme.cardBorder

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "−"
              color: page.theme.fg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.body
              font.weight: Font.Bold
            }
            MouseArea {
              id: scaleDecMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: page.stepScale(-1)
            }
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Style.space(26)
            radius: Math.min(page.theme.radius, Style.space(4))
            color: page.editingScale ? Qt.rgba(0, 0, 0, 0.28) : Qt.rgba(page.theme.fg.r, page.theme.fg.g, page.theme.fg.b, 0.04)
            border.width: 1
            border.color: page.editingScale ? page.theme.accent : (scaleEditMouse.containsMouse ? page.theme.cardHoverBorder : page.theme.cardBorder)

            Text {
              visible: !page.editingScale
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: {
                var s = Number(page.activeMon ? page.activeMon.scale : page.root.monitorScale) || 1
                return I18n.t("hob.display.customScale").arg(s + "×").arg(Math.round(s * 100))
              }
              color: page.theme.dimFg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.caption - 1
            }

            MouseArea {
              id: scaleEditMouse
              visible: !page.editingScale
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.IBeamCursor
              onClicked: {
                page.scaleDraft = String(page.activeMon ? page.activeMon.scale : page.root.monitorScale)
                page.editingScale = true
                customScaleInput.forceActiveFocus()
                customScaleInput.selectAll()
              }
            }

            TextInput {
              id: customScaleInput
              visible: page.editingScale
              anchors.fill: parent
              anchors.leftMargin: Style.space(8)
              anchors.rightMargin: Style.space(8)
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              text: page.scaleDraft
              color: page.theme.fg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.caption
              selectByMouse: true
              onAccepted: page.submitCustomScale(text)
              Keys.onEscapePressed: page.editingScale = false
              onActiveFocusChanged: if (!activeFocus && page.editingScale) page.editingScale = false
            }
          }

          Rectangle {
            Layout.preferredWidth: Style.space(28)
            Layout.preferredHeight: Style.space(26)
            radius: Math.min(page.theme.radius, Style.space(4))
            color: scaleIncMouse.containsMouse ? page.theme.cardHoverFill : Qt.rgba(page.theme.fg.r, page.theme.fg.g, page.theme.fg.b, 0.06)
            border.width: 1
            border.color: scaleIncMouse.containsMouse ? page.theme.cardHoverBorder : page.theme.cardBorder

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "+"
              color: page.theme.fg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.body
              font.weight: Font.Bold
            }
            MouseArea {
              id: scaleIncMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: page.stepScale(1)
            }
          }
        }
      }
    }

    // --- 4. Smart Interface Text Size Card (Full 9-20 px Precision Stepper + Slider) ---
    BentoCard {
      theme: page.theme
      width: parent.width
      implicitHeight: fontCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: fontCol
        width: parent.width
        spacing: Style.space(8)

        RowLayout {
          width: parent.width
          spacing: Style.space(6)

          Text {
            textFormat: Text.PlainText
            text: I18n.t("hob.display.font").arg(page.textLockstep.px)
            color: page.theme.dimFg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption
            font.weight: Font.Bold
            font.letterSpacing: 0.8
            Layout.fillWidth: true
          }

          Text {
            textFormat: Text.PlainText
            text: page.textLockstep.termPt + "pt term · " + page.textLockstep.gtkFactor + "× GTK"
            color: page.theme.subtleFg
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.caption - 1
          }
        }

        // Precision 9..20 px Stepper + Slider
        RowLayout {
          width: parent.width
          spacing: Style.space(8)

          Rectangle {
            Layout.preferredWidth: Style.space(26)
            Layout.preferredHeight: Style.space(26)
            radius: Math.min(page.theme.radius, Style.space(4))
            color: txtDecMouse.containsMouse ? page.theme.cardHoverFill : Qt.rgba(page.theme.fg.r, page.theme.fg.g, page.theme.fg.b, 0.06)
            border.width: 1
            border.color: txtDecMouse.containsMouse ? page.theme.cardHoverBorder : page.theme.cardBorder
            opacity: page.curTextPx > 9 ? 1.0 : 0.4

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "−"
              color: page.theme.fg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.body
              font.weight: Font.Bold
            }
            MouseArea {
              id: txtDecMouse
              anchors.fill: parent
              hoverEnabled: true
              enabled: page.curTextPx > 9
              cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: page.root.setTextSizePx(Math.max(9, page.curTextPx - 1))
            }
          }

          ControlSlider {
            id: textSlider
            bar: page.root.bar
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            minimum: 9
            maximum: 20
            step: 1
            integer: true
            value: page.curTextPx
            onMoved: function(v) { page.root.setTextSizePx(Math.round(v)) }
          }

          Rectangle {
            Layout.preferredWidth: Style.space(26)
            Layout.preferredHeight: Style.space(26)
            radius: Math.min(page.theme.radius, Style.space(4))
            color: txtIncMouse.containsMouse ? page.theme.cardHoverFill : Qt.rgba(page.theme.fg.r, page.theme.fg.g, page.theme.fg.b, 0.06)
            border.width: 1
            border.color: txtIncMouse.containsMouse ? page.theme.cardHoverBorder : page.theme.cardBorder
            opacity: page.curTextPx < 20 ? 1.0 : 0.4

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "+"
              color: page.theme.fg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.body
              font.weight: Font.Bold
            }
            MouseArea {
              id: txtIncMouse
              anchors.fill: parent
              hoverEnabled: true
              enabled: page.curTextPx < 20
              cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: page.root.setTextSizePx(Math.min(20, page.curTextPx + 1))
            }
          }
        }

        // Quick-jump stops with recommended indicator
        Row {
          id: txtStopsRow
          width: parent.width
          spacing: Style.space(5)
          readonly property int count: Math.max(1, page.textQuickStops.length)
          readonly property real pillW: Math.floor((width - spacing * (count - 1)) / count)

          Repeater {
            model: page.textQuickStops
            delegate: Rectangle {
              id: sizeChoice
              required property int modelData
              readonly property bool isCurrent: page.curTextPx === modelData
              readonly property bool isRec: !!(page.activeMon && page.activeMon.recommendedTextPx === modelData)

              width: txtStopsRow.pillW
              height: Style.space(26)
              radius: Math.min(page.theme.radius, Style.space(4))
              color: isCurrent
                ? page.theme.badgeOnFill
                : (tsMouse.containsMouse ? page.theme.cardHoverFill : Qt.rgba(page.theme.fg.r, page.theme.fg.g, page.theme.fg.b, 0.06))
              border.width: isCurrent ? 0 : 1
              border.color: tsMouse.containsMouse && !isCurrent
                ? page.theme.cardHoverBorder
                : (isRec && !isCurrent ? Qt.rgba(page.theme.accent.r, page.theme.accent.g, page.theme.accent.b, 0.45) : page.theme.cardBorder)

              Behavior on color { ColorAnimation { duration: Style.duration(110) } }

              Rectangle {
                visible: sizeChoice.isRec
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: Style.space(3)
                width: Style.space(4)
                height: Style.space(4)
                radius: 2
                color: sizeChoice.isCurrent ? page.theme.badgeOnText : page.theme.accent
              }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: sizeChoice.modelData + " px"
                color: sizeChoice.isCurrent ? page.theme.badgeOnText : page.theme.fg
                font.family: page.theme.fontFamily
                font.pixelSize: Style.font.caption - 1
                font.weight: sizeChoice.isCurrent ? Font.Bold : Font.Medium
              }

              MouseArea {
                id: tsMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.root.setTextSizePx(sizeChoice.modelData)
              }
            }
          }
        }
      }
    }

    // --- 5. Resolution & Refresh Rate Card ---
    BentoCard {
      visible: page.resolutionItems.length > 1 || page.refreshItems.length > 1
      theme: page.theme
      width: parent.width
      implicitHeight: modeCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: modeCol
        width: parent.width
        spacing: Style.space(8)

        Column {
          visible: page.resolutionItems.length > 1
          width: parent.width
          spacing: Style.space(6)

          Text {
            textFormat: Text.PlainText
            text: I18n.t("hob.display.resolution").arg(page.activeMon ? page.activeMon.currentRes : "")
            color: page.theme.dimFg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption
            font.weight: Font.Bold
            font.letterSpacing: 0.8
          }

          SegmentedPills {
            theme: page.theme
            width: parent.width
            monospace: true
            itemHeight: Style.space(28)
            items: page.resolutionItems
            currentValue: page.activeMon ? page.activeMon.currentRes : ""
            onSelected: function(idx, val) {
              if (page.activeMon) page.root.setMonitorResolution(page.activeMon.name, String(val))
            }
          }
        }

        Rectangle {
          visible: page.resolutionItems.length > 1 && page.refreshItems.length > 1
          width: parent.width
          height: 1
          color: page.theme.cardBorder
        }

        Column {
          visible: page.refreshItems.length > 1
          width: parent.width
          spacing: Style.space(6)

          Text {
            textFormat: Text.PlainText
            text: I18n.t("hob.display.refreshRate").arg(page.activeMon ? page.activeMon.refreshWhole : 60)
            color: page.theme.dimFg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption
            font.weight: Font.Bold
            font.letterSpacing: 0.8
          }

          SegmentedPills {
            theme: page.theme
            width: parent.width
            monospace: true
            itemHeight: Style.space(28)
            items: page.refreshItems
            currentIndex: page.activeRefreshIndex
            onSelected: function(idx, val) {
              if (page.activeMon) page.root.setMonitorResolution(page.activeMon.name, page.activeMon.currentRes + "@" + String(val))
            }
          }
        }

        Rectangle {
          visible: !!page.activeHdr.capable
          width: parent.width
          height: 1
          color: page.theme.cardBorder
        }

        // HDR 10-bit Row (opens HDR & Color configuration sub-page)
        Item {
          visible: !!page.activeHdr.capable
          width: parent.width
          implicitHeight: hdrTextCol.implicitHeight + Style.space(4)

          Rectangle {
            anchors.fill: parent
            anchors.margins: -Style.space(4)
            radius: Math.min(page.theme.radius, Style.space(4))
            color: hdrNavMouse.containsMouse ? page.theme.cardHoverFill : "transparent"
            Behavior on color { ColorAnimation { duration: Style.duration(110) } }
          }

          RowLayout {
            id: hdrTextRow
            anchors.fill: parent
            spacing: Style.space(6)

            Column {
              id: hdrTextCol
              Layout.fillWidth: true
              Layout.alignment: Qt.AlignVCenter
              spacing: 1

              Text {
                textFormat: Text.PlainText
                text: I18n.t("hob.display.hdr")
                color: page.theme.fg
                font.family: page.theme.uiFontFamily
                font.pixelSize: Style.font.bodySmall
                font.weight: Font.Medium
              }

              Text {
                textFormat: Text.PlainText
                text: page.activeHdr.enabled
                  ? I18n.t("hob.display.hdrOn").arg(page.activeHdr.cm === "hdr" ? "HDR" : "EDID").arg(Math.round(Number(page.activeHdr.sdrMaxLuminance || 220)))
                  : (page.root.hdrAutoMode > 0 ? I18n.t("hob.display.hdrAuto") : I18n.t("hob.display.hdrOff"))
                color: (page.activeHdr.enabled || page.root.hdrAutoMode > 0) ? page.theme.accent : page.theme.dimFg
                font.family: page.theme.fontFamily
                font.pixelSize: Style.font.caption - 1
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "󰅂"
              color: hdrNavMouse.containsMouse ? page.theme.fg : page.theme.subtleFg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.bodySmall
              Layout.alignment: Qt.AlignVCenter
            }
          }

          MouseArea {
            id: hdrNavMouse
            anchors.fill: parent
            anchors.margins: -Style.space(4)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: page.root.navigateTo("display-hdr")
          }
        }
      }
    }

    // --- 5b. Night Light Warmth Card ---
    BentoCard {
      theme: page.theme
      width: parent.width
      implicitHeight: nlCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: nlCol
        width: parent.width
        spacing: Style.space(8)

        RowLayout {
          width: parent.width
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: page.root.nightlightEnabled
              ? I18n.t("hob.display.nightLightOn").arg(Math.round(nlSlider.dragging ? nlSlider.liveValue : page.root.nightlightTemp))
              : I18n.t("hob.display.nightLightOff")
            color: page.theme.dimFg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption
            font.weight: Font.Bold
            font.letterSpacing: 0.8
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
          }

          ToggleSwitch {
            checked: page.root.nightlightEnabled
            foreground: page.theme.fg
            Layout.alignment: Qt.AlignVCenter
            onToggled: page.root.toggleNightlight()
          }
        }

        ControlSlider {
          id: nlSlider
          bar: page.root.bar
          width: parent.width
          minimum: 2500
          maximum: 5500
          step: 100
          integer: true
          value: Math.max(2500, Math.min(5500, page.root.nightlightEnabled ? page.root.nightlightTemp : 4000))
          onReleased: function(v) { page.root.setNightlightTemp(Math.round(v / 100) * 100) }
        }

        SegmentedPills {
          theme: page.theme
          width: parent.width
          monospace: true
          itemHeight: Style.space(26)
          items: [
            { label: "2800K", value: "2800" },
            { label: "3500K", value: "3500" },
            { label: "4000K", value: "4000" },
            { label: "5000K", value: "5000" }
          ]
          currentValue: page.root.nightlightEnabled ? String(Math.round(page.root.nightlightTemp / 100) * 100) : ""
          onSelected: function(idx, val) { page.root.setNightlightTemp(Number(val)) }
        }
      }
    }

    // --- 6. Rotation Card ---
    BentoCard {
      visible: page.activeMon !== null
      theme: page.theme
      width: parent.width
      implicitHeight: rotCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: rotCol
        width: parent.width
        spacing: Style.space(8)

        Text {
          textFormat: Text.PlainText
          text: I18n.t("hob.display.rotation").arg(page.activeMon ? page.activeMon.rotation : 0)
          color: page.theme.dimFg
          font.family: page.theme.uiFontFamily
          font.pixelSize: Style.font.caption
          font.weight: Font.Bold
          font.letterSpacing: 0.8
        }

        SegmentedPills {
          theme: page.theme
          width: parent.width
          monospace: true
          itemHeight: Style.space(28)
          items: page.rotationItems
          currentValue: page.activeMon ? String(page.activeMon.rotation) : "0"
          onSelected: function(idx, val) {
            if (page.activeMon) page.root.setMonitorRotation(page.activeMon.name, String(val))
          }
        }
      }
    }
  }
}
