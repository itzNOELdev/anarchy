pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "areas.js" as Areas

// Makes a set of areas for the Zones layout, starting from the one in use. A
// click splits an area, a line is dragged, and what is saved is one of your own
// sets in ~/.config/reynard/zones, written by reynard-hyprland-workspace-zones.
Item {
  id: root

  property bool shown: false
  property var insets: [0, 0, 0, 0]
  property var areas: []
  property var undone: []
  property var past: []
  property bool upright: false
  // The set of your own being changed, and every other one there is.
  property string editing: ""
  property var ownNames: []
  property var readyNames: []
  property bool sure: false
  property string problem: ""

  function open(insets, key) {
    Commons.ZoneSets.reload()
    var all = Commons.ZoneSets.all
    var set = all.find(set => set.key === key) || all[0]
    root.readyNames = all.filter(set => !set.own).map(set => set.key)
    root.ownNames = all.filter(set => set.own).map(set => set.key)
    root.editing = set.own ? set.name : ""
    root.insets = insets
    root.areas = Areas.parse(set.areas)
    root.past = []
    root.undone = []
    root.upright = false
    root.sure = false
    root.problem = ""
    name.text = root.editing
    root.shown = true
  }

  function close() {
    root.shown = false
  }

  function change(next) {
    if (!next || next === root.areas) return
    root.past = root.past.concat([root.areas])
    root.undone = []
    root.areas = next
  }

  function undo() {
    if (!root.past.length) return
    root.undone = root.undone.concat([root.areas])
    root.areas = root.past[root.past.length - 1]
    root.past = root.past.slice(0, -1)
  }

  function redo() {
    if (!root.undone.length) return
    root.past = root.past.concat([root.areas])
    root.areas = root.undone[root.undone.length - 1]
    root.undone = root.undone.slice(0, -1)
  }

  function save() {
    var called = name.text.trim()
    if (!called) root.problem = Commons.I18n.t("zones.needsName")
    else if (/[|,;"\\\[\]]/.test(called)) root.problem = Commons.I18n.t("zones.badName")
    else if (root.readyNames.indexOf(called.toLowerCase()) >= 0) root.problem = Commons.I18n.t("zones.readyMade").arg(called)
    else {
      Quickshell.execDetached(["reynard-hyprland-workspace-zones", "--save", called, Areas.format(root.upright ? Areas.flip(root.areas) : root.areas)])
      root.close()
      return
    }
    name.forceActiveFocus()
  }

  OverlayWindow {
    id: overlay
    shown: root.shown
    WlrLayershell.namespace: "reynard-zones-editor"
    onContentRevealedChanged: {
      if (!contentRevealed) return
      if (height > width !== root.upright) {
        root.upright = height > width
        root.areas = Areas.flip(root.areas)
      }
      keys.forceActiveFocus()
    }

    Rectangle {
      anchors.fill: parent
      color: Util.alpha(Commons.Color.background, 0.72)
    }

    FocusScope {
      id: keys
      anchors.fill: parent
      focus: true
      Keys.onPressed: event => {
        var ctrl = event.modifiers & Qt.ControlModifier
        if (event.key === Qt.Key_Escape) root.close()
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.save()
        else if (ctrl && event.key === Qt.Key_Z && event.modifiers & Qt.ShiftModifier) root.redo()
        else if (ctrl && event.key === Qt.Key_Z) root.undo()
        else if (event.key === Qt.Key_Shift) mouse.across = true
        else return
        event.accepted = true
      }
      Keys.onReleased: event => { if (event.key === Qt.Key_Shift) mouse.across = false }

      Item {
        id: field
        x: root.insets[0]
        y: root.insets[1]
        width: parent.width - root.insets[0] - root.insets[2]
        height: parent.height - root.insets[1] - root.insets[3]
        readonly property int inset: Style.space(5)

        Repeater {
          model: root.areas.length

          Rectangle {
            id: areaBox
            required property int index
            readonly property var area: root.areas[index] || ({ x: 0, y: 0, w: 0, h: 0, over: false })
            readonly property bool hot: mouse.index === index && !mouse.line

            z: area.over ? 2 : 1
            x: area.x * field.width + field.inset
            y: area.y * field.height + field.inset
            width: area.w * field.width - field.inset * 2
            height: area.h * field.height - field.inset * 2
            radius: Style.cornerRadius
            color: Commons.Color.menu.background
            opacity: area.over ? 1 : 0.9
            border.width: area.over ? 2 : Style.spacing.hairline
            border.color: hot || area.over ? Commons.Color.accent : Commons.Color.menu.border

            Rectangle {
              visible: areaBox.hot
              anchors.fill: parent
              anchors.margins: parent.border.width
              radius: Math.max(0, parent.radius - parent.border.width)
              color: Commons.Color.menu.selectedBackground
            }

            // New windows take the areas in this order.
            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: areaBox.index + 1
              color: Commons.Color.menu.text
              opacity: 0.7
              font.family: Style.font.family
              font.pixelSize: Style.space(34)
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              y: parent.height / 2 + Style.space(24)
              textFormat: Text.PlainText
              text: Math.round(areaBox.area.w * 100) + " × " + Math.round(areaBox.area.h * 100) + " %"
              color: Commons.Color.menu.text
              opacity: 0.5
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }

            // The corner a small one is sized by.
            Rectangle {
              visible: areaBox.area.over
              anchors { right: parent.right; bottom: parent.bottom; margins: Style.space(6) }
              width: Style.space(10)
              height: width
              radius: Math.min(Style.cornerRadius, Style.space(3))
              color: Commons.Color.accent
            }
          }
        }

        // Where a click would split, or the line that would be dragged.
        Rectangle {
          readonly property var line: mouse.line || mouse.cut
          visible: !!line && !bar.hovered
          z: 3
          color: Commons.Color.accent
          opacity: mouse.line ? 1 : 0.6
          radius: 1
          x: !line ? 0 : line.axis === "x" ? line.at * field.width - 1.5 : line.from * field.width + field.inset
          y: !line ? 0 : line.axis === "y" ? line.at * field.height - 1.5 : line.from * field.height + field.inset
          width: !line ? 0 : line.axis === "x" ? 3 : (line.to - line.from) * field.width - field.inset * 2
          height: !line ? 0 : line.axis === "y" ? 3 : (line.to - line.from) * field.height - field.inset * 2
        }

        MouseArea {
          id: mouse
          anchors.fill: parent
          z: 4
          hoverEnabled: true

          property bool across: false
          property int index: -1
          property var line: null
          property var cut: null
          // What is being dragged, and the areas as they were.
          property var grab: null

          readonly property real reachX: Style.space(9) / Math.max(1, width)
          readonly property real reachY: Style.space(9) / Math.max(1, height)
          readonly property bool atCorner: {
            var area = root.areas[index]
            return !!area && area.over && !line && mouseX / width > area.x + area.w - reachX * 3 && mouseY / height > area.y + area.h - reachY * 3
          }

          cursorShape: line ? (line.axis === "x" ? Qt.SplitHCursor : Qt.SplitVCursor)
            : atCorner ? Qt.SizeFDiagCursor
            : root.areas[index] && root.areas[index].over ? Qt.SizeAllCursor
            : cut ? Qt.CrossCursor : Qt.ArrowCursor

          function look() {
            if (grab) return
            var x = mouseX / width, y = mouseY / height
            var found = -1
            root.areas.forEach((area, at) => {
              if (x >= area.x && x <= area.x + area.w && y >= area.y && y <= area.y + area.h && (found < 0 || area.over)) found = at
            })
            var area = containsMouse ? root.areas[found] : null
            index = area ? found : -1
            line = area && !area.over ? Areas.lineAt(root.areas, x, y, reachX, reachY) : null
            cut = null
            if (!area || area.over || line) return
            // Along its shorter side, or the other way with Shift.
            var wide = area.w * width >= area.h * height
            var axis = wide !== across ? "x" : "y"
            if (!Areas.canSplit(root.areas, found, axis)) return
            var at = Areas.snap(root.areas, axis, axis === "x" ? x : y, axis === "x" ? reachX : reachY, area)
            var size = axis === "x" ? area.w : area.h
            var start = axis === "x" ? area.x : area.y
            at = Math.max(start + Areas.SMALLEST, Math.min(start + size - Areas.SMALLEST, at))
            cut = axis === "x" ? { axis: axis, at: at, from: area.y, to: area.y + area.h } : { axis: axis, at: at, from: area.x, to: area.x + area.w }
          }

          onAcrossChanged: look()
          onContainsMouseChanged: look()
          Connections {
            target: root
            function onAreasChanged() { mouse.look() }
          }

          onPressed: event => {
            keys.forceActiveFocus()
            root.sure = false
            look()
            var area = root.areas[index]
            if (line) grab = { line: line, areas: root.areas }
            else if (area && area.over) grab = { over: index, areas: root.areas, corner: atCorner, x: event.x / width - area.x, y: event.y / height - area.y,
              right: area.x + area.w - event.x / width, bottom: area.y + area.h - event.y / height }
          }
          onPositionChanged: event => {
            mouse.across = !!(event.modifiers & Qt.ShiftModifier)
            var x = event.x / width, y = event.y / height
            if (!grab) look()
            else if (grab.line) {
              const axis = grab.line.axis
              const others = grab.areas.filter((area, at) => grab.line.after.indexOf(at) < 0)
              root.areas = Areas.moveLine(grab.areas, grab.line, Areas.snap(others, axis, axis === "x" ? x : y, axis === "x" ? reachX : reachY, null))
              const moved = root.areas[grab.line.after[0]]
              line = Object.assign({}, grab.line, { at: axis === "x" ? moved.x : moved.y })
            } else if (grab.corner) root.areas = Areas.sizeOver(grab.areas, grab.over, x + grab.right, y + grab.bottom)
            else root.areas = Areas.moveOver(grab.areas, grab.over, x - grab.x, y - grab.y)
          }
          onReleased: {
            if (grab) {
              const before = grab.areas
              grab = null
              if (Areas.format(before) !== Areas.format(root.areas)) {
                root.past = root.past.concat([before])
                root.undone = []
              }
              look()
            } else if (cut && containsMouse) root.change(Areas.split(root.areas, index, cut.axis, cut.at))
          }
          onCanceled: {
            if (grab) root.areas = grab.areas
            grab = null
          }
        }

        // Over the pointer's layer, so that they are clicked and not split.
        Repeater {
          model: root.areas.length

          PanelActionButton {
            required property int index
            readonly property var area: root.areas[index] || ({ x: 0, y: 0, w: 0, h: 0, over: false })
            readonly property bool possible: root.areas.length > 1 && !!Areas.without(root.areas, index)

            z: area.over ? 6 : 5
            visible: possible && !mouse.grab
            x: (area.x + area.w) * field.width - field.inset - width - Style.space(6)
            y: area.y * field.height + field.inset + Style.space(6)
            iconText: "󰅖"
            foreground: Commons.Color.menu.text
            onClicked: root.change(Areas.without(root.areas, index))
          }
        }
      }

      // The name and the buttons. In the way of an area below, it is dragged off.
      Rectangle {
        id: bar
        readonly property bool hovered: barHover.hovered
        x: Math.round((parent.width - width) / 2)
        y: parent.height - height - root.insets[3] - Style.space(28)
        width: column.width + Style.space(28)
        height: column.height + Style.space(24)
        radius: Style.cornerRadius
        color: Commons.Color.menu.background
        border.width: Style.spacing.hairline
        border.color: Commons.Color.menu.border
        scale: overlay.entranceScale

        HoverHandler { id: barHover }
        MouseArea { anchors.fill: parent; cursorShape: Qt.SizeAllCursor; drag.target: bar }

        Column {
          id: column
          x: Style.space(14)
          y: Style.space(12)
          spacing: Style.space(10)

          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: root.problem || Commons.I18n.t("zones.hint")
            color: root.problem ? Commons.Color.accent : Commons.Color.menu.text
            opacity: root.problem ? 1 : 0.7
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Style.space(8)

            TextField {
              id: name
              width: Style.space(190)
              maximumLength: 24
              foreground: Commons.Color.menu.text
              placeholderText: Commons.I18n.t("zones.name")
              onTextChanged: { root.problem = ""; root.sure = false }
              Keys.onEscapePressed: root.close()
              Keys.onReturnPressed: root.save()
              Keys.onEnterPressed: root.save()
            }
            Button {
              text: root.ownNames.indexOf(name.text.trim().toLowerCase()) >= 0 ? Commons.I18n.t("zones.replace") : Commons.I18n.t("zones.save")
              foreground: Commons.Color.menu.text
              bordered: true
              active: true
              onClicked: root.save()
            }
            Button {
              text: Commons.I18n.t("zones.addSmall")
              foreground: Commons.Color.menu.text
              bordered: true
              enabled: root.areas.length < Areas.MOST
              onClicked: root.change(Areas.addOver(root.areas))
            }
            Button {
              text: Commons.I18n.t("zones.startOver")
              foreground: Commons.Color.menu.text
              bordered: true
              onClicked: root.change(Areas.parse("0,0,1,1"))
            }
            Button {
              visible: !!root.editing
              text: root.sure ? Commons.I18n.t("zones.deleteSure") : Commons.I18n.t("zones.delete")
              foreground: Commons.Color.menu.text
              bordered: true
              onClicked: {
                if (!root.sure) {
                  root.sure = true
                  return
                }
                Quickshell.execDetached(["reynard-hyprland-workspace-zones", "--remove", root.editing])
                root.close()
              }
            }
            Button {
              text: Commons.I18n.t("zones.cancel")
              foreground: Commons.Color.menu.text
              bordered: true
              onClicked: root.close()
            }
          }
        }
      }
    }
  }
}
