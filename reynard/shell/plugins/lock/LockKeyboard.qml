pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import Quickshell.Io
import "../bar/widgets/KeyboardLayoutModel.js" as KeyboardLayoutModel
import "LockModel.js" as LockModel

// The keyboard as the lock screen needs it: whether Caps Lock is on, and the
// layouts to choose from. It is made once the lock holds and goes with it, and
// asks Hyprland only when something about the keyboard changed.
Item {
  id: root

  property bool capsLock: false
  property var layouts: []
  property int index: 0
  property var names: ({})
  property var keyboard: null
  property var sharing: []
  property string typedKeyboardName: ""
  property bool again: false

  function refresh() {
    if (devices.running) again = true
    else devices.running = true
  }

  function choose(next) {
    if (next < 0 || next >= layouts.length || next === index) return
    var command = LockModel.switchCommand(sharing, next)
    if (command === "") return
    index = next
    switcher.command = ["hyprctl", "--batch", command]
    switcher.running = true
  }

  function apply(text) {
    var listed
    try {
      listed = JSON.parse(text).keyboards
    } catch (error) {
      return
    }
    if (!Array.isArray(listed)) return
    var typed = listed.filter(function(k) { return KeyboardLayoutModel.isTypedKeyboard(k.name) })
    var found = KeyboardLayoutModel.selectKeyboard(typed, typedKeyboardName)
    capsLock = typed.some(function(k) { return k.capsLock === true })
    keyboard = found || null
    sharing = found ? listed.filter(function(k) { return String(k.layout) === String(found.layout) }).map(function(k) { return String(k.name || "") }) : []
    layouts = LockModel.layoutList(found, names)
    index = found && found.active_layout_index || 0
    if (layouts.length > 1 && !namer.done) namer.running = true
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event || event.name !== "activelayout") return
      var name = KeyboardLayoutModel.eventKeyboardName(event)
      if (name) root.typedKeyboardName = name
      root.refresh()
    }
  }

  Process {
    id: devices
    command: ["hyprctl", "-j", "devices"]
    stdout: StdioCollector { id: deviceText; waitForEnd: true }
    onExited: {
      root.apply(deviceText.text)
      if (root.again) {
        root.again = false
        running = true
      }
    }
  }

  // Says "German" for "de". Only a keyboard with a choice needs it.
  Process {
    id: namer
    property bool done: false
    command: ["xkbcli", "list", "--load-exotic"]
    stdout: StdioCollector { id: nameText; waitForEnd: true }
    onExited: {
      done = true
      root.names = LockModel.layoutNames(nameText.text)
      root.layouts = LockModel.layoutList(root.keyboard, root.names)
    }
  }

  Process {
    id: switcher
    onExited: root.refresh()
  }

  Component.onCompleted: refresh()
}
