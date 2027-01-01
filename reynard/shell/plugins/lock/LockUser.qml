pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "LockModel.js" as LockModel

// Whose lock screen this is: the picture of the account, as Settings and other
// desktops set it, or the first letter of the name, with the name below.
Item {
  id: root

  // How wide the picture is drawn, and in which of PersonPicture's shapes.
  property real size: 100
  property string shape: "theme"
  // The size of the name, and how far it stands from the picture.
  property int nameSize: Math.round(Style.font.heading * 1.1)
  property real gap: 10
  // How much of the name shows: it goes with the password.
  property real named: 1
  readonly property string user: Quickshell.env("USER") || ""
  property string name: user
  property bool looked: false
  property string picture: ""

  width: Math.max(size, label.implicitWidth)
  height: size + gap + label.implicitHeight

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

  PersonPicture {
    width: root.size
    height: root.size
    anchors.horizontalCenter: parent.horizontalCenter
    shape: root.shape
    corner: Style.cornerRadius
    ink: Commons.Color.lock.text
    paper: Util.alpha(Commons.Color.background, 0.72)
    family: Style.font.family
    letter: Array.from(root.name)[0] ? Array.from(root.name)[0].toUpperCase() : ""
    lettered: root.looked && face.status !== Image.Loading
    ready: face.status === Image.Ready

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

  Text {
    id: label
    objectName: "lockName"
    textFormat: Text.PlainText
    y: root.size + root.gap
    opacity: root.named
    anchors.horizontalCenter: parent.horizontalCenter
    text: root.name
    color: Commons.Color.lock.text
    font.family: Style.font.family
    font.pixelSize: root.nameSize
    font.weight: Font.DemiBold
  }
}
