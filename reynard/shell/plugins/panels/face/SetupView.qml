pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "SetupModel.js" as Model

// A ferret that turns its head as you turn yours, on a dark scrim, with a line
// under it that says what to do and a smaller one below. Nothing moves when
// the lines change: each has its place.
Item {
  id: view

  required property var ctl

  signal closeRequested()
  signal signedOff()

  // The scrim is near-black whatever the theme, so this palette is fixed.
  readonly property color onScrim: "#ffffff"
  readonly property color onScrimDim: Qt.rgba(1, 1, 1, 0.6)
  readonly property color onScrimUrgent: "#ff6b6b"

  readonly property bool typing: ctl.phase === "password"
  readonly property var pose: Model.pose(ctl.turn)

  function hintText(hint) {
    switch (hint) {
    case "look-straight": return Commons.I18n.t("face.lookStraight")
    case "hold-still": return Commons.I18n.t("face.holdStill")
    case "turn-less": return Commons.I18n.t("face.turnLess")
    case "move-closer":
    case "too-far": return Commons.I18n.t("face.moveCloser")
    case "move-in": return Commons.I18n.t("face.moveIn")
    case "more-light":
    case "too-dark": return Commons.I18n.t("face.moreLight")
    case "one-person":
    case "more-than-one": return Commons.I18n.t("face.onePerson")
    case "open-eyes":
    case "eyes-closed": return Commons.I18n.t("face.openEyes")
    }
    return ""
  }

  readonly property string failureText: {
    switch (ctl.failure) {
    case "camera-missing": return Commons.I18n.t("face.failNoCamera")
    case "camera-busy":
    case "busy": return Commons.I18n.t("face.failCameraBusy")
    case "lid-closed": return Commons.I18n.t("face.failLidClosed")
    case "off": return Commons.I18n.t("face.failOff")
    case "locked-out": return Commons.I18n.t("face.failLockedOut")
    case "password-due": return Commons.I18n.t("face.failPasswordDue")
    case "not-here": return Commons.I18n.t("face.failNotHere")
    case "too-many": return Commons.I18n.t("face.failTooMany")
    case "too-slow": return Commons.I18n.t("face.failTooSlow")
    case "picture": return Commons.I18n.t("face.failPicture")
    case "another": return Commons.I18n.t("face.failAnother")
    }
    return Commons.I18n.t("face.failBroken")
  }

  readonly property string statusText: {
    switch (ctl.phase) {
    case "password":
      if (ctl.adding && ctl.looks.length > 0) return Commons.I18n.t("face.beginAnother")
      return ctl.looks.length > 0 ? Commons.I18n.t("face.beginAgain") : Commons.I18n.t("face.begin")
    case "checking": return Commons.I18n.t("face.checking")
    case "learning": return hintText(ctl.hint) || Commons.I18n.t("face.turnSlowly")
    case "trying": return hintText(ctl.hint) || (ctl.onlyTry ? Commons.I18n.t("face.lookStraight") : Commons.I18n.t("face.trying"))
    case "done": return Commons.I18n.t("face.done")
    case "unsure": return ctl.onlyTry ? Commons.I18n.t("face.unknown") : Commons.I18n.t("face.unsure")
    case "failed": return failureText
    }
    return ""
  }

  readonly property string detailText: {
    switch (ctl.phase) {
    case "password": return ctl.infrared ? Commons.I18n.t("face.aboutInfrared") : Commons.I18n.t("face.aboutWebcam")
    case "checking":
    case "learning": return Commons.I18n.t("face.noPicture")
    case "trying": return Commons.I18n.t("face.justLook")
    case "done": return Commons.I18n.t("face.passwordStays")
    case "unsure": return Commons.I18n.t("face.unsureNext")
    case "failed": return Commons.I18n.t("face.failedNext")
    }
    return ""
  }

  // Tries again after a failure. A finished setup leaves by itself.
  function goOn() {
    if (typing) ctl.submit(password.text)
    else if (ctl.phase === "failed") ctl.begin()
    else if (ctl.phase === "unsure") ctl.tryIt()
  }

  function focusRight() {
    if (typing) password.forceActiveFocus()
    else view.forceActiveFocus()
  }

  onTypingChanged: {
    password.text = ""
    focusRight()
  }

  Connections {
    target: view.ctl
    function onPhaseChanged() {
      if (view.ctl.phase === "done") farewell.restart()
      else farewell.stop()
    }
    function onWrongPasswordChanged() { if (view.ctl.wrongPassword) wrong.restart() }
  }

  // Leaves the result up long enough to read.
  Timer {
    id: farewell
    interval: 2200
    onTriggered: view.signedOff()
  }

  focus: true
  Keys.onEscapePressed: view.closeRequested()
  Keys.onReturnPressed: view.goOn()
  Keys.onEnterPressed: view.goOn()

  Column {
    anchors.centerIn: parent
    spacing: 0

    Ferret {
      anchors.horizontalCenter: parent.horizontalCenter
      width: Math.min(Style.space(360), view.height * 0.5)
      height: width
      live: view.visible
      yaw: view.pose.yaw
      pitch: view.pose.pitch
      ring: view.ctl.ring
      reading: view.typing
      happy: view.ctl.phase === "done"
    }

    Item { width: 1; height: Style.space(30) }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      width: Math.min(view.width - Style.space(48), Style.space(760))
      textFormat: Text.PlainText
      // Hold the line's height while it is empty, so the ferret never shifts.
      text: view.statusText || " "
      color: view.ctl.phase === "failed" ? view.onScrimUrgent : view.onScrim
      font.family: Style.font.family
      font.pixelSize: Style.font.display
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
    }

    Item { width: 1; height: Style.space(10) }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      width: Math.min(view.width - Style.space(48), Style.space(760))
      textFormat: Text.PlainText
      text: view.detailText || " "
      color: view.onScrimDim
      font.family: Style.font.family
      font.pixelSize: Style.font.heading
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
    }

    Item { width: 1; height: Style.space(24) }

    // It keeps its room while it is away, so nothing above it moves.
    Item {
      anchors.horizontalCenter: parent.horizontalCenter
      width: Style.space(320)
      height: Style.space(46)

      Rectangle {
        id: field
        property real shake: 0

        x: shake
        width: parent.width
        height: parent.height
        radius: Style.cornerRadius
        color: Qt.rgba(1, 1, 1, 0.06)
        border.width: Math.max(1, Style.space(1))
        border.color: view.ctl.wrongPassword ? view.onScrimUrgent : Qt.rgba(1, 1, 1, 0.3)
        opacity: view.typing ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: Style.duration(140) } }

        SequentialAnimation {
          id: wrong
          NumberAnimation { target: field; property: "shake"; to: -8; duration: Style.duration(35); easing.type: Easing.OutQuad }
          NumberAnimation { target: field; property: "shake"; to: 8; duration: Style.duration(50); easing.type: Easing.InOutQuad }
          NumberAnimation { target: field; property: "shake"; to: 0; duration: Style.duration(55); easing.type: Easing.OutQuad }
        }

        TextInput {
          id: password
          anchors.fill: parent
          anchors.leftMargin: Style.space(16)
          anchors.rightMargin: Style.space(16)
          horizontalAlignment: TextInput.AlignHCenter
          verticalAlignment: TextInput.AlignVCenter
          clip: true
          echoMode: TextInput.Password
          passwordCharacter: "\u2022"
          enabled: view.typing
          // Not through the words that stand in for the password.
          cursorVisible: activeFocus && text !== ""
          color: view.onScrim
          selectionColor: Qt.rgba(1, 1, 1, 0.3)
          selectedTextColor: view.onScrim
          font.family: Style.font.family
          font.pixelSize: Style.font.heading
          onAccepted: view.goOn()
          Keys.onEscapePressed: view.closeRequested()

          HoverHandler { cursorShape: Qt.IBeamCursor }
        }

        Text {
          anchors.centerIn: parent
          visible: password.text === ""
          textFormat: Text.PlainText
          text: view.ctl.wrongPassword ? Commons.I18n.t("face.wrongPassword") : Commons.I18n.t("face.yourPassword")
          color: view.ctl.wrongPassword ? view.onScrimUrgent : view.onScrimDim
          font.family: Style.font.family
          font.pixelSize: Style.font.heading
        }
      }
    }
  }
}
