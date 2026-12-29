import QtQuick
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The layouts Super + L chooses from. Hyprland has the keys and the choice (default/hypr/layout-picker.lua) and says here what to show, so
// this never takes the keyboard.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property var layouts: ({
    dwindle: { glyph: "\u{F2047}", name: Commons.I18n.t("dock.layoutTiling"), about: Commons.I18n.t("layoutPicker.tiling") },
    floating: { glyph: "\u{F2049}", name: Commons.I18n.t("dock.layoutFloating"), about: Commons.I18n.t("layoutPicker.floating") },
    scrolling: { glyph: "\u{F204B}", name: Commons.I18n.t("dock.layoutScrolling"), about: Commons.I18n.t("layoutPicker.scrolling") },
    orbit: { glyph: "\u{F204D}", name: Commons.I18n.t("dock.layoutOrbit"), about: Commons.I18n.t("layoutPicker.orbit") },
    grid: { glyph: "\u{F204F}", name: Commons.I18n.t("dock.layoutGrid"), about: Commons.I18n.t("layoutPicker.grid") },
    atlas: { glyph: "\u{F2051}", name: Commons.I18n.t("dock.layoutAtlas"), about: Commons.I18n.t("layoutPicker.atlas") },
    canvas: { glyph: "\u{F2053}", name: Commons.I18n.t("dock.layoutCanvas"), about: Commons.I18n.t("layoutPicker.canvas") },
    deck: { glyph: "\u{F2055}", name: Commons.I18n.t("dock.layoutDeck"), about: Commons.I18n.t("layoutPicker.deck") },
    duo: { glyph: "\u{F2057}", name: Commons.I18n.t("dock.layoutDuo"), about: Commons.I18n.t("layoutPicker.duo") },
    zones: { glyph: "\u{F2059}", name: Commons.I18n.t("dock.layoutZones"), about: Commons.I18n.t("layoutPicker.zones") }
  })

  property bool shown: false
  property var modes: []
  // What is asked once Zones, Tiling or Scrolling is chosen: "areas", or the
  // layout with ways to go.
  property string asking: ""
  readonly property bool choosingAreas: asking === "areas"
  readonly property var ways: ({
    dwindle: [
      { areas: "0,0,.5,1 .5,0,.5,.5 .5,.5,.25,.5 .75,.5,.25,.5", name: Commons.I18n.t("layoutPicker.dwindle"), about: Commons.I18n.t("layoutPicker.dwindleAbout") },
      { areas: "0,0,.62,1 .62,0,.38,.34 .62,.34,.38,.33 .62,.67,.38,.33", name: Commons.I18n.t("layoutPicker.master"), about: Commons.I18n.t("layoutPicker.masterAbout") }
    ],
    scrolling: [
      { areas: "0,0,.16,1 .16,0,.68,1 .84,0,.16,1", name: Commons.I18n.t("layoutPicker.sideways"), about: Commons.I18n.t("layoutPicker.sidewaysAbout") },
      { areas: "0,0,1,.2 0,.2,1,.6 0,.8,1,.2", name: Commons.I18n.t("layoutPicker.down"), about: Commons.I18n.t("layoutPicker.downAbout") }
    ]
  })
  readonly property var cells: ways[asking] ? ways[asking] : choosingAreas
    ? Commons.ZoneSets.all.concat([{ glyph: "󰏫", name: Commons.I18n.t("layoutPicker.ownAreas"), about: Commons.I18n.t("layoutPicker.ownAreasAbout") }])
    : modes.map(mode => root.layouts[mode])
  property int selected: 0
  property int start: 0

  function pick(index, done) {
    Hyprland.dispatch("function() o.layout_picker.pick(" + (index + 1) + ", " + !!done + ") end")
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event) return
      // A reload makes Hyprland forget the choice it was in the middle of, and
      // nothing would ever close this again.
      if (String(event.name) === "configreloaded") root.shown = false
      if (String(event.name) !== "custom") return
      var fields = String(event.data || "").split(",")
      if (fields[0] !== "anarchy-layouts") return
      if (fields[1] === "open") {
        root.modes = String(fields[4]).split(";").filter(function(mode) { return !!root.layouts[mode] })
        root.selected = Number(fields[2]) - 1
        root.start = Number(fields[3]) - 1
        root.asking = ""
        root.shown = true
      } else if (fields[1] === "sets" || fields[1] === "ways") {
        if (fields[1] === "sets") Commons.ZoneSets.reload()
        root.asking = fields[1] === "sets" ? "areas" : fields[3]
        root.selected = Number(fields[2]) - 1
        root.start = root.selected
        root.shown = true
      } else if (fields[1] === "select") root.selected = Number(fields[2]) - 1
      else if (fields[1] === "close") root.shown = false
    }
  }

  OverlayWindow {
    id: overlay
    shown: root.shown
    shownKeyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "anarchy-layout-picker"

    // Beside the panel, a click puts back the layout there was.
    MouseArea {
      anchors.fill: parent
      onClicked: Hyprland.dispatch("function() o.layout_picker.cancel() end")
    }

    Rectangle {
      id: panel
      anchors.centerIn: parent
      width: Math.max(grid.width, Style.space(300)) + Style.space(24)
      height: about.y + about.height + Style.space(16)
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      border.width: Style.spacing.hairline
      border.color: Commons.Color.menu.border
      opacity: overlay.contentRevealed ? 1 : 0
      scale: overlay.entranceScale

      // The pointer chooses only once it has moved: the panel may come up
      // under it.
      MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.shown
        property point from: Qt.point(-1, -1)
        onEnabledChanged: from = Qt.point(-1, -1)

        function at(x, y) {
          var spot = mapToItem(grid, x, y)
          var cell = grid.childAt(spot.x, spot.y)
          return cell && cell.index !== undefined ? cell.index : -1
        }

        onPositionChanged: function(event) {
          if (from.x < 0) from = Qt.point(event.x, event.y)
          if (Math.abs(event.x - from.x) + Math.abs(event.y - from.y) < 6) return
          var index = at(event.x, event.y)
          if (index >= 0 && index !== root.selected) root.pick(index, false)
        }
        onClicked: function(event) {
          var index = at(event.x, event.y)
          if (index >= 0) root.pick(index, true)
        }
      }

      Grid {
        id: grid
        anchors.horizontalCenter: parent.horizontalCenter
        y: Style.space(12)
        columns: 5
        spacing: Style.space(6)

        Repeater {
          model: root.cells

          Rectangle {
            id: cell
            required property var modelData
            required property int index
            readonly property bool chosen: index === root.selected

            width: Style.space(96)
            height: Style.space(88)
            radius: Math.min(Style.cornerRadius, Style.space(8))
            color: chosen ? Commons.Color.menu.selectedBackground : "transparent"
            border.width: chosen ? Style.spacing.hairline : 0
            border.color: Commons.Color.accent
            Behavior on color { ColorAnimation { duration: Style.duration(100) } }

            Text {
              x: Style.spacing.sm
              y: Style.spacing.xs
              textFormat: Text.PlainText
              text: cell.index < 9 ? cell.index + 1 : cell.index === 9 ? 0 : ""
              color: Commons.Color.menu.text
              opacity: 0.5
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }

            // The layout there was before, for finding the way back.
            Rectangle {
              visible: cell.index === root.start
              anchors.right: parent.right
              anchors.rightMargin: Style.space(8)
              y: Style.space(8)
              width: Style.space(5)
              height: width
              radius: width / 2
              color: Commons.Color.menu.text
            }

            AreasIcon {
              visible: !!cell.modelData.areas
              areas: cell.modelData.areas || ""
              anchors.horizontalCenter: parent.horizontalCenter
              y: Style.space(22)
              width: Style.space(38)
              height: Style.space(27)
              color: cell.chosen ? Commons.Color.menu.selectedText : Commons.Color.menu.text
            }

            OpticalGlyph {
              visible: !cell.modelData.areas
              anchors.horizontalCenter: parent.horizontalCenter
              y: Style.space(18)
              width: Style.space(34)
              height: width
              paintedSize: root.choosingAreas ? width * 0.75 : width
              fontFamily: root.choosingAreas ? Style.font.family : "anarchy"
              fontSize: width
              text: cell.modelData.glyph || ""
              color: cell.chosen ? Commons.Color.menu.selectedText : Commons.Color.menu.text
            }

            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              width: parent.width - Style.space(8)
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
              anchors.bottom: parent.bottom
              anchors.bottomMargin: Style.space(10)
              textFormat: Text.PlainText
              text: cell.modelData.name
              color: cell.chosen ? Commons.Color.menu.selectedText : Commons.Color.menu.text
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              font.bold: cell.chosen
            }
          }
        }
      }

      Text {
        id: about
        anchors.horizontalCenter: parent.horizontalCenter
        y: grid.y + grid.height + Style.space(14)
        width: panel.width - Style.space(24)
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: root.cells[root.selected] ? root.cells[root.selected].about || root.cells[root.selected].name : ""
        color: Commons.Color.menu.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }
    }
  }
}
