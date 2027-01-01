pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// The areas of a Zones workspace while a window is dragged over it, with the
// one it would take lit up. Hyprland follows the pointer and knows the areas
// (default/hypr/zones.lua), and says here what to show.
Item {
  id: root

  property var shell: null
  property var manifest: null

  property bool shown: false
  property string screenName: ""
  // Each as x, y, width and height, on its screen.
  property var areas: []
  property var lit: []

  function box(which) {
    var left = Infinity, top = Infinity, right = -Infinity, bottom = -Infinity
    which.forEach(function(index) {
      var area = root.areas[index - 1]
      if (!area) return
      left = Math.min(left, area[0])
      top = Math.min(top, area[1])
      right = Math.max(right, area[0] + area[2])
      bottom = Math.max(bottom, area[1] + area[3])
    })
    return left < right ? Qt.rect(left, top, right - left, bottom - top) : Qt.rect(0, 0, 0, 0)
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event) return
      // A reload makes Hyprland forget the drag.
      if (String(event.name) === "configreloaded") root.shown = false
      if (String(event.name) !== "custom") return
      var fields = String(event.data || "").split(",")
      if (fields[0] !== "reynard-zones") return
      if (fields[1] === "edit") {
        editor.open(fields[3].split(":").map(Number), fields[4])
        return
      }
      root.shown = fields[1] === "show"
      if (!root.shown) return
      root.screenName = fields[2]
      root.areas = fields[3].split(";").map(function(area) { return area.split(":").map(Number) })
      root.lit = fields[4].split("+").map(Number)
    }
  }

  Editor { id: editor }
  Snap {}
  Offer { shell: root.shell }

  Variants {
    model: Quickshell.screens.filter(function(screen) { return root.shown && screen.name === root.screenName })

    PanelWindow {
      id: panel
      required property var modelData
      readonly property int inset: Style.space(6)
      readonly property rect target: root.box(root.lit)

      screen: modelData
      anchors { top: true; bottom: true; left: true; right: true }
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      mask: Region {}
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "reynard-zones"
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      Component.onCompleted: ClickAreas.add(panel, "reynard-zones", () => [])
      Component.onDestruction: ClickAreas.remove(panel)

      Repeater {
        model: root.areas

        Rectangle {
          required property var modelData
          x: modelData[0] + panel.inset
          y: modelData[1] + panel.inset
          width: modelData[2] - panel.inset * 2
          height: modelData[3] - panel.inset * 2
          radius: Style.cornerRadius
          color: Util.alpha(Commons.Color.background, 0.25)
          border.width: 1
          border.color: Util.alpha(Commons.Color.foreground, 0.35)
        }
      }

      Rectangle {
        x: panel.target.x + panel.inset
        y: panel.target.y + panel.inset
        width: panel.target.width - panel.inset * 2
        height: panel.target.height - panel.inset * 2
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.accent, 0.28)
        border.width: 2
        border.color: Commons.Color.accent

        component Glide: NumberAnimation {
          duration: Style.duration(120)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
        Behavior on x { Glide {} }
        Behavior on y { Glide {} }
        Behavior on width { Glide {} }
        Behavior on height { Glide {} }
      }
    }
  }
}
