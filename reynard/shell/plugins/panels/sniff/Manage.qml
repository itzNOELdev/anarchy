pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Format.js" as Format

FocusScope {
  id: manager
  required property var strings
  required property bool startup
  property bool system: false
  property bool failedOnly: false
  property bool appsOnly: false
  property var rows: []
  property var target: null
  property string pending: ""
  property string message: ""
  property bool partial: false
  property bool loaded: false
  readonly property string mode: startup ? "startup" : system ? "system" : "services"
  readonly property bool tight: width < Style.space(510) || height < Style.space(350)
  readonly property var filtered: {
    const term = search.text.trim().toLowerCase()
    return rows.filter(r => (startup ? !appsOnly || !!r.version : !failedOnly || r.status === "failed")
      && (r.name + " " + r.source).toLowerCase().includes(term))
  }
  function refresh(request = {}) {
    if (worker.running) return
    loaded = false
    message = ""
    worker.command = ["/usr/bin/python3","-I","-B","-S",
      decodeURIComponent(String(Qt.resolvedUrl("Manager.py")).replace(/^file:\/\//,"")),
      mode, JSON.stringify(request)]
    worker.running = true
  }
  function ask(row,action) {
    target = row
    pending = action
    cancel.forceActiveFocus()
  }
  function finish(ok) {
    if (ok) refresh({id:target.id, action:pending, version:target.version})
    pending = ""
    target = null
    search.forceActiveFocus()
  }
  Keys.onEscapePressed: event => {
    if (pending) finish(false)
    else if (search.text) search.clear()
    else event.accepted = false
  }
  Component.onCompleted: refresh()
  Process {
    id: worker
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const result = JSON.parse(text)
          manager.rows = result.rows
          manager.partial = !!result.partial
          manager.message = result.message || ""
        } catch (_) { manager.message = "manageError" }
        manager.loaded = true
      }
    }
    onExited: code => {
      if (code) {
        manager.message = "manageError"
        manager.loaded = true
      }
    }
  }
  ColumnLayout {
    anchors.fill: parent
    spacing: Style.space(manager.tight ? 6 : 10)
    enabled: !manager.pending
    RowLayout {
      Label {
        Layout.fillWidth: true
        text: (manager.startup ? I18n.t("sniff.startup") : I18n.t("sniff.services"))
        font.bold: true
        font.pixelSize: Style.font.heading
      }
      Repeater {
        model: manager.startup ? [] : ["yourServices","system"]
        Control {
          required property string modelData
          text: manager.strings.t(modelData)
          selected: manager.system === (modelData === "system")
          enabled: !worker.running
          onClicked: {
            if (selected) return
            manager.rows = []
            manager.system = modelData === "system"
            manager.refresh()
          }
        }
      }
      Control {
        text: manager.tight ? "" : I18n.t("sniff.reload")
        iconText: manager.tight ? "󰑐" : ""
        tooltipText: I18n.t("sniff.reload")
        bordered: true
        enabled: !worker.running
        onClicked: manager.refresh()
      }
    }
    Label {
      visible: manager.height > Style.space(300)
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
      maximumLineCount: 3
      opacity: 0.8
      text: (manager.startup ? I18n.t("sniff.startupHint") : manager.system ? I18n.t("sniff.systemHint") : I18n.t("sniff.serviceHint"))
    }
    RowLayout {
      TextField {
        id: search
        Layout.fillWidth: true
        Layout.minimumWidth: 1
        maximumLength: 128
        placeholderText: I18n.t("sniff.find")
        focus: true
        onTextChanged: list.positionViewAtBeginning()
      }
      Control {
        selected: manager.startup ? manager.appsOnly : manager.failedOnly
        bordered: true
        text: (manager.startup ? I18n.t("sniff.appsOnly") : I18n.t("sniff.failedOnly"))
        onClicked: {
          if (manager.startup) manager.appsOnly = !manager.appsOnly
          else manager.failedOnly = !manager.failedOnly
          list.positionViewAtBeginning()
        }
      }
    }
    Label {
      visible: !!text
      Layout.fillWidth: true
      maximumLineCount: 3
      wrapMode: Text.WordWrap
      color: Commons.Color.accent
      text: busyDots.text

      BusyDots {
        id: busyDots
        message: worker.running ? I18n.t("sniff.loading")
          : manager.message ? manager.strings.t(manager.message)
          : manager.partial ? I18n.t("sniff.partial")
          : ""
      }
    }
    ColumnLayout {
      visible: manager.loaded && !list.count && !manager.message && !manager.partial
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: Style.space(6)
      Item { Layout.fillHeight: true }
      Label {
        Layout.alignment: Qt.AlignHCenter
        font.bold: true
        text: (manager.failedOnly && !search.text ? I18n.t("sniff.noFailures") : I18n.t("sniff.noItems"))
      }
      Control {
        visible: !!search.text || manager.failedOnly || manager.appsOnly
        Layout.alignment: Qt.AlignHCenter
        text: I18n.t("sniff.clearFilters")
        bordered: true
        onClicked: {
          manager.failedOnly = manager.appsOnly = false
          search.clear()
          search.forceActiveFocus()
        }
      }
      Item { Layout.fillHeight: true }
    }
    ListView {
      id: list
      objectName: "serviceList"
      visible: count > 0
      readonly property int rowCount: Math.max(1, Math.floor(height / Style.space(manager.tight ? 46 : 53)))
      readonly property real rowHeight: height / rowCount
      snapMode: ListView.SnapToItem
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.minimumHeight: 0
      clip: true
      reuseItems: true
      boundsBehavior: Flickable.StopAtBounds
      Controls.ScrollBar.vertical: Controls.ScrollBar {}
      model: manager.filtered
      delegate: Item {
        id: line
        required property var modelData
        width: list.width - Style.space(12)
        height: list.rowHeight
        RowLayout {
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width
          spacing: Style.space(manager.tight ? 4 : 8)
          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 1
            spacing: Style.space(2)
            Label { Layout.fillWidth: true; font.bold: true; text: line.modelData.name }
            Label { Layout.fillWidth: true; font.pixelSize: Style.font.bodySmall; opacity: 0.7; text: line.modelData.source }
          }
          Label {
            Layout.preferredWidth: Style.space(72)
            horizontalAlignment: Text.AlignRight
            font.pixelSize: Style.font.bodySmall
            text: manager.strings.t("status." + line.modelData.status, line.modelData.status)
            color: line.modelData.status === "failed" ? Commons.Color.urgent
              : ["active","enabled"].includes(line.modelData.status)
                ? Format.metric("memory",Commons.Color.popups.background,Commons.Color.accent) : Commons.Color.popups.text
          }
          Item {
            visible: !manager.system && !line.modelData.actions.length
            Layout.preferredWidth: manager.actionWidth
          }
          Repeater {
            id: buttons
            model: line.modelData.actions
            Control {
              required property string modelData
              Layout.preferredWidth: buttons?.count === 1 ? manager.actionWidth
                : (manager.actionWidth - Style.space(manager.tight ? 4 : 8)) / 2
              text: manager.tight && !manager.startup ? "" : manager.strings.t(modelData)
              iconText: text ? "" : modelData === "stop" ? "󰓛" : modelData === "restart" ? "󰑓" : "󰐊"
              tooltipText: text ? "" : manager.strings.t(modelData)
              horizontalPadding: Style.space(5)
              enabled: !worker.running
              bordered: true
              onClicked: manager.ask(line.modelData,modelData)
            }
          }
        }
        PanelSeparator { anchors.bottom: parent.bottom; width: parent.width }
      }
    }
  }
  readonly property int actionWidth: Style.space(startup ? 86 : tight ? 70 : 194)
  Rectangle {
    visible: !!manager.pending
    anchors.fill: parent
    color: Commons.Color.popups.background
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    ColumnLayout {
      anchors.centerIn: parent
      width: Math.min(parent.width,Style.space(500))
      spacing: Style.space(12)
      Label {
        font.bold: true
        Layout.fillWidth: true
        wrapMode: Text.WrapAnywhere
        maximumLineCount: 3
        text: manager.target ? manager.strings.t(manager.pending) + " · " + manager.target.name : ""
      }
      Label { Layout.fillWidth: true; text: manager.target?.source || "" }
      Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        maximumLineCount: 5
        text: (manager.startup ? I18n.t("sniff.startupConfirm") : I18n.t("sniff.serviceConfirm"))
      }
      RowLayout {
        Layout.alignment: Qt.AlignRight
        Control { id: cancel; text: I18n.t("sniff.cancel"); onClicked: manager.finish(false) }
        Control {
          bordered: true
          text: manager.pending ? manager.strings.t(manager.pending) : ""
          onClicked: manager.finish(true)
        }
      }
    }
  }
}
