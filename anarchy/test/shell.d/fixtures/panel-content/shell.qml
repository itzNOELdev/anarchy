import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui

ShellRoot {
  id: root

  property int built: 0
  property int step: 0
  property string failure: ""

  function check(ok, what) {
    if (!ok && !failure) failure = what
  }

  function finish() {
    result.setText(JSON.stringify({ ok: !failure, failure: failure }))
  }

  PanelWindow {
    id: bar
    anchors { top: true; left: true; right: true }
    implicitHeight: 30
    Item { id: icon; width: 30; height: 30 }
  }

  QtObject {
    id: barApi
    property string position: "top"
    property int barSize: 30
    property var activePopout: null
    property var layoutConfig: null
    function requestPopout(key) { activePopout = key }
    function releasePopout(key) { activePopout = null }
  }

  KeyboardPanel {
    id: panel
    anchorItem: icon
    bar: barApi
    contentKeptFor: 300
    content: Component {
      Item {
        property alias field: input
        implicitHeight: 100
        Component.onCompleted: root.built++
        Item { TextInput { id: input } }
      }
    }
  }

  // Each step has long enough for the close to fade and the content to go.
  Timer {
    interval: 900
    running: true
    repeat: true
    onTriggered: {
      switch (root.step++) {
      case 0:
        root.check(!panel.loadedContent, "nothing is built before the first open")
        panel.open = true
        break
      case 1:
        root.check(!!panel.loadedContent, "an open panel keeps its content")
        panel.open = false
        break
      case 2:
        root.check(!panel.loadedContent, "a closed panel lets its content go")
        panel.open = true
        break
      case 3:
        root.check(!!panel.loadedContent && root.built === 2, "the content is built again on the next open")
        if (panel.loadedContent) panel.loadedContent.field.text = "typed"
        panel.open = false
        break
      case 4:
        root.check(!!panel.loadedContent && panel.loadedContent.field.text === "typed", "typed text survives a close")
        root.finish()
        running = false
        break
      }
    }
  }

  FileView { id: result; path: Quickshell.env("ANARCHY_QML_TEST_RESULT"); blockWrites: true }
}
