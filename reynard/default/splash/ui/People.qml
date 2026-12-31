import QtQuick
import Quickshell

// Who can sign in, where the boot splash had its logo: the one the password is
// for in the middle, over the field, by their picture and name, and the others
// beside them. A click, or Left and Right (Splash.qml), brings another there.
Item {
  id: people

  required property var list
  required property int current
  required property var colors
  required property string family

  readonly property int full: 100
  readonly property int small: 64

  signal picked(int index)

  height: full + 60

  // Where along the list the middle is, on its way there while it moves.
  property real at: current
  property bool settled: false
  Behavior on at {
    enabled: people.settled
    NumberAnimation {
      duration: 260
      easing.type: Easing.OutCubic
    }
  }

  Repeater {
    model: people.list

    Item {
      id: person

      required property var modelData
      required property int index

      readonly property real away: index - people.at
      readonly property real near: Math.max(0, 1 - Math.abs(away))
      readonly property real across: Math.abs(away) <= 1 ? away * 140 : Math.sign(away) * (140 + (Math.abs(away) - 1) * 128)
      // Long lists go out at the edges rather than being cut there.
      readonly property real room: Math.max(0, Math.min(1, (people.width / 2 - 70 - Math.abs(across)) / 60))

      width: 128
      height: people.height
      x: people.width / 2 + across - width / 2
      opacity: room * ((hover.containsMouse ? 0.8 : 0.5) + (hover.containsMouse ? 0.2 : 0.5) * near)
      visible: opacity > 0

      // Drawn at its largest and scaled, so moving draws nothing anew.
      Item {
        width: people.full
        height: people.full
        anchors.horizontalCenter: parent.horizontalCenter
        scale: (people.small + (people.full - people.small) * person.near) / people.full

        // The lock screen's, from where the shell has it.
        Loader {
          id: portrait
          anchors.fill: parent
          source: "file://" + Quickshell.shellDir + "/../../../shell/Ui/PersonPicture.qml"
        }
        Binding { target: portrait.item; property: "shape"; value: /^shape=(\w+)$/m.exec(person.modelData.colors)?.[1] ?? "theme"; when: portrait.item }
        Binding { target: portrait.item; property: "corner"; value: Number(/^corner=(\d+)$/m.exec(person.modelData.colors)?.[1] ?? 0); when: portrait.item }
        Binding { target: portrait.item; property: "ink"; value: people.colors.foreground; when: portrait.item }
        Binding { target: portrait.item; property: "paper"; value: Qt.tint(people.colors.background, Qt.alpha(people.colors.foreground, 0.1)); when: portrait.item }
        Binding { target: portrait.item; property: "family"; value: people.family; when: portrait.item }
        Binding { target: portrait.item; property: "letter"; value: ([...person.modelData.name][0] || "").toUpperCase(); when: portrait.item }
        Binding {
          target: portrait.item
          property: "source"
          value: person.modelData.picture ? "file://" + person.modelData.picture.split("/").map(encodeURIComponent).join("/") : ""
          when: portrait.item
        }
      }

      Text {
        id: name
        y: people.full + 12
        // The one in the middle has the room for a long one.
        width: Math.min(implicitWidth, 120 + 160 * person.near)
        anchors.horizontalCenter: parent.horizontalCenter
        text: person.modelData.name
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: people.family
        font.pixelSize: 18
        color: people.colors.foreground
      }

      Text {
        y: name.y + name.height + 1
        anchors.horizontalCenter: parent.horizontalCenter
        visible: !!person.modelData.session
        text: "Signed in"
        textFormat: Text.PlainText
        font.family: people.family
        font.pixelSize: 13
        color: Qt.alpha(people.colors.foreground, 0.7)
      }

      MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        onClicked: people.picked(person.index)
      }
    }
  }
}
