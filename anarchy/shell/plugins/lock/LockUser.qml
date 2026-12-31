import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "LockModel.js" as LockModel

// Whose lock screen this is: the picture of the account, as Settings and other
// desktops set it, or the first letter of the name, with the name below.
Item {
  id: root

  // How wide the picture is drawn, and the widest it gets.
  property real size: 100
  property real full: size
  // How much of the name shows: it goes with the password.
  property real named: 1
  readonly property string user: Quickshell.env("USER") || ""
  property string name: user
  property bool looked: false
  property string picture: ""

  width: Math.max(size, label.implicitWidth)
  height: size + 10 + label.implicitHeight

  // The accounts service keeps both. A picture nobody set is still named, so
  // it is only told of when it can be read.
  Process {
    running: true
    command: ["bash", "-c", "mapfile -t said < <(busctl --timeout=3 --json=short get-property org.freedesktop.Accounts \"/org/freedesktop/Accounts/User$UID\" org.freedesktop.Accounts.User RealName IconFile 2>/dev/null | jq -r '.data | gsub(\"\\n\"; \" \")'); printf '%s\n' \"${said[0]-}\"; [[ -f ${said[1]-} && -r ${said[1]} ]] && printf '%s\n' \"${said[1]}\""]
    stdout: StdioCollector { id: said; waitForEnd: true }
    onExited: {
      var lines = String(said.text || "").split("\n")
      root.name = LockModel.hintText(lines[0]) || root.user
      root.picture = lines[1] ? Util.fileUrl(lines[1]) : ""
      root.looked = true
    }
  }

  // Laid out at its largest and scaled, so growing draws nothing anew.
  Item {
    width: root.full
    height: root.full
    x: (root.width - width) / 2
    transformOrigin: Item.Top
    scale: root.size / root.full

    Rectangle {
      anchors.fill: parent
      radius: width / 2
      antialiasing: true
      color: Util.alpha(Commons.Color.background, 0.72)
      border.width: 2
      border.color: Util.alpha(Commons.Color.lock.text, 0.25)
    }

    Text {
      objectName: "lockLetter"
      textFormat: Text.PlainText
      anchors.centerIn: parent
      opacity: root.looked && face.status !== Image.Ready && face.status !== Image.Loading ? 1 : 0
      text: Array.from(root.name)[0] ? Array.from(root.name)[0].toUpperCase() : ""
      color: Commons.Color.lock.text
      font.family: Style.font.family
      font.pixelSize: Math.round(root.full * 0.44)
      renderType: Text.QtRendering
    }

    ClippingRectangle {
      anchors.fill: parent
      radius: width / 2
      color: "transparent"
      opacity: face.status === Image.Ready ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

      SizedImage {
        id: face
        objectName: "lockFace"
        anchors.fill: parent
        crop: true
        // The service keeps every picture under the same name.
        cache: false
        url: root.picture
      }
    }
  }

  Text {
    id: label
    objectName: "lockName"
    textFormat: Text.PlainText
    y: root.size + 10
    opacity: root.named
    anchors.horizontalCenter: parent.horizontalCenter
    text: root.name
    color: Commons.Color.lock.text
    font.family: Style.font.family
    font.pixelSize: Math.round(Style.font.heading * 1.1)
  }
}
