pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "Model.js" as Model

// What slowing down and pausing saved.
Column {
  id: root

  required property var panel
  readonly property var saved: panel.full ? panel.full.saved : null
  readonly property real now: {
    // Asked again whenever the helper has news.
    void panel.full
    return Date.now() / 1000
  }
  readonly property var hours: Model.hours(saved, now)
  readonly property var heights: Model.heights(hours)
  readonly property var today: Model.today(hours, now)
  readonly property var longest: Model.longest(hours, 3)
  property int pointed: -1

  spacing: Style.space(14)

  // An app that isn't running any more still has a name and an icon.
  function entryOf(name) {
    for (const app of panel.full ? panel.full.apps : []) if (app.class === name) return { name: app.name, icon: app.icon, id: app.id || name }
    var entry = DesktopEntries.heuristicLookup(name)
    return entry ? { name: entry.name, icon: entry.icon, id: entry.id } : { name: name, icon: name, id: name }
  }

  component Words: Text {
    textFormat: Text.PlainText
    color: root.panel.foreground
    font.family: root.panel.fontFamily
    font.pixelSize: Style.font.body
  }
  component Sum: Column {
    property alias figure: figure.text
    property alias what: what.text
    width: root.width / 3
    spacing: Style.space(3)
    Words {
      id: figure
      font.pixelSize: Math.round(Style.font.title * 1.5)
    }
    Words {
      id: what
      width: parent.width - Style.space(8)
      wrapMode: Text.WordWrap
      color: root.panel.dim
      font.pixelSize: Style.font.caption
    }
  }

  Row {
    Sum {
      figure: Model.duration(root.today.processor, I18n.t)
      what: I18n.t("backstage.savedProcessor")
    }
    Sum {
      figure: Model.duration(root.today.battery * 60, I18n.t)
      what: I18n.t("backstage.savedBattery")
    }
    Sum {
      figure: Model.bytes(root.saved ? root.saved.memory : 0)
      what: I18n.t("backstage.savedMemory")
    }
  }

  Item {
    width: parent.width
    height: chartTitle.implicitHeight
    PanelSectionHeader {
      id: chartTitle
      text: I18n.t("backstage.lastDay")
      foreground: root.panel.foreground
      fontFamily: root.panel.fontFamily
      fontSize: Style.font.bodySmall
    }
    // What the hour under the pointer saved.
    Words {
      anchors.right: parent.right
      readonly property var hour: root.hours[root.pointed]
      text: hour ? I18n.t("backstage.hourSaved").arg(new Date(hour.at * 3600000).toLocaleTimeString(Qt.locale(), "HH:mm")).arg(Model.duration(hour.processor, I18n.t)) : ""
      color: root.panel.dim
      font.pixelSize: Style.font.bodySmall
    }
  }

  Item {
    id: chart
    width: parent.width
    height: Style.space(134)
    readonly property real step: width / Model.HOURS
    Repeater {
      model: Model.HOURS
      Rectangle {
        required property int index
        readonly property real value: root.heights[index] || 0
        x: Math.round(index * chart.step)
        width: Math.max(1, Math.round((index + 1) * chart.step) - x - Style.space(3))
        height: Math.max(1, chart.height * value)
        y: chart.height - height
        radius: Math.min(Style.cornerRadius, Style.space(2))
        color: root.pointed === index ? root.panel.foreground : root.panel.accent
        opacity: value > 0 ? 1 : 0.35
        Behavior on height { NumberAnimation { duration: Style.duration(280); easing.type: Easing.OutCubic } }
      }
    }
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      onPositionChanged: function(mouse) { root.pointed = Math.max(0, Math.min(Model.HOURS - 1, Math.floor(mouse.x / chart.step))) }
      onExited: root.pointed = -1
    }
  }

  Column {
    width: parent.width
    visible: root.longest.length > 0
    PanelSectionHeader {
      text: I18n.t("backstage.longest")
      foreground: root.panel.foreground
      fontFamily: root.panel.fontFamily
      fontSize: Style.font.bodySmall
      bottomPadding: Style.space(6)
    }
    Repeater {
      model: root.longest.length
      Item {
        id: row
        required property int index
        readonly property var one: root.longest[index] || ({ class: "", minutes: 0 })
        readonly property var entry: root.entryOf(one.class)
        width: root.width
        height: Style.space(42)
        AppIcon {
          id: icon
          x: root.panel.inset
          anchors.verticalCenter: parent.verticalCenter
          library: root.panel.appLibrary
          name: String(row.entry.icon || "")
          desktopId: String(row.entry.id)
        }
        Words {
          anchors.left: icon.right
          anchors.leftMargin: Style.space(14)
          anchors.right: time.left
          anchors.rightMargin: Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: row.entry.name
        }
        Words {
          id: time
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: Model.duration(row.one.minutes * 60, I18n.t)
          color: root.panel.dim
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
  }

  Words {
    width: parent.width
    wrapMode: Text.WordWrap
    text: root.saved && root.saved.measured ? I18n.t("backstage.batteryMeasured") : I18n.t("backstage.batteryTypical")
    color: root.panel.dim
    font.pixelSize: Style.font.caption
  }
}
