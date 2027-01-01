pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import qs.Ui
import qs.Commons
import "../components"

Flickable {
  id: page
  required property var root
  required property var theme

  readonly property int totalCount: root.btConnected.length + root.btPaired.length + root.btDiscovered.length
  property var expandedAddrs: ({})
  property string copiedAddr: ""

  function isExpanded(addr) {
    var k = String(addr || "").toUpperCase()
    if (Object.prototype.hasOwnProperty.call(expandedAddrs, k)) return !!expandedAddrs[k]
    return root.btConnected.length === 1
  }

  function toggleExpanded(addr) {
    var k = String(addr || "").toUpperCase()
    var next = Object.assign({}, expandedAddrs)
    next[k] = !isExpanded(k)
    expandedAddrs = next
  }

  function detailFor(addr) {
    var k = String(addr || "").toUpperCase()
    return root.btDetails && root.btDetails[k] ? root.btDetails[k] : null
  }

  Timer {
    id: copyToastTimer
    interval: 1600
    repeat: false
    onTriggered: page.copiedAddr = ""
  }

  width: parent ? parent.width : Style.space(356)
  implicitHeight: Math.min(col.implicitHeight, root.pageRoom)
  contentWidth: width
  contentHeight: col.implicitHeight
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  ScrollBar.vertical: PanelScrollBar { parent: page.parent; x: page.width + Style.space(2); height: page.height }
  TouchpadScroll { flickable: page }

  Column {
    id: col
    width: parent.width
    spacing: Style.space(8)

    // Top Scan Bar with clean animated spinner (replaces heavy solid-fill badge)
    Item {
      width: parent.width
      height: Style.space(26)

      Text {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: page.root.btEnabled
          ? (page.root.btConnected.length > 0 ? I18n.t("hob.bt.connected").arg(page.root.btConnected.length) : I18n.t("hob.bt.devices").arg(page.totalCount))
          : I18n.t("hob.bt.off")
        color: page.theme.dimFg
        font.family: page.theme.uiFontFamily
        font.pixelSize: Style.font.caption
        font.weight: Font.Bold
        font.letterSpacing: 0.8
        verticalAlignment: Text.AlignVCenter
      }

      Rectangle {
        id: scanBtn
        visible: page.root.btEnabled
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Style.space(24)
        width: scanRow.implicitWidth + Style.space(16)
        radius: Math.min(page.theme.radius, height / 2)
        color: scanMouse.containsMouse
          ? page.theme.cardHoverFill
          : (page.root.btDiscovering ? page.theme.cardFill : Qt.rgba(page.theme.fg.r, page.theme.fg.g, page.theme.fg.b, 0.06))
        border.width: 1
        border.color: page.root.btDiscovering
          ? Qt.rgba(page.theme.accent.r, page.theme.accent.g, page.theme.accent.b, 0.55)
          : (scanMouse.containsMouse ? page.theme.cardHoverBorder : page.theme.cardBorder)

        Behavior on color { ColorAnimation { duration: Style.duration(110) } }
        Behavior on border.color { ColorAnimation { duration: Style.duration(130) } }

        Row {
          id: scanRow
          anchors.centerIn: parent
          spacing: Style.space(6)

          // Crisp minimal rotating arc loader while scanning
          Item {
            visible: page.root.btDiscovering
            width: Style.space(12)
            height: width
            anchors.verticalCenter: parent.verticalCenter

            Shape {
              id: scanSpinner
              anchors.fill: parent
              antialiasing: true
              layer.enabled: true
              layer.samples: 4

              // Subtle full ring track
              ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(page.theme.fg.r, page.theme.fg.g, page.theme.fg.b, 0.18)
                strokeWidth: 1.6
                PathAngleArc {
                  centerX: scanSpinner.width / 2
                  centerY: scanSpinner.height / 2
                  radiusX: scanSpinner.width / 2 - 1.2
                  radiusY: scanSpinner.height / 2 - 1.2
                  startAngle: 0
                  sweepAngle: 360
                }
              }

              // Active spinning arc
              ShapePath {
                fillColor: "transparent"
                strokeColor: page.theme.accent
                strokeWidth: 1.8
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                  centerX: scanSpinner.width / 2
                  centerY: scanSpinner.height / 2
                  radiusX: scanSpinner.width / 2 - 1.2
                  radiusY: scanSpinner.height / 2 - 1.2
                  startAngle: -90
                  sweepAngle: 110
                }
              }

              RotationAnimator on rotation {
                from: 0
                to: 360
                duration: Style.duration(850)
                loops: Animation.Infinite
                running: page.root.btDiscovering && page.root.opened && page.root.currentPage === "bluetooth" && !Style.reduceMotion
              }
            }
          }

          Text {
            visible: !page.root.btDiscovering
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "󰂯"
            color: page.theme.dimFg
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.caption
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: busyDots.text
            color: page.root.btDiscovering ? page.theme.accent : page.theme.fg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption
            font.weight: Font.Medium

            BusyDots { id: busyDots; message: page.root.btDiscovering ? I18n.t("hob.bt.searching") : I18n.t("hob.bt.search") }
          }
        }

        MouseArea {
          id: scanMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: page.root.toggleBtScan()
        }
      }
    }

    Text {
      visible: page.root.btEnabled && page.totalCount === 0
      width: parent.width
      textFormat: Text.PlainText
      text: busyDots2.text
      color: page.theme.dimFg
      font.family: page.theme.uiFontFamily
      font.pixelSize: Style.font.caption

      BusyDots { id: busyDots2; message: page.root.btDiscovering ? I18n.t("hob.bt.searching") : I18n.t("hob.bt.empty") }
    }

    // --- 1. Connected Devices (rich telemetry, battery bar, codec/link, trust, forget) ---
    Repeater {
      model: page.root.btEnabled ? page.root.btConnected : []
      delegate: BentoCard {
        id: btCard
        required property var modelData
        readonly property var info: page.detailFor(modelData.address)
        readonly property string pendingTxt: page.root.btPending[modelData.address] ? String(page.root.btPending[modelData.address]) : ""
        readonly property int effectiveBattery: {
          if (modelData.batteryAvailable && Number(modelData.batteryPercent) >= 0) return Number(modelData.batteryPercent)
          if (info && info.battery !== undefined && Number(info.battery) >= 0) return Number(info.battery)
          return -1
        }
        readonly property bool hasBattery: effectiveBattery >= 0
        readonly property bool lowBatt: hasBattery && effectiveBattery <= 20
        readonly property bool expanded: page.isExpanded(modelData.address)
        readonly property string profileSummary: {
          if (!info) return ""
          if (info.profile && info.codec) return info.profile + " · " + info.codec
          if (info.profile) return String(info.profile)
          return ""
        }
        readonly property string typeSummary: {
          if (!info) return ""
          var parts = []
          if (info.deviceType) parts.push(info.deviceType)
          if (info.transport) parts.push(info.transport)
          return parts.join(" · ")
        }
        readonly property string statusSummary: {
          if (pendingTxt !== "") return pendingTxt
          var parts = [I18n.t("hob.common.connected")]
          if (hasBattery) parts.push(effectiveBattery + "%")
          else if (profileSummary !== "") parts.push(profileSummary)
          else if (info && info.transport) parts.push(info.transport)
          return parts.join(" · ")
        }

        theme: page.theme
        width: col.width
        implicitHeight: connCol.implicitHeight + Style.space(20)
        padding: Style.space(10)
        active: true

        Column {
          id: connCol
          width: parent.width
          spacing: Style.space(8)

          // Header row (click to expand/collapse details; Disconnect button disconnects)
          Item {
            width: parent.width
            implicitHeight: headerRow.implicitHeight
            height: implicitHeight

            RowLayout {
              id: headerRow
              width: parent.width
              spacing: Style.space(10)

              IconBadge {
                theme: page.theme
                size: Style.space(30)
                iconText: btCard.modelData.glyph
                active: true
                interactive: false
                Layout.alignment: Qt.AlignVCenter
              }

              Column {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                RowLayout {
                  width: parent.width
                  spacing: Style.space(4)

                  Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: btCard.modelData.name
                    color: page.theme.fg
                    font.family: page.theme.uiFontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.weight: Font.DemiBold
                    maximumLineCount: 1
                    elide: Text.ElideRight
                  }

                  Text {
                    textFormat: Text.PlainText
                    text: "󰅀"
                    color: page.theme.dimFg
                    font.family: page.theme.fontFamily
                    font.pixelSize: Style.font.caption
                    rotation: btCard.expanded ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
                  }
                }

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: btCard.statusSummary
                  color: btCard.lowBatt ? page.theme.urgent : page.theme.accent
                  font.family: page.theme.fontFamily
                  font.pixelSize: Style.font.caption - 1
                  maximumLineCount: 1
                  elide: Text.ElideRight
                }
              }

              PillButton {
                id: discBtn
                theme: page.theme
                text: I18n.t("hob.net.disconnect")
                Layout.alignment: Qt.AlignVCenter
                onClicked: page.root.toggleBtDevice(btCard.modelData)
              }
            }

            MouseArea {
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              anchors.left: parent.left
              anchors.right: headerRow.right
              anchors.rightMargin: discBtn.width + Style.space(10)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: page.toggleExpanded(btCard.modelData.address)
            }
          }

          // Live battery bar (when BlueZ or UPower reports battery)
          Rectangle {
            visible: btCard.hasBattery
            width: parent.width
            height: Style.space(4)
            radius: Math.min(page.theme.radius, 2)
            color: Qt.rgba(page.theme.fg.r, page.theme.fg.g, page.theme.fg.b, 0.12)
            clip: true

            Rectangle {
              height: parent.height
              width: Math.max(Style.space(3), parent.width * Math.max(0, Math.min(1, btCard.effectiveBattery / 100.0)))
              color: btCard.lowBatt ? page.theme.urgent : page.theme.accent
              Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
            }
          }

          // Expandable device info & quick controls
          Column {
            visible: btCard.expanded
            width: parent.width
            spacing: Style.space(7)

            Rectangle {
              width: parent.width
              height: 1
              color: page.theme.cardBorder
            }

            // 2-column metadata grid
            GridLayout {
              width: parent.width
              columns: 2
              columnSpacing: Style.space(10)
              rowSpacing: Style.space(6)

              // Type / Transport
              Column {
                Layout.fillWidth: true
                spacing: 1
                Text {
                  textFormat: Text.PlainText
                  text: "DEVICE"
                  color: page.theme.subtleFg
                  font.family: page.theme.uiFontFamily
                  font.pixelSize: Style.font.caption - 2
                  font.weight: Font.Bold
                  font.letterSpacing: 0.6
                }
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: btCard.typeSummary !== "" ? btCard.typeSummary : "Bluetooth"
                  color: page.theme.fg
                  font.family: page.theme.uiFontFamily
                  font.pixelSize: Style.font.caption
                  maximumLineCount: 1
                  elide: Text.ElideRight
                }
              }

              // Battery / Profile
              Column {
                Layout.fillWidth: true
                spacing: 1
                Text {
                  textFormat: Text.PlainText
                  text: "BATTERY"
                  color: page.theme.subtleFg
                  font.family: page.theme.uiFontFamily
                  font.pixelSize: Style.font.caption - 2
                  font.weight: Font.Bold
                  font.letterSpacing: 0.6
                }
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: btCard.hasBattery ? (btCard.effectiveBattery + "%") : "Not reported"
                  color: btCard.hasBattery ? (btCard.lowBatt ? page.theme.urgent : page.theme.fg) : page.theme.dimFg
                  font.family: page.theme.uiFontFamily
                  font.pixelSize: Style.font.caption
                  maximumLineCount: 1
                  elide: Text.ElideRight
                }
              }

              // Profile / Codec (or Signal if RSSI available)
              Column {
                Layout.fillWidth: true
                spacing: 1
                Text {
                  textFormat: Text.PlainText
                  text: btCard.info && btCard.info.codec ? "AUDIO CODEC" : "PROFILE"
                  color: page.theme.subtleFg
                  font.family: page.theme.uiFontFamily
                  font.pixelSize: Style.font.caption - 2
                  font.weight: Font.Bold
                  font.letterSpacing: 0.6
                }
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: btCard.profileSummary !== ""
                    ? btCard.profileSummary
                    : (btCard.info && btCard.info.rssi !== null && btCard.info.rssi !== undefined
                        ? (btCard.info.rssi + " dBm")
                        : "Standard")
                  color: page.theme.fg
                  font.family: page.theme.uiFontFamily
                  font.pixelSize: Style.font.caption
                  maximumLineCount: 1
                  elide: Text.ElideRight
                }
              }

              // MAC Address (click to copy)
              Column {
                Layout.fillWidth: true
                spacing: 1
                Text {
                  textFormat: Text.PlainText
                  text: page.copiedAddr === btCard.modelData.address ? "COPIED" : "ADDRESS"
                  color: page.copiedAddr === btCard.modelData.address ? page.theme.accent : page.theme.subtleFg
                  font.family: page.theme.uiFontFamily
                  font.pixelSize: Style.font.caption - 2
                  font.weight: Font.Bold
                  font.letterSpacing: 0.6
                }
                Item {
                  width: parent.width
                  height: addrText.implicitHeight
                  Text {
                    id: addrText
                    width: parent.width
                    textFormat: Text.PlainText
                    text: btCard.modelData.address
                    color: addrMouse.containsMouse ? page.theme.accent : page.theme.dimFg
                    font.family: page.theme.fontFamily
                    font.pixelSize: Style.font.caption - 1
                    maximumLineCount: 1
                    elide: Text.ElideRight
                  }
                  MouseArea {
                    id: addrMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      page.root.copyTextToClipboard(btCard.modelData.address)
                      page.copiedAddr = btCard.modelData.address
                      copyToastTimer.restart()
                    }
                  }
                }
              }
            }

            // Signal row when BOTH profile/codec AND live RSSI are present
            RowLayout {
              visible: btCard.profileSummary !== "" && btCard.info && btCard.info.rssi !== null && btCard.info.rssi !== undefined
              width: parent.width
              spacing: Style.space(6)
              Text {
                textFormat: Text.PlainText
                text: "SIGNAL"
                color: page.theme.subtleFg
                font.family: page.theme.uiFontFamily
                font.pixelSize: Style.font.caption - 2
                font.weight: Font.Bold
                font.letterSpacing: 0.6
              }
              Text {
                textFormat: Text.PlainText
                text: btCard.info && btCard.info.rssi !== null && btCard.info.rssi !== undefined ? (btCard.info.rssi + " dBm") : ""
                color: page.theme.dimFg
                font.family: page.theme.fontFamily
                font.pixelSize: Style.font.caption - 1
              }
              Item { Layout.fillWidth: true }
            }

            Rectangle {
              width: parent.width
              height: 1
              color: page.theme.cardBorder
            }

            // Inline actions: Auto-connect (Trusted) + Forget
            RowLayout {
              width: parent.width
              spacing: Style.space(8)

              Text {
                textFormat: Text.PlainText
                text: I18n.t("hob.bt.trusted")
                color: page.theme.dimFg
                font.family: page.theme.uiFontFamily
                font.pixelSize: Style.font.caption
                Layout.alignment: Qt.AlignVCenter
              }

              ToggleSwitch {
                checked: btCard.info ? !!btCard.info.trusted : true
                foreground: page.theme.fg
                Layout.alignment: Qt.AlignVCenter
                onToggled: page.root.setBtTrusted(btCard.modelData.address, !(btCard.info ? !!btCard.info.trusted : true))
              }

              Item { Layout.fillWidth: true }

              PillButton {
                theme: page.theme
                text: I18n.t("hob.bt.forget")
                Layout.alignment: Qt.AlignVCenter
                onClicked: page.root.forgetBtDevice(btCard.modelData)
              }
            }
          }
        }
      }
    }

    // --- 2. Paired Devices (click to Connect, hover × to Forget) ---
    SectionLabel {
      visible: page.root.btEnabled && page.root.btPaired.length > 0
      theme: page.theme
      text: I18n.t("hob.bt.pairedSection").arg(page.root.btPaired.length)
    }

    Repeater {
      model: page.root.btEnabled ? page.root.btPaired : []
      delegate: BentoCard {
        id: pairedCard
        required property var modelData
        readonly property string pendingTxt: page.root.btPending[modelData.address] ? String(page.root.btPending[modelData.address]) : ""

        theme: page.theme
        width: col.width
        height: Style.space(46)
        padding: Style.space(10)
        clickable: true
        onClicked: page.root.toggleBtDevice(modelData)

        RowLayout {
          anchors.fill: parent
          spacing: Style.space(10)

          Text {
            textFormat: Text.PlainText
            text: pairedCard.modelData.glyph
            color: page.theme.fg
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.title
            Layout.alignment: Qt.AlignVCenter
          }

          Column {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: pairedCard.modelData.name
              color: page.theme.fg
              font.family: page.theme.uiFontFamily
              font.pixelSize: Style.font.bodySmall
              maximumLineCount: 1
              elide: Text.ElideRight
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: busyDots3.text
              color: pairedCard.pendingTxt !== "" ? page.theme.accent : page.theme.dimFg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.caption - 1
              maximumLineCount: 1
              elide: Text.ElideRight

              BusyDots { id: busyDots3; message: pairedCard.pendingTxt !== "" ? pairedCard.pendingTxt : I18n.t("hob.bt.paired") }
            }
          }

          IconBadge {
            theme: page.theme
            size: Style.space(24)
            iconText: "󰅖"
            active: false
            Layout.alignment: Qt.AlignVCenter
            onClicked: page.root.forgetBtDevice(pairedCard.modelData)
          }
        }
      }
    }

    // --- 3. Nearby Discovered Devices ---
    SectionLabel {
      visible: page.root.btEnabled && page.root.btDiscovered.length > 0
      theme: page.theme
      text: I18n.t("hob.bt.nearbySection").arg(page.root.btDiscovered.length)
    }

    Repeater {
      model: page.root.btEnabled ? page.root.btDiscovered : []
      delegate: DeviceRow {
        required property var modelData
        theme: page.theme
        width: col.width
        iconText: modelData.glyph
        title: modelData.name
        active: false
        statusText: page.root.btPending[modelData.address] ? String(page.root.btPending[modelData.address]) : I18n.t("hob.bt.pair")
        onClicked: page.root.toggleBtDevice(modelData)
      }
    }
  }
}
