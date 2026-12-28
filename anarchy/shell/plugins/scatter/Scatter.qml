import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ScatterModel.js" as ScatterModel

// The windows Alt + Tab chooses from, while Alt is held. They fly from where
// they are to an even spread, and the chosen one back to its place. Hyprland
// has the keys and the choice (default/hypr/scatter.lua) and says here what to
// show, so this never takes the keyboard.
Item {
  id: root

  property var shell: null
  property var manifest: null

  // The dock knows which app a window is of, and its icon.
  readonly property var dock: shell ? shell.firstPartyServiceFor("anarchy.dock") : null

  property bool shown: false
  property var windows: []
  property int selected: 0
  property bool landing: false
  property var landingPlace: null

  // Hyprland's border, which the pictures come without. One that all but matches
  // the background would leave a dark window with no edge to see, so it is
  // lightened, or darkened in a light theme, until it shows.
  property int borderSize: 0
  property color activeBorder: "transparent"
  property color inactiveBorder: "transparent"

  function edge(color) {
    var solid = Qt.tint(Commons.Color.background, color || Commons.Color.foreground)
    return Qt.tint(solid, Util.alpha(Commons.Color.foreground, ScatterModel.lift(solid, Commons.Color.background, Commons.Color.foreground)))
  }

  function begin(index, list) {
    root.landing = false
    root.landingPlace = null
    landed.stop()
    root.windows = list
    root.selected = index
    root.shown = true
  }

  function end() {
    root.shown = false
    root.landing = false
    root.windows = []
  }

  function pick(index, done) {
    Hyprland.dispatch("function() o.scatter.pick(" + (index + 1) + ", " + !!done + ") end")
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event) return
      // A reload makes Hyprland forget the choice it was in the middle of, and
      // nothing would ever close this again.
      if (String(event.name) === "configreloaded") root.end()
      if (String(event.name) !== "custom") return
      var fields = String(event.data || "").split(",")
      if (fields[0] !== "anarchy-scatter") return
      if (fields[1] === "open") {
        root.borderSize = Math.max(1, Number(fields[4]) || 0)
        root.activeBorder = root.edge(fields[5])
        root.inactiveBorder = root.edge(fields[6])
        root.begin(Number(fields[2]) - 1, ScatterModel.windows(fields[3]))
      }
      else if (!root.shown || root.landing) return
      else if (fields[1] === "select") root.selected = Number(fields[2]) - 1
      else if (fields[1] === "move") {
        var next = ScatterModel.neighbour(overlay.slots, root.selected, fields[2])
        if (next >= 0) root.pick(next, false)
      } else if (fields[1] === "close") root.end()
      else if (fields[1] === "land") {
        root.landingPlace = { x: Number(fields[2]), y: Number(fields[3]), w: Number(fields[4]), h: Number(fields[5]) }
        root.landing = true
        landed.restart()
      }
    }
  }

  Timer {
    id: landed
    interval: Math.max(1, overlay.landTime)
    onTriggered: root.end()
  }

  OverlayWindow {
    id: overlay
    shown: root.shown
    shownKeyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "anarchy-scatter"

    readonly property int landTime: Style.duration(180)
    readonly property int bar: Style.space(28)
    readonly property var slots: ScatterModel.slots(root.windows.length, width, height)

    // From where the windows are to where they are shown.
    property real spread: root.shown && contentRevealed ? 1 : 0
    Behavior on spread {
      enabled: root.shown
      NumberAnimation {
        duration: Style.duration(220)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
    // And of the chosen one, to where it is now.
    property real land: root.landing ? 1 : 0
    Behavior on land {
      enabled: root.landing
      NumberAnimation {
        duration: overlay.landTime
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.background
      opacity: overlay.spread * (1 - overlay.land)
    }

    Repeater {
      model: root.windows

      Item {
        id: card
        required property var modelData
        required property int index

        readonly property bool chosen: index === root.selected
        readonly property var handle: {
          var all = Hyprland.toplevels.values
          for (var i = 0; i < all.length; i++)
            if (String(all[i].address).replace(/^0x/, "") === modelData.address) return all[i].wayland
          return null
        }
        readonly property var entry: handle && root.dock ? root.dock.entryForAppId(handle.appId) : null
        readonly property var app: handle ? { key: entry ? entry.id : handle.appId } : null
        readonly property real aspect: modelData.place ? modelData.place.w / modelData.place.h
          : picture.sourceSize.height > 0 ? picture.sourceSize.width / picture.sourceSize.height : 1.6
        readonly property var spot: ScatterModel.fitted(overlay.slots[index] || { x: 0, y: 0, w: 1, h: 1 }, aspect, overlay.bar)
        readonly property var from: modelData.place || spot
        readonly property var goal: chosen && root.landingPlace ? root.landingPlace : spot
        readonly property real away: chosen ? overlay.land : 0

        function between(key) {
          var there = from[key] + (spot[key] - from[key]) * overlay.spread
          return there + (goal[key] - there) * away
        }

        x: between("x")
        y: between("y")
        width: between("w")
        height: between("h")
        // The window in use starts on top, as it was.
        z: chosen ? 2 : index === 0 ? 1 : 0
        opacity: (modelData.place ? 1 : overlay.spread) * (chosen ? 1 : 1 - overlay.land)
        scale: chosen && !root.landing ? 1.04 : 1
        Behavior on scale {
          NumberAnimation {
            duration: Style.duration(120)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }

        Rectangle {
          visible: card.chosen
          x: -Style.space(5)
          y: -overlay.bar - Style.space(5)
          width: card.width + Style.space(10)
          height: card.height + overlay.bar + Style.space(10)
          radius: Style.cornerRadius + (Style.cornerRadius > 0 ? Style.space(5) : 0)
          color: "transparent"
          border.width: Style.space(3)
          border.color: Commons.Color.accent
          opacity: overlay.spread * (1 - overlay.land)
        }

        Rectangle {
          id: titlebar
          y: -overlay.bar
          width: card.width
          height: overlay.bar
          topLeftRadius: Style.cornerRadius
          topRightRadius: Style.cornerRadius
          color: card.chosen ? Commons.Color.accent : Qt.tint(Commons.Color.background, Util.alpha(Commons.Color.foreground, 0.14))
          opacity: overlay.spread * (1 - overlay.land)
          readonly property color ink: card.chosen ? Commons.Color.background : Commons.Color.foreground

          MatchedIcon {
            id: appIcon
            x: Style.spacing.sm
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(16)
            height: width
            side: width * 2
            source: card.app && root.dock ? root.dock.iconFor(card.app) : ""
            matched: !!card.app && !!root.dock && root.dock.iconMatchedFor(card.app)
            matcher: root.dock && root.dock.appLibrary ? root.dock.appLibrary.iconMatcher : null
          }

          Text {
            anchors.left: appIcon.right
            anchors.leftMargin: Style.spacing.sm
            anchors.right: number.left
            anchors.rightMargin: Style.spacing.sm
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: card.entry && root.dock ? root.dock.nameFor(card.app) : card.handle ? card.handle.title : ""
            color: titlebar.ink
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          Text {
            id: number
            anchors.right: parent.right
            anchors.rightMargin: Style.spacing.sm
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: card.index < 9 ? card.index + 1 : ""
            color: titlebar.ink
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
        }

        Rectangle {
          anchors.fill: parent
          visible: !picture.hasContent
          color: Commons.Color.menu.background

          MatchedIcon {
            anchors.centerIn: parent
            width: Math.min(parent.height / 2, Style.space(64))
            height: width
            side: width * 2
            source: appIcon.source
            matched: appIcon.matched
            matcher: appIcon.matcher
          }
        }

        ScreencopyView {
          id: picture
          anchors.fill: parent
          captureSource: card.handle
          live: card.chosen
        }

        Rectangle {
          x: -root.borderSize
          y: -root.borderSize - overlay.bar * overlay.spread * (1 - overlay.land)
          width: card.width + root.borderSize * 2
          height: card.height - y + root.borderSize
          radius: Style.cornerRadius > 0 ? Style.cornerRadius + root.borderSize : 0
          color: "transparent"
          border.width: root.borderSize
          border.color: card.chosen ? root.activeBorder : root.inactiveBorder
        }

        // The ones not chosen step back a little.
        Rectangle {
          anchors.fill: parent
          color: Commons.Color.background
          opacity: card.chosen ? 0 : 0.3 * overlay.spread * (1 - overlay.land)
        }
      }
    }

    // The pointer chooses only once it has moved: it may be lying anywhere as
    // the windows come up under it, and where it is said to be shifts meanwhile.
    MouseArea {
      id: mouse
      anchors.fill: parent
      enabled: root.shown && !root.landing
      hoverEnabled: true
      property point start: Qt.point(-1, -1)
      property bool moved: false
      onEnabledChanged: { start = Qt.point(-1, -1); moved = false; wheel = 0 }
      property real wheel: 0

      function at(x, y) {
        for (var i = 0; i < overlay.slots.length; i++) {
          var slot = overlay.slots[i]
          if (Math.abs(x - slot.x) < slot.w / 2 && Math.abs(y - slot.y) < slot.h / 2) return i
        }
        return -1
      }

      onPositionChanged: function(event) {
        if (overlay.spread < 1) return
        if (start.x < 0) start = Qt.point(event.x, event.y)
        if (Math.abs(event.x - start.x) + Math.abs(event.y - start.y) > 6) moved = true
        var index = moved ? at(event.x, event.y) : -1
        if (index >= 0 && index !== root.selected) root.pick(index, false)
      }
      onClicked: function(event) {
        var index = at(event.x, event.y)
        if (index >= 0) root.pick(index, true)
        else Hyprland.dispatch("function() o.scatter.cancel() end")
      }
      onWheel: function(event) {
        wheel += event.angleDelta.y
        if (Math.abs(wheel) < 120) return
        Hyprland.dispatch("function() o.scatter.step(" + (wheel < 0 ? 1 : -1) + ")() end")
        wheel = 0
      }
    }
  }
}
