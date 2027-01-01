pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Ui

// The hotkey being pressed, for whoever is watching a recording or a shared
// screen. Hyprland reports them while `reynard toggle visible-hotkeys` is on
// (default/hypr/visible-hotkeys.lua).
Item {
  id: root

  property var shell: null
  property var manifest: null

  property var keys: []
  property bool pressed: false
  property bool shown: false
  // The part of the screen being recorded, in the coordinates of all screens.
  property var region: null

  function readRegion() {
    regionFile.reload()
    var numbers = String(regionFile.text() || "").match(/^(\d+)x(\d+)\+(-?\d+)\+(-?\d+)/)
    region = numbers ? { width: +numbers[1], height: +numbers[2], x: +numbers[3], y: +numbers[4] } : null
  }

  FileView {
    id: regionFile
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/reynard-screenrecord-region"
    blockLoading: true
    printErrors: false
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event) return
      var name = String(event.name)
      // The newest surface is the one on top, and Super + Space has just opened the menu.
      if (name === "openlayer" && root.shown && String(event.data) !== "reynard-hotkeys") overlay.remap()
      if (name !== "custom") return
      var fields = String(event.data || "").split(",")
      if (fields[0] !== "reynard-hotkey") return
      root.pressed = fields.length > 1
      if (root.pressed) {
        if (!root.shown) root.readRegion()
        root.keys = fields.slice(1)
        root.shown = true
      }
      linger.restart()
    }
  }

  // Also while they are held, as Hyprland may never tell of them being let go.
  Timer {
    id: linger
    interval: 1500
    onTriggered: root.shown = false
  }

  OverlayWindow {
    id: overlay
    shown: root.shown || caps.opacity > 0
    shownKeyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "reynard-hotkeys"
    mask: Region {}

    Row {
      id: caps

      // What is recorded of this screen, or all of it.
      readonly property rect stage: {
        var area = root.region
        var screen = overlay.screen
        if (!area || !screen) return Qt.rect(0, 0, overlay.width, overlay.height)
        var left = Math.max(0, area.x - screen.x), top = Math.max(0, area.y - screen.y)
        var right = Math.min(overlay.width, area.x - screen.x + area.width), bottom = Math.min(overlay.height, area.y - screen.y + area.height)
        return right > left && bottom > top ? Qt.rect(left, top, right - left, bottom - top) : Qt.rect(0, 0, overlay.width, overlay.height)
      }
      readonly property real size: Math.min(Style.space(68), stage.width / 9, stage.height / 6)

      x: Math.round(stage.x + (stage.width - width) / 2)
      // Clear of the volume display on a whole screen.
      y: Math.round(stage.y + stage.height - height - Math.min(Style.space(150), stage.height * 0.1))
      spacing: Math.round(size * 0.14)
      opacity: root.shown && overlay.contentRevealed ? 1 : 0

      Behavior on opacity {
        id: fading
        NumberAnimation { duration: Style.duration(fading.targetValue === 1 ? Style.openDuration : Style.closeDuration); easing.type: Easing.OutCubic }
      }

      Repeater {
        model: root.keys
        KeyCap {
          required property string modelData
          name: modelData
          size: caps.size
          pressed: root.pressed
        }
      }
    }
  }
}
