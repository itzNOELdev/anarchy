pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui
import "Model.js" as Model

// One app: how it runs and why, what it uses, and its limits under it once opened.
Item {
  id: root

  required property var panel
  property string appKey: ""
  property real rowHeight: 50
  property real openness: 0
  readonly property real limitsHeight: limits.item ? limits.item.implicitHeight + Style.space(10) : 0
  height: rowHeight + openness * limitsHeight

  readonly property var found: {
    var full = panel.full
    for (var app of full ? full.apps : []) if (app.key === appKey) return app
    for (var one of full ? full.background : []) if (one.unit === appKey) return one
    return null
  }
  // As it was last seen, while it goes.
  property var app: ({})
  onFoundChanged: if (found) app = found
  readonly property bool windowless: app.unit !== undefined
  readonly property bool paused: app.level === "paused"
  readonly property real waited: windowless ? -1 : Model.waited(app)

  CursorSurface {
    anchors.fill: parent
    anchors.topMargin: 1
    anchors.bottomMargin: 1
    foreground: root.panel.foreground
    accent: root.panel.accent
    hasCursor: root.panel.has("app:" + root.appKey)
    current: root.openness > 0
    clip: true

    MouseArea {
      width: parent.width
      height: root.rowHeight
      hoverEnabled: true
      cursorShape: root.windowless ? Qt.ArrowCursor : Qt.PointingHandCursor
      onPositionChanged: root.panel.point("app:" + root.appKey)
      onClicked: if (!root.windowless) root.panel.openedKey = root.panel.openedKey === root.appKey ? "" : root.appKey
    }

    AppIcon {
      id: icon
      x: root.panel.inset
      y: (root.rowHeight - 2 - height) / 2
      library: root.panel.appLibrary
      name: String(root.app.icon || "")
      desktopId: String(root.app.id || root.app.class || "")
      opacity: root.paused ? 0.35 : 1
      Behavior on opacity { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }
      MouseArea {
        id: iconArea
        anchors.fill: parent
        enabled: !root.windowless
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.panel.go(root.app)
        PanelToolTip {
          visible: iconArea.containsMouse
          text: I18n.t("backstage.go")
          fontFamily: root.panel.fontFamily
        }
      }
    }

    Column {
      anchors.left: icon.right
      anchors.leftMargin: Style.space(14)
      anchors.right: uses.left
      anchors.rightMargin: Style.space(12)
      y: (root.rowHeight - 2 - height) / 2
      spacing: Style.space(1)
      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: String(root.app.name || "") + (root.app.copies > 1 ? "  " + root.app.copy : "")
        color: root.panel.foreground
        elide: Text.ElideRight
        font.family: root.panel.fontFamily
        font.pixelSize: Style.font.body
      }
      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: root.windowless ? I18n.t("backstage.noWindow") : Model.line(root.app, I18n.t)
        color: root.panel.dim
        elide: Text.ElideRight
        font.family: root.panel.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }

    // How much of the wait for its pause is over.
    Rectangle {
      x: icon.x + icon.width + Style.space(14)
      y: root.rowHeight - Style.space(5)
      width: uses.x - x - Style.space(12)
      height: Math.max(1, Style.space(2))
      radius: height / 2
      color: Style.selectedFillFor(root.panel.foreground, root.panel.accent)
      opacity: root.waited >= 0 ? 1 : 0
      visible: opacity > 0
      Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
      Rectangle {
        width: parent.width * Math.max(0, root.waited)
        height: parent.height
        radius: parent.radius
        color: root.panel.accent
        Behavior on width { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }
      }
    }

    Text {
      id: uses
      anchors.right: buttons.left
      anchors.rightMargin: Style.space(10)
      y: (root.rowHeight - 2 - height) / 2
      textFormat: Text.PlainText
      text: root.windowless ? Model.bytes(root.app.memory) : Model.share(root.app.processor, root.panel.full)
      color: root.panel.dim
      font.family: root.panel.fontFamily
      font.pixelSize: Style.font.bodySmall
    }

    Row {
      id: buttons
      anchors.right: parent.right
      anchors.rightMargin: Style.space(4)
      y: (root.rowHeight - 2 - height) / 2
      spacing: Style.space(2)
      PanelActionButton {
        visible: !root.windowless
        enabled: root.paused || (root.app.own === true && root.panel.on)
        iconText: root.paused ? "\u{f05a8}" : root.panel.symbol
        fontFamily: root.paused ? root.panel.fontFamily : "reynard"
        fontSize: root.paused ? Style.font.icon : Style.font.bodySmall
        tooltipText: root.paused ? I18n.t("backstage.wake") : I18n.t("backstage.send")
        foreground: root.panel.foreground
        onClicked: root.panel.flip(root.app)
      }
      PanelActionButton {
        visible: !root.windowless
        iconText: "\u{f04c5}"
        tooltipText: root.app.full ? I18n.t("backstage.allow") : I18n.t("backstage.full")
        fontFamily: root.panel.fontFamily
        foreground: root.app.full ? root.panel.foreground : root.panel.dim
        outlined: root.app.full === true
        onClicked: root.panel.flipFull(root.app)
      }
      PanelActionButton {
        visible: root.windowless
        iconText: "\u{f0156}"
        tooltipText: I18n.t("backstage.close")
        fontFamily: root.panel.fontFamily
        foreground: root.panel.foreground
        onClicked: root.panel.act(["close", root.app.unit])
      }
    }

    Loader {
      id: limits
      active: root.openness > 0 || root.panel.openedKey === root.appKey
      y: root.rowHeight
      x: icon.x + icon.width + Style.space(14)
      width: parent.width - x - Style.space(12)
      opacity: root.openness
      sourceComponent: Limits {
        panel: root.panel
        app: root.app
      }
    }
  }
}
