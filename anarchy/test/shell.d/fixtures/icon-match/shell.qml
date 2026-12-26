import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.services

// Draws each icon of $ICON_MATCH_NAMES with MatchedIcon and saves the picture.
ShellRoot {
  id: root

  readonly property string dir: Quickshell.env("ICON_MATCH_DIR")
  readonly property var names: Quickshell.env("ICON_MATCH_NAMES").split(" ")
  readonly property int side: Number(Quickshell.env("ICON_MATCH_SIDE"))
  property int at: 0

  function save() {
    var name = names[at]
    icon.grabToImage(function(image) {
      image.saveToFile(root.dir + "/shader-" + name + ".png")
      root.at++
      if (root.at >= root.names.length) result.setText(JSON.stringify({ ok: true }))
    }, Qt.size(icon.width, icon.height))
  }

  FileView {
    id: result
    path: Quickshell.env("ANARCHY_QML_TEST_RESULT")
  }

  IconMatch { id: matcher }

  FloatingWindow {
    visible: true
    implicitWidth: 200
    implicitHeight: 200
    color: "transparent"

    MatchedIcon {
      id: icon
      width: root.side / Screen.devicePixelRatio
      height: width
      side: root.side
      matcher: matcher
      matched: true
      source: root.at < root.names.length ? "file://" + root.dir + "/" + root.names[root.at] + ".png" : ""
      onDrawnChanged: if (drawn) settle.restart()
    }

    // A frame for the shader to draw in.
    Timer {
      id: settle
      interval: 100
      onTriggered: root.save()
    }
  }
}
