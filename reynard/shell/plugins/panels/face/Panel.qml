pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons

// Full-screen face setup: a ferret on a darkened scrim that turns its head as
// the owner turns theirs. It asks for the password, learns the face, tries it
// once and closes by itself. Closing it earlier stops the camera and changes
// nothing. reynard-security-face summons it:
//   reynard-shell shell summon reynard.face
//   reynard-shell shell summon reynard.face '{"add": true, "name": "With glasses"}'
//   reynard-shell shell summon reynard.face '{"try": true}'
//
// For looking at it without a camera or a password (any will do):
//   reynard-shell shell summon reynard.face '{"demo": true}'
Item {
  id: root

  property var shell: null
  property var manifest: null

  property bool opened: false
  // Fades the whole panel, in as it opens and out after the last word.
  property real veil: 0

  NumberAnimation {
    id: fade
    target: root
    property: "veil"
    duration: Style.duration(240)
    easing.type: Easing.OutCubic
    onFinished: if (root.veil === 0) root.dismiss()
  }

  function fadeTo(to) {
    fade.stop()
    fade.to = to
    fade.start()
  }

  function open(payloadJson) {
    var payload = {}
    try { payload = JSON.parse(payloadJson || "{}") || {} } catch (e) {}
    setup.demo = payload.demo === true
    setup.adding = payload.add === true
    setup.onlyTry = payload.try === true
    setup.name = typeof payload.name === "string" ? payload.name.trim() : ""
    root.opened = true
    setup.begin()
    fadeTo(1)
  }

  function close() {
    root.opened = false
    setup.cancel()
    fade.stop()
    root.veil = 0
  }

  function dismiss() {
    if (!root.opened) return
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "reynard.face")
    else close()
  }

  Setup { id: setup }

  PanelWindow {
    id: window

    visible: root.opened
    onVisibleChanged: if (visible) Qt.callLater(view.focusRight)
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "reynard-face"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0, 0, 0, 0.88)
      opacity: root.veil

      // A stray click must not throw away a setup that is going on.
      MouseArea {
        anchors.fill: parent
        onClicked: {
          if (setup.busy) return
          if (setup.phase === "password") view.focusRight()
          else root.fadeTo(0)
        }
      }
    }

    SetupView {
      id: view
      anchors.fill: parent
      ctl: setup
      opacity: root.veil
      onCloseRequested: root.fadeTo(0)
      onSignedOff: if (root.opened) root.fadeTo(0)
    }
  }
}
