pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Where a window dragged on a floating workspace is about to go, and the island
// at the top with arrangements to drop it into. Hyprland follows the pointer and
// knows the places (default/hypr/snap.lua), and says here what to show.
Item {
  id: root

  property bool shown: false
  property string screenName: ""
  property rect island: Qt.rect(0, 0, 0, 0)
  property rect pill: Qt.rect(0, 0, 0, 0)
  // Each with its box on the screen, and its parts in shares of that.
  property var cards: []
  property bool open: false
  property int litCard: 0
  property int litPart: 0
  // Stays where it was while it fades.
  property rect target: Qt.rect(0, 0, 0, 0)
  property bool aimed: false

  function box(text) {
    var part = text.split(":").map(Number)
    return Qt.rect(part[0], part[1], part[2], part[3])
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event) return
      // A reload makes Hyprland forget the drag.
      if (String(event.name) === "configreloaded") root.shown = false
      if (String(event.name) !== "custom") return
      var fields = String(event.data || "").split(",")
      if (fields[0] !== "reynard-snap") return
      if (fields[1] === "begin") {
        root.screenName = fields[2]
        root.island = root.box(fields[3])
        root.pill = root.box(fields[4])
        root.cards = []
        root.open = root.aimed = false
        root.litCard = root.litPart = 0
        root.shown = true
      } else if (fields[1] === "card") {
        root.cards = root.cards.concat([{ box: root.box(fields[2]), parts: fields[3].split(" ").map(root.box) }])
      } else if (fields[1] === "show") {
        root.open = fields[2] === "open"
        const lit = fields[3].split(":").map(Number)
        root.litCard = lit[0]
        root.litPart = lit[1]
        if (fields[4]) root.target = root.box(fields[4])
        root.aimed = !!fields[4]
      } else root.shown = false
    }
  }

  component Glide: NumberAnimation {
    duration: Style.duration(140)
    easing.type: Easing.Bezier
    easing.bezierCurve: Style.easeOut
  }

  Variants {
    model: Quickshell.screens.filter(function(screen) { return root.shown && screen.name === root.screenName })

    PanelWindow {
      id: panel
      required property var modelData

      screen: modelData
      anchors { top: true; bottom: true; left: true; right: true }
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      mask: Region {}
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "reynard-snap"
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      Component.onCompleted: ClickAreas.add(panel, "reynard-snap", () => [])
      Component.onDestruction: ClickAreas.remove(panel)

      Rectangle {
        id: place
        // From one place to the next it glides, and the first one just appears.
        readonly property bool there: opacity > 0
        x: root.target.x
        y: root.target.y
        width: root.target.width
        height: root.target.height
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.accent, 0.22)
        border.width: 2
        border.color: Commons.Color.accent
        opacity: root.aimed ? 1 : 0
        Behavior on opacity { Glide {} }
        Behavior on x { enabled: place.there; Glide {} }
        Behavior on y { enabled: place.there; Glide {} }
        Behavior on width { enabled: place.there; Glide {} }
        Behavior on height { enabled: place.there; Glide {} }
      }

      Rectangle {
        readonly property rect at: root.open ? root.island : root.pill
        x: at.x
        y: at.y
        width: at.width
        height: at.height
        radius: root.open ? Math.max(Style.cornerRadius, Style.space(8)) : height / 2
        clip: true
        color: root.open ? Commons.Color.menu.background : Commons.Color.menu.text
        border.width: Style.spacing.hairline
        border.color: root.open ? Commons.Color.menu.border : Commons.Color.menu.background
        Behavior on color { ColorAnimation { duration: Style.duration(140) } }
        Behavior on x { Glide {} }
        Behavior on width { Glide {} }
        Behavior on height { Glide {} }

        Item {
          x: -parent.x
          y: -parent.y
          opacity: root.open ? 1 : 0
          Behavior on opacity { Glide {} }

          Repeater {
            model: root.cards

            Item {
              id: card
              required property var modelData
              required property int index
              x: modelData.box.x
              y: modelData.box.y
              width: modelData.box.width
              height: modelData.box.height

              Repeater {
                model: card.modelData.parts

                Rectangle {
                  required property rect modelData
                  required property int index
                  readonly property bool lit: root.litCard === card.index + 1 && root.litPart === index + 1
                  readonly property int gap: 2
                  x: Math.round(modelData.x * card.width) + gap
                  y: Math.round(modelData.y * card.height) + gap
                  width: Math.round((modelData.x + modelData.width) * card.width) - gap - x
                  height: Math.round((modelData.y + modelData.height) * card.height) - gap - y
                  radius: Math.min(Style.cornerRadius, 4)
                  color: lit ? Commons.Color.accent : Util.alpha(Commons.Color.menu.text, 0.16)
                  border.width: Style.spacing.hairline
                  border.color: lit ? Commons.Color.accent : Util.alpha(Commons.Color.menu.text, 0.3)
                  Behavior on color { ColorAnimation { duration: Style.duration(100) } }
                }
              }
            }
          }
        }
      }
    }
  }
}
