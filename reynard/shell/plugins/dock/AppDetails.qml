pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "LauncherModel.js" as LauncherModel

// The selected app beside the launcher's list: what it is, the windows it has
// open, and what can be done with it.
Item {
  id: details

  required property var launcher
  readonly property var entry: launcher.selectedEntry
  readonly property var windows: launcher.opened && entry && launcher.dock ? launcher.dock.windowsOf(entry) : []
  readonly property bool pinned: !!entry && !!launcher.dock && launcher.dock.isPinned(String(entry.id || ""))
  // What the app's own entry offers. New Window is what opening it does already.
  readonly property var actions: launcher.actionsOf(entry)
  readonly property int previewWidth: Math.floor((width - Style.space(12)) / 2)

  visible: !!entry

  component Line: Text {
    textFormat: Text.PlainText
    color: Commons.Color.menu.text
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.body
    elide: Text.ElideRight
  }

  MatchedIcon {
    id: icon
    width: Style.space(88)
    height: width
    side: width * 2
    source: details.entry && details.launcher.appLibrary ? details.launcher.appLibrary.iconSource(details.entry.icon) : ""
    matched: !!details.entry && !!details.launcher.appLibrary && details.launcher.appLibrary.iconMatched(source, details.entry.id)
    matcher: details.launcher.appLibrary ? details.launcher.appLibrary.iconMatcher : null
    asynchronous: false
    mipmap: true
  }

  Column {
    anchors.left: icon.right
    anchors.leftMargin: Style.space(20)
    anchors.right: parent.right
    anchors.verticalCenter: icon.verticalCenter
    spacing: Style.spacing.sm

    Line {
      width: parent.width
      text: details.entry && details.launcher.appLibrary ? details.launcher.appLibrary.entryName(details.entry) : ""
      font.pixelSize: Style.font.heading
      font.bold: true
    }
    Line {
      width: parent.width
      opacity: 0.58
      text: {
        if (!details.entry) return ""
        return [
          details.entry.genericName || details.launcher.categoryNames[LauncherModel.category(details.entry.categories)],
          details.windows.length > 0 ? Commons.I18n.tn("launcher.windowsOpen", details.windows.length).arg(details.windows.length)
            : details.launcher.appLibrary ? details.launcher.appLibrary.version(details.entry) : ""
        ].filter(Boolean).join("  ·  ")
      }
    }
  }

  Line {
    anchors.top: icon.bottom
    anchors.topMargin: Style.space(24)
    width: parent.width
    visible: details.windows.length === 0
    opacity: 0.8
    text: details.entry ? String(details.entry.comment || "") : ""
    wrapMode: Text.Wrap
    maximumLineCount: 5
  }

  Row {
    anchors.top: icon.bottom
    anchors.topMargin: Style.space(24)
    spacing: Style.space(12)

    Repeater {
      model: details.windows.slice(0, 2)

      Column {
        id: preview
        required property var modelData
        width: details.previewWidth
        spacing: Style.spacing.xs

        Rectangle {
          width: parent.width
          height: Math.round(width * 0.58)
          radius: Style.cornerRadius
          color: previewMouse.containsMouse ? Commons.Color.menu.selectedBackground : "transparent"
          border.width: Style.normalBorderWidth
          border.color: Util.alpha(Commons.Color.menu.text, previewMouse.containsMouse ? 0.7 : 0.3)

          ScreencopyView {
            id: picture
            anchors.centerIn: parent
            captureSource: preview.modelData.toplevel
            constraintSize: Qt.size(parent.width - Style.spacing.sm * 2, parent.height - Style.spacing.sm * 2)
          }
          MatchedIcon {
            visible: !picture.hasContent
            anchors.centerIn: parent
            width: Style.space(40)
            height: width
            side: width * 2
            source: icon.source
            matched: icon.matched
            matcher: icon.matcher
          }
          MouseArea {
            id: previewMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: details.launcher.showWindow(preview.modelData)
          }
        }
        Line { width: parent.width; text: preview.modelData.toplevel ? preview.modelData.toplevel.title : "" }
        Line {
          width: parent.width
          opacity: 0.5
          font.pixelSize: Style.font.caption
          text: preview.modelData.minimized ? Commons.I18n.t("launcher.minimized")
            : preview.modelData.workspaceId > 0 ? Commons.I18n.t("launcher.workspace").arg(Commons.WorkspaceNumbers.label(preview.modelData.workspaceId)) : ""
        }
      }
    }
  }

  Column {
    anchors.bottom: parent.bottom
    width: parent.width

    ActionRow {
      primary: true
      text: details.windows.length > 0 ? Commons.I18n.t("dock.newWindow") : Commons.I18n.t("dock.open")
      key: Commons.I18n.t("launcher.enterKey")
      onTriggered: details.launcher.launchEntry(details.entry)
    }
    Repeater {
      model: details.actions
      ActionRow {
        required property var modelData
        required property int index
        text: modelData.name
        key: Commons.I18n.t("launcher.controlKey").arg(index + 1)
        onTriggered: details.launcher.runAction(details.entry, modelData)
      }
    }
    ActionRow {
      visible: !!details.launcher.dock
      text: details.pinned ? Commons.I18n.t("dock.removeFromDock") : Commons.I18n.t("dock.keepInDock")
      key: Commons.I18n.t("launcher.controlKey").arg("D")
      onTriggered: details.launcher.togglePinned(details.entry)
    }
  }

  component ActionRow: Rectangle {
    id: action
    property string text
    property string key
    property bool primary: false
    signal triggered()

    width: parent ? parent.width : 0
    height: Style.space(36)
    radius: Style.cornerRadius
    color: primary || actionMouse.containsMouse ? Commons.Color.menu.selectedBackground : "transparent"

    Line {
      anchors.left: parent.left
      anchors.right: keyLabel.left
      anchors.margins: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      text: action.text
      color: action.primary || actionMouse.containsMouse ? Commons.Color.menu.selectedText : Commons.Color.menu.text
    }
    Line {
      id: keyLabel
      anchors.right: parent.right
      anchors.rightMargin: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      text: action.key
      opacity: 0.5
      font.pixelSize: Style.font.caption
    }
    MouseArea {
      id: actionMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: action.triggered()
    }
  }
}
