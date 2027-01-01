pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Ui
import qs.Commons
import "../components"

Flickable {
  id: page
  required property var root
  required property var theme

  property string copiedField: ""

  readonly property var info: root.netInfo || ({})
  readonly property bool isConnected: !!(info.ip || root.connectedWifiSsid || root.isEthernetActive)
  readonly property var netRate: root.sysMetrics && root.sysMetrics.net ? root.sysMetrics.net : ({ rxKbps: 0, txKbps: 0 })

  readonly property var knownRows: {
    var out = []
    var all = root.wifiRows || []
    for (let i = 0; i < all.length; i++) {
      if (all[i].connected || all[i].known) out.push(all[i])
    }
    return out
  }

  readonly property var otherRows: {
    var out = []
    var all = root.wifiRows || []
    for (let i = 0; i < all.length; i++) {
      if (!all[i].connected && !all[i].known) out.push(all[i])
    }
    return out
  }

  readonly property var bandItems: {
    var avail = root.netBandAvailable || []
    var out = []
    for (let i = 0; i < avail.length; i++) {
      const b = String(avail[i])
      out.push({ label: b + " GHz", value: b })
    }
    return out
  }

  readonly property string bandHeaderTitle: {
    var b = root.netBandPinned ? root.netBandSelected : root.netBandCurrent
    return b ? I18n.t("hob.net.band").arg(b + "GHZ") : "WI-FI BAND"
  }

  function formatRate(kbps) {
    var v = Number(kbps || 0)
    if (!isFinite(v) || v < 0) return "--"
    if (v >= 1024) return (v / 1024.0).toFixed(1) + " MB/s"
    if (v >= 1) return v.toFixed(1) + " KB/s"
    return Math.round(v * 1024) + " B/s"
  }

  function formatBytes(n) {
    var v = Number(n || 0)
    if (!isFinite(v) || v <= 0) return "--"
    var units = ["B", "KB", "MB", "GB", "TB"]
    var i = 0
    while (v >= 1024 && i < units.length - 1) { v /= 1024; i++ }
    return (i === 0 ? Math.round(v) : v.toFixed(1)) + " " + units[i]
  }

  function formatPing(val) {
    var n = Number(val)
    if (!isFinite(n) || n <= 0) return "--"
    return Math.round(n) + " ms"
  }

  function copyField(field, val) {
    if (!val) return
    root.copyNetText(val)
    copiedField = field
    copiedClearTimer.restart()
  }

  Timer {
    id: copiedClearTimer
    interval: 1400
    repeat: false
    onTriggered: page.copiedField = ""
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
    spacing: Style.space(10)

    // --- 1. Active Connection Hero + Live Telemetry Grid (Reynard native style) ---
    BentoCard {
      visible: page.isConnected
      theme: page.theme
      width: parent.width
      implicitHeight: heroCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: heroCol
        width: parent.width
        spacing: Style.space(10)

        // Hero Row: Connection Title + Meta + Speed Test action
        RowLayout {
          width: parent.width
          spacing: Style.space(8)

          IconBadge {
            theme: page.theme
            size: Style.space(32)
            iconText: page.root.wifiCardGlyph
            active: true
            interactive: false
            Layout.alignment: Qt.AlignVCenter
          }

          Column {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: String(page.info.ssid || page.root.connectedWifiSsid || (page.root.isEthernetActive ? "Ethernet" : I18n.t("hob.net.wiredTunnel")))
              color: page.theme.fg
              font.family: page.theme.uiFontFamily
              font.pixelSize: Style.font.bodySmall
              font.weight: Font.DemiBold
              elide: Text.ElideRight
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: {
                var parts = []
                if (page.info.bitrate) parts.push(String(page.info.bitrate).replace(/\s*MBit\/s/i, " Mbps"))
                if (page.root.netBandCurrent) parts.push(page.root.netBandCurrent + " GHz")
                if (page.info.signal_dbm) parts.push(String(page.info.signal_dbm) + " dBm")
                if (parts.length === 0 && page.info.iface) parts.push(String(page.info.iface))
                return parts.join(" · ")
              }
              color: page.theme.dimFg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.caption - 1
              elide: Text.ElideRight
            }
          }

          Row {
            spacing: Style.space(6)
            Layout.alignment: Qt.AlignVCenter

            IconBadge {
              id: qrBtn
              visible: page.root.wifiEnabled && (String(page.info.type || "") === "wifi" || page.root.connectedWifiSsid !== "")
              theme: page.theme
              size: Style.space(30)
              iconText: "󰐲"
              active: false
              onClicked: page.root.openWifiQr()
            }

            IconBadge {
              id: speedBtn
              theme: page.theme
              size: Style.space(30)
              iconText: "󰓅"
              active: false
              onClicked: page.root.openSpeedTest()
            }
          }
        }

        Rectangle {
          width: parent.width
          height: 1
          color: page.theme.cardBorder
        }

        // 2x4 Live Network Telemetry Grid (matches reynard.network)
        GridLayout {
          width: parent.width
          columns: 4
          columnSpacing: Style.space(10)
          rowSpacing: Style.space(5)

          // Row 1: Ping | Router
          Text { textFormat: Text.PlainText; text: I18n.t("hob.net.ping"); color: page.theme.dimFg; font.family: page.theme.uiFontFamily; font.pixelSize: Style.font.caption }
          Text {
            textFormat: Text.PlainText
            text: page.formatPing(page.info.internet_ping_ms)
            color: page.theme.fg
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
            Layout.fillWidth: true
          }
          Text { textFormat: Text.PlainText; text: I18n.t("hob.net.router"); color: page.theme.dimFg; font.family: page.theme.uiFontFamily; font.pixelSize: Style.font.caption }
          Text {
            textFormat: Text.PlainText
            text: page.formatPing(page.info.router_ping_ms)
            color: page.theme.fg
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
            Layout.fillWidth: true
          }

          // Row 2: Receiving | Sending
          Text { textFormat: Text.PlainText; text: I18n.t("hob.net.receiving"); color: page.theme.dimFg; font.family: page.theme.uiFontFamily; font.pixelSize: Style.font.caption }
          Text {
            textFormat: Text.PlainText
            text: page.formatRate(page.netRate.rxKbps)
            color: page.theme.accent
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
            Layout.fillWidth: true
          }
          Text { textFormat: Text.PlainText; text: I18n.t("hob.net.sending"); color: page.theme.dimFg; font.family: page.theme.uiFontFamily; font.pixelSize: Style.font.caption }
          Text {
            textFormat: Text.PlainText
            text: page.formatRate(page.netRate.txKbps)
            color: page.theme.secondaryAccent
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
            Layout.fillWidth: true
          }

          // Row 3: Downloaded | Uploaded
          Text { textFormat: Text.PlainText; text: I18n.t("hob.net.downloaded"); color: page.theme.dimFg; font.family: page.theme.uiFontFamily; font.pixelSize: Style.font.caption }
          Text {
            textFormat: Text.PlainText
            text: page.formatBytes(page.info.rx_bytes)
            color: page.theme.fg
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
            Layout.fillWidth: true
          }
          Text { textFormat: Text.PlainText; text: I18n.t("hob.net.uploaded"); color: page.theme.dimFg; font.family: page.theme.uiFontFamily; font.pixelSize: Style.font.caption }
          Text {
            textFormat: Text.PlainText
            text: page.formatBytes(page.info.tx_bytes)
            color: page.theme.fg
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
            Layout.fillWidth: true
          }

          // Row 4: IP Address (click to copy) | Gateway (click to copy)
          Text { textFormat: Text.PlainText; text: I18n.t("hob.net.ipAddress"); color: page.theme.dimFg; font.family: page.theme.uiFontFamily; font.pixelSize: Style.font.caption }
          Text {
            textFormat: Text.PlainText
            text: page.copiedField === "ip" ? I18n.t("hob.net.copied") : String(page.info.ip || "--")
            color: page.copiedField === "ip" ? page.theme.accent : (ipCopyMouse.containsMouse ? page.theme.accent : page.theme.fg)
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
            Layout.fillWidth: true
            MouseArea {
              id: ipCopyMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: page.info.ip ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: page.copyField("ip", page.info.ip)
            }
          }
          Text { textFormat: Text.PlainText; text: I18n.t("hob.net.gateway"); color: page.theme.dimFg; font.family: page.theme.uiFontFamily; font.pixelSize: Style.font.caption }
          Text {
            textFormat: Text.PlainText
            text: page.copiedField === "gw" ? I18n.t("hob.net.copied") : String(page.info.gateway || "--")
            color: page.copiedField === "gw" ? page.theme.accent : (gwCopyMouse.containsMouse ? page.theme.accent : page.theme.fg)
            font.family: page.theme.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
            Layout.fillWidth: true
            MouseArea {
              id: gwCopyMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: page.info.gateway ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: page.copyField("gw", page.info.gateway)
            }
          }
        }
      }
    }

    // --- 2. Wi-Fi Band Selector (matches reynard.network) ---
    BentoCard {
      visible: page.root.canSelectNetBand
      theme: page.theme
      width: parent.width
      implicitHeight: bandCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: bandCol
        width: parent.width
        spacing: Style.space(8)

        RowLayout {
          width: parent.width
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: page.bandHeaderTitle
            color: page.theme.dimFg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption
            font.weight: Font.Bold
            font.letterSpacing: 0.8
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
          }

          Text {
            textFormat: Text.PlainText
            text: I18n.t("hob.net.automatic")
            color: page.theme.dimFg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption - 1
            font.weight: Font.Bold
            font.letterSpacing: 0.6
            Layout.alignment: Qt.AlignVCenter
          }

          ToggleSwitch {
            checked: !page.root.netBandPinned
            busy: page.root.netBandBusy
            foreground: page.theme.fg
            Layout.alignment: Qt.AlignVCenter
            onToggled: page.root.toggleNetBandAuto()
          }
        }

        SegmentedPills {
          visible: page.root.netBandPinned && page.bandItems.length > 0
          theme: page.theme
          width: parent.width
          monospace: true
          itemHeight: Style.space(28)
          items: page.bandItems
          currentValue: page.root.netBandSelected
          onSelected: function(idx, val) { page.root.setNetBand(String(val)) }
        }
      }
    }

    // --- 3. DNS Provider Card (DHCP / Cloudflare / Google / Custom) ---
    BentoCard {
      theme: page.theme
      width: parent.width
      implicitHeight: dnsCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: dnsCol
        width: parent.width
        spacing: Style.space(8)

        Text {
          textFormat: Text.PlainText
          text: I18n.t("hob.net.dnsProvider")
          color: page.theme.dimFg
          font.family: page.theme.uiFontFamily
          font.pixelSize: Style.font.caption
          font.weight: Font.Bold
          font.letterSpacing: 0.8
        }

        SegmentedPills {
          theme: page.theme
          width: parent.width
          itemHeight: Style.space(28)
          items: ["DHCP", "Cloudflare", "Google", "Custom"]
          currentValue: page.root.dnsProvider
          onSelected: function(idx, val) { page.root.setDnsProvider(String(val)) }
        }
      }
    }

    // --- 4. Wi-Fi Off / Empty Notice ---
    Text {
      visible: !page.root.wifiEnabled || page.root.wifiRows.length === 0
      width: parent.width
      textFormat: Text.PlainText
      text: !page.root.wifiEnabled ? I18n.t("hob.net.wifiOff") : I18n.t("hob.net.noNetworks")
      color: page.theme.dimFg
      font.family: page.theme.uiFontFamily
      font.pixelSize: Style.font.caption
    }

    // --- 5. Known Networks ---
    SectionLabel {
      visible: page.root.wifiEnabled && page.knownRows.length > 0
      theme: page.theme
      text: I18n.t("hob.net.knownNetworks")
    }

    Repeater {
      model: page.root.wifiEnabled ? page.knownRows : []
      delegate: BentoCard {
        id: knownCard
        required property var modelData
        theme: page.theme
        width: col.width
        height: Style.space(48)
        padding: Style.space(10)
        active: modelData.connected
        clickable: true
        onClicked: {
          if (modelData.connected) page.root.openWifiDetail(modelData.ssid)
          else page.root.connectWifiRow(modelData)
        }

        RowLayout {
          anchors.fill: parent
          spacing: Style.space(10)

          Text {
            textFormat: Text.PlainText
            text: knownCard.modelData.glyph
            color: knownCard.modelData.connected ? page.theme.accent : page.theme.fg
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
              text: knownCard.modelData.ssid + (knownCard.modelData.secure ? " 󰌾" : "")
              color: page.theme.fg
              font.family: page.theme.uiFontFamily
              font.pixelSize: Style.font.bodySmall
              font.weight: knownCard.modelData.connected ? Font.DemiBold : Font.Normal
              elide: Text.ElideRight
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: knownCard.modelData.connected ? I18n.t("hob.common.connected") : (I18n.t("hob.net.saved") + " · " + knownCard.modelData.percent + "%")
              color: page.theme.dimFg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }
          }

          IconBadge {
            theme: page.theme
            size: Style.space(26)
            iconText: "󰋼"
            active: false
            ghost: true
            Layout.alignment: Qt.AlignVCenter
            onClicked: page.root.openWifiDetail(knownCard.modelData.ssid)
          }
        }
      }
    }

    // --- 6. Other Networks (with info inspector + inline password prompt) ---
    SectionLabel {
      visible: page.root.wifiEnabled && page.otherRows.length > 0
      theme: page.theme
      text: I18n.t("hob.net.otherNetworks")
    }

    Repeater {
      model: page.root.wifiEnabled ? page.otherRows : []
      delegate: Column {
        id: otherNetwork
        required property var modelData
        width: col.width
        spacing: Style.space(6)

        BentoCard {
          theme: page.theme
          width: parent.width
          height: Style.space(40)
          padding: Style.space(10)
          clickable: true
          onClicked: page.root.connectWifiRow(otherNetwork.modelData)

          RowLayout {
            anchors.fill: parent
            spacing: Style.space(10)

            Text {
              textFormat: Text.PlainText
              text: otherNetwork.modelData.glyph
              color: page.theme.fg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.title
              Layout.alignment: Qt.AlignVCenter
            }

            Text {
              textFormat: Text.PlainText
              text: otherNetwork.modelData.ssid + (otherNetwork.modelData.secure ? " 󰌾" : "")
              color: page.theme.fg
              font.family: page.theme.uiFontFamily
              font.pixelSize: Style.font.bodySmall
              elide: Text.ElideRight
              Layout.fillWidth: true
              Layout.alignment: Qt.AlignVCenter
            }

            Text {
              textFormat: Text.PlainText
              text: otherNetwork.modelData.percent + "%"
              color: page.theme.dimFg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.caption
              Layout.alignment: Qt.AlignVCenter
            }

            IconBadge {
              theme: page.theme
              size: Style.space(24)
              iconText: "󰋼"
              active: false
              ghost: true
              Layout.alignment: Qt.AlignVCenter
              onClicked: page.root.openWifiDetail(otherNetwork.modelData.ssid)
            }
          }
        }

        // Inline password prompt for secured new networks
        BentoCard {
          visible: page.root.wifiPasswordSsid === otherNetwork.modelData.ssid
          theme: page.theme
          width: parent.width
          height: Style.space(42)
          padding: Style.space(6)
          border.color: theme.cardHoverBorder

          Row {
            anchors.fill: parent
            spacing: Style.space(6)

            TextField {
              id: pskField
              width: parent.width - joinBtn.width - parent.spacing
              height: parent.height
              placeholderText: "Password for " + otherNetwork.modelData.ssid
              echoMode: TextInput.Password
              color: page.theme.fg
              placeholderTextColor: page.theme.subtleFg
              font.family: page.theme.uiFontFamily
              font.pixelSize: Style.font.caption
              verticalAlignment: TextInput.AlignVCenter
              background: Rectangle {
                color: Qt.rgba(0, 0, 0, 0.25)
                radius: Math.min(page.theme.radius, Style.space(4))
                border.width: 1
                border.color: pskField.activeFocus ? page.theme.accent : page.theme.cardBorder
              }
              onAccepted: page.root.submitWifiPassword(otherNetwork.modelData, text)
              onVisibleChanged: if (visible) { text = ""; forceActiveFocus() }
            }

            Rectangle {
              id: joinBtn
              width: Style.space(60)
              height: parent.height
              radius: Math.min(page.theme.radius, Style.space(4))
              color: joinMouse.containsMouse ? page.theme.accent : page.theme.badgeOnFill
              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: I18n.t("hob.net.join")
                color: page.theme.badgeOnText
                font.family: page.theme.uiFontFamily
                font.pixelSize: Style.font.caption
                font.weight: Font.DemiBold
              }
              MouseArea {
                id: joinMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.root.submitWifiPassword(otherNetwork.modelData, pskField.text)
              }
            }
          }
        }
      }
    }
  }
}
