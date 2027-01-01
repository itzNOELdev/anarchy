pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../scatter/ScatterModel.js" as ScatterModel

// After a window has been snapped, the others for the space it left: a click puts
// one there. Hyprland knows which and where, and ends it at a key or a click
// anywhere else (default/hypr/snap.lua). The keyboard stays with the windows.
Item {
  id: root

  property var shell: null
  // The dock knows which app a window is of, and its icon.
  readonly property var dock: shell ? shell.firstPartyServiceFor("reynard.dock") : null

  property bool shown: false
  property string screenName: ""
  property rect place: Qt.rect(0, 0, 0, 0)
  property var windows: []

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event) return
      if (String(event.name) === "configreloaded") root.shown = false
      if (String(event.name) !== "custom") return
      var fields = String(event.data || "").split(",")
      if (fields[0] !== "reynard-snap") return
      if (fields[1] === "offer") {
        const part = fields[3].split(":").map(Number)
        root.screenName = fields[2]
        root.place = Qt.rect(part[0], part[1], part[2], part[3])
        root.windows = fields[4].split(";")
        root.shown = true
      } else if (fields[1] === "offered" || fields[1] === "begin") root.shown = false
    }
  }

  Variants {
    model: Quickshell.screens.filter(function(screen) { return root.shown && screen.name === root.screenName })

    PanelWindow {
      id: panel
      required property var modelData
      readonly property var slots: ScatterModel.grid(root.windows.length, root.place.width, root.place.height, Style.space(560))
      readonly property int bar: Style.space(28)
      property bool arrived: false

      screen: modelData
      anchors { top: true; bottom: true; left: true; right: true }
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      mask: Region { item: card }
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "reynard-snap"
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      Component.onCompleted: {
        ClickAreas.add(panel, "reynard-snap", () => [card])
        Qt.callLater(function() { panel.arrived = true })
      }
      Component.onDestruction: ClickAreas.remove(panel)

      Rectangle {
        id: card
        x: root.place.x
        y: root.place.y
        width: root.place.width
        height: root.place.height
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.menu.background, 0.92)
        border.width: Style.spacing.hairline
        border.color: Commons.Color.menu.border
        opacity: panel.arrived ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(140) } }

        MouseArea {
          anchors.fill: parent
          onClicked: Hyprland.dispatch("function() o.snap.withdraw() end")
        }

        Repeater {
          model: root.windows

          Item {
            id: other
            required property string modelData
            required property int index
            readonly property var handle: {
              var all = Hyprland.toplevels.values
              for (let i = 0; i < all.length; i++)
                if (String(all[i].address).replace(/^0x/, "") === modelData) return all[i].wayland
              return null
            }
            readonly property var entry: handle && root.dock ? root.dock.entryForAppId(handle.appId) : null
            readonly property var app: handle ? { key: entry ? entry.id : handle.appId } : null
            readonly property real aspect: picture.sourceSize.height > 0 ? picture.sourceSize.width / picture.sourceSize.height : 1.6
            readonly property var spot: ScatterModel.fitted(panel.slots[index], aspect, panel.bar)

            x: spot.x
            y: spot.y - panel.bar
            width: spot.w
            height: spot.h + panel.bar
            scale: mouse.containsMouse ? 1.03 : 1
            Behavior on scale {
              NumberAnimation {
                duration: Style.duration(120)
                easing.type: Easing.Bezier
                easing.bezierCurve: Style.easeOut
              }
            }

            Rectangle {
              id: titlebar
              width: parent.width
              height: panel.bar
              topLeftRadius: Style.cornerRadius
              topRightRadius: Style.cornerRadius
              color: mouse.containsMouse ? Commons.Color.accent : Qt.tint(Commons.Color.background, Util.alpha(Commons.Color.foreground, 0.14))

              MatchedIcon {
                id: appIcon
                x: Style.spacing.sm
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(16)
                height: width
                side: width * 2
                source: other.app && root.dock ? root.dock.iconFor(other.app) : ""
                matched: !!other.app && !!root.dock && root.dock.iconMatchedFor(other.app)
                matcher: root.dock && root.dock.appLibrary ? root.dock.appLibrary.iconMatcher : null
              }

              Text {
                anchors.left: appIcon.right
                anchors.leftMargin: Style.spacing.sm
                anchors.right: parent.right
                anchors.rightMargin: Style.spacing.sm
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: other.entry && root.dock ? root.dock.nameFor(other.app) : other.handle ? other.handle.title : ""
                color: mouse.containsMouse ? Commons.Color.background : Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }
            }

            Rectangle {
              y: panel.bar
              width: parent.width
              height: parent.height - panel.bar
              color: Commons.Color.background

              // A still, as one of a window that is closing can end the shell.
              ScreencopyView {
                id: picture
                anchors.fill: parent
                captureSource: other.handle
              }
            }

            Rectangle {
              anchors.fill: parent
              radius: Style.cornerRadius
              color: "transparent"
              border.width: mouse.containsMouse ? 2 : 1
              border.color: mouse.containsMouse ? Commons.Color.accent : Commons.Color.menu.border
            }

            MouseArea {
              id: mouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: Hyprland.dispatch("function() o.snap.choose(" + (other.index + 1) + ") end")
            }
          }
        }
      }
    }
  }
}
