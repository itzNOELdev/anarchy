import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Jill's card. What it shows comes whole from her helper (`jill daemon`, the
// jill/ folder of the repository), and it is the one place that can answer her
// questions: the helper takes answers from the desktop's shell only.
Item {
  id: root

  property string anarchyPath: Quickshell.env("ANARCHY_PATH")
  property var shell: null
  property var manifest: null

  property bool opened: false
  property bool wantsHelper: false
  // Her last message: mood, asked, steps, question, said, note, undo.
  property var view: ({ mood: "hello" })
  // The card takes the keyboard when the user opens it, and lets it go once
  // she has something to do, so they can carry on in their app meanwhile.
  property bool grabs: false

  // Her socket is not there, or her helper cannot be started.
  property bool off: false
  readonly property string mood: off ? "off" : view.mood || "hello"
  readonly property var question: off ? null : view.question || null
  readonly property var steps: view.steps || []
  readonly property bool busy: mood === "working" || mood === "asking"
  readonly property bool finished: mood === "done" || mood === "stopped" || mood === "trouble"

  readonly property color foreground: Commons.Color.menu.text
  readonly property color quiet: Util.alpha(foreground, 0.62)
  readonly property color panelFill: Util.alpha(foreground, 0.06)
  readonly property string fontFamily: Style.font.menuFamily

  function open(payloadJson) {
    var fromKey = String(payloadJson || "").indexOf("toggle") >= 0
    if (fromKey && root.opened && panel.focused) {
      dismiss()
      return
    }
    // A question that opens the card by itself leaves the keyboard alone, or
    // whatever the user was typing would answer it.
    root.grabs = fromKey || !root.opened && !root.busy
    root.opened = true
    root.wantsHelper = true
    if (root.grabs) Qt.callLater(root.focusCard)
  }

  function close() {
    root.opened = false
    root.grabs = false
    if (!root.busy) root.wantsHelper = false
  }

  function dismiss() {
    close()
    if (root.shell && typeof root.shell.hide === "function") root.shell.hide("anarchy.jill")
  }

  function focusCard() {
    if (root.mood === "hello" || root.finished) input.forceActiveFocus()
    else keys.forceActiveFocus()
  }

  function send(message) {
    helper.write(JSON.stringify(message) + "\n")
    helper.flush()
  }

  function ask(text) {
    if (!text.trim() || !helper.connected) return
    root.send({ type: "ask", text: text.trim() })
    input.text = ""
    keys.forceActiveFocus()
    root.grabs = false
  }

  function answer(choice) {
    if (root.question) root.send({ type: "answer", id: root.question.id, choice: choice })
  }

  function back() {
    if (root.mood === "asking") answer("no")
    else if (root.mood === "working") send({ type: "stop" })
    else dismiss()
  }

  onMoodChanged: {
    // Closed on her while she worked: come back with the answer.
    if (!opened && (mood === "asking" || finished)) opened = true
    if (opened && panel.focused) Qt.callLater(focusCard)
  }

  Socket {
    id: helper
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/anarchy-jill.sock"
    connected: false
    parser: SplitParser {
      onRead: function(line) {
        try {
          var message = JSON.parse(line)
          if (message.type === "view") root.view = message
        } catch (error) {
          console.warn("jill: unreadable message from the helper")
        }
      }
    }
    onConnectedChanged: {
      if (connected) {
        root.off = false
        root.send({ type: "watch" })
      } else if (root.wantsHelper) {
        // It ended on its own. Its socket starts a new one, once.
        root.view = { mood: "hello" }
        again.restart()
      }
    }
    onError: if (!connected) root.off = root.wantsHelper
  }

  Timer {
    id: again
    interval: 300
    onTriggered: helper.connected = root.wantsHelper
  }

  // The helper leaves when nobody needs it, and its socket starts it again.
  onWantsHelperChanged: helper.connected = wantsHelper

  Process {
    id: turnOn
    command: [root.anarchyPath + "/bin/anarchy-toggle-jill", "on"]
    onExited: {
      helper.connected = root.wantsHelper
      Qt.callLater(root.focusCard)
    }
  }

  // The answer has been there a while and the user has gone back to work.
  Timer {
    interval: 20000
    running: root.opened && root.finished && !panel.focused && !hover.hovered
    onTriggered: root.dismiss()
  }

  PanelWindow {
    id: panel

    readonly property bool focused: keys.Window.active
    property bool shown: false

    visible: root.opened
    onBackingWindowVisibleChanged: shown = backingWindowVisible
    anchors.bottom: true
    margins.bottom: Style.space(67)
    implicitWidth: Style.space(640)
    // Tall enough for the most it shows; the card grows inside it, because
    // resizing the window would show the card in the wrong place for a frame.
    implicitHeight: Style.space(560)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region { item: card }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "anarchy-jill"
    WlrLayershell.keyboardFocus: root.grabs ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

    BorderSurface {
      id: card
      anchors.bottom: parent.bottom
      width: parent.width
      height: Math.min(parent.height, Math.max(Style.space(236), content.implicitHeight + Style.space(28) * 2))
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))
      clip: true

      scale: panel.shown ? 1 : Style.closedScale
      Behavior on scale {
        enabled: root.opened
        NumberAnimation {
          duration: Style.duration(Style.openDuration)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }
      Behavior on height {
        enabled: panel.shown
        NumberAnimation {
          duration: Style.duration(160)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }

      HoverHandler { id: hover }

      Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.back()
        Keys.onPressed: function(event) {
          // Arrows and Tab reach the buttons; nothing else answers for them.
          if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab || event.key === Qt.Key_Down) event.accepted = root.stepButton(1)
          else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || event.key === Qt.Key_Up) event.accepted = root.stepButton(-1)
        }

        Figure {
          id: figure
          x: Style.space(14)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(220)
          height: width
          live: root.opened
          pose: root.mood === "off" ? "resting"
            : root.mood === "asking" ? "asking"
            : root.mood === "working" ? (root.view.said ? "speaking" : "working")
            : root.mood === "stopped" || root.mood === "trouble" ? "sorry"
            : root.mood === "done" ? "ready" : "hello"
        }

        Column {
          id: content
          anchors.left: figure.right
          anchors.leftMargin: Style.space(12)
          anchors.right: parent.right
          anchors.rightMargin: Style.space(28)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(12)

          Label {
            text: root.mood === "asking" ? I18n.t("jill.asksFirst") : I18n.t("jill.name")
            color: root.mood === "asking" && figure.colors ? figure.colors.tag : root.mood === "trouble" ? Commons.Color.urgent : Commons.Color.accent
          }

          // What was asked, while she works on it.
          Label {
            visible: root.mood === "working" && !root.view.said
            text: root.view.asked || ""
            size: Style.font.heading
            color: root.foreground
            maximumLineCount: 3
          }

          // What she says: the greeting, the answer, or why she can't.
          Flickable {
            visible: speech.text !== ""
            width: parent.width
            height: Math.min(speech.implicitHeight, Style.space(240))
            contentHeight: speech.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Label {
              id: speech
              color: root.foreground
              size: Style.font.heading
              maximumLineCount: 400
              text: {
                if (root.mood === "off") return turnOn.running ? I18n.t("jill.turningOn") : I18n.t("jill.off")
                if (root.mood === "hello") return I18n.t("jill.hello")
                if (root.mood === "stopped") return I18n.t("jill.stopped")
                return root.mood === "asking" ? "" : root.view.said || ""
              }
            }
          }

          // The last few steps, while there is something to follow, and after
          // that only what did not go as asked.
          Column {
            width: parent.width
            spacing: Style.space(7)
            visible: shownSteps.count > 0 && root.mood !== "asking"

            Repeater {
              id: shownSteps
              model: root.off ? [] : root.finished ? root.steps.filter(s => s.state !== "done").slice(-4) : root.steps.slice(-4)

              Row {
                required property var modelData
                spacing: Style.space(10)
                width: parent.width

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(18)
                  horizontalAlignment: Text.AlignHCenter
                  textFormat: Text.PlainText
                  text: String.fromCodePoint(modelData.state === "done" ? 0xF012C : modelData.state === "running" ? 0xF0142 : 0xF0156)
                  color: modelData.state === "done" ? Commons.Color.accent : modelData.state === "running" ? root.foreground : Commons.Color.urgent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.title
                }
                Label {
                  width: parent.width - Style.space(28)
                  text: modelData.why
                  color: modelData.state === "running" ? root.foreground : root.quiet
                  maximumLineCount: 1
                }
              }
            }
          }

          // Her question, with exactly what would run.
          Column {
            visible: root.question !== null
            width: parent.width
            spacing: Style.space(10)

            Label {
              text: root.question ? root.question.title : ""
              size: Style.font.heading
              color: root.foreground
            }
            Label {
              visible: text !== ""
              text: root.question ? root.question.why : ""
              color: root.quiet
            }
            Rectangle {
              visible: whatText.text !== ""
              width: parent.width
              height: whatView.height + Style.space(20)
              radius: Math.min(Style.space(4), Style.cornerRadius)
              color: root.panelFill

              Flickable {
                id: whatView
                x: Style.space(12)
                y: Style.space(10)
                width: parent.width - Style.space(24)
                height: Math.min(whatText.implicitHeight, Style.space(180))
                contentHeight: whatText.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Label {
                  id: whatText
                  text: root.question ? root.question.what : ""
                  color: root.foreground
                  wrapMode: Text.WrapAnywhere
                  maximumLineCount: 4000
                }
              }
            }
            // More than fits is said, never left to be noticed.
            Label {
              visible: whatView.contentHeight > whatView.height + 1
              text: I18n.t("jill.scrollForMore")
              color: Commons.Color.urgent
              size: Style.font.bodySmall
            }
            Label {
              visible: text !== ""
              text: root.question ? root.question.note : ""
              color: root.quiet
              size: Style.font.bodySmall
            }
            Flow {
              id: choices
              width: parent.width
              spacing: Style.space(8)
              Repeater {
                model: root.question ? root.question.choices : []
                Button {
                  required property var modelData
                  required property int index
                  focusable: true
                  foreground: activeFocus ? Commons.Color.accent : root.foreground
                  bordered: true
                  selected: index === 0
                  horizontalPadding: Style.space(9)
                  text: modelData.id === "task" ? I18n.t("jill.allowTask") : modelData.id === "no" ? I18n.t("jill.refuse")
                    : root.question && root.question.choices.length > 2 ? I18n.t("jill.allowStep") : I18n.t("jill.allowOnce")
                  onClicked: root.answer(modelData.id)
                }
              }
            }
          }

          Label {
            visible: root.finished && text !== ""
            text: root.view.note || ""
            color: Commons.Color.urgent
            size: Style.font.bodySmall
          }

          TextField {
            id: input
            visible: !root.busy && !root.off
            width: parent.width
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
            verticalPadding: Style.space(10)
            horizontalPadding: Style.space(14)
            maximumLength: 4000
            placeholderText: I18n.t("jill.typeHere")
            onAccepted: root.ask(text)
            Keys.onEscapePressed: root.back()
          }

          Row {
            id: actions
            visible: actionButtons.count > 0
            spacing: Style.space(10)
            Repeater {
              id: actionButtons
              model: {
                if (root.mood === "off") return turnOn.running ? [] : ["turnOn", "notNow"]
                if (root.mood === "working") return ["stop"]
                if (root.finished) return root.view.undo ? ["undo", "fresh"] : ["fresh"]
                return []
              }
              Button {
                required property string modelData
                focusable: true
                foreground: activeFocus ? Commons.Color.accent : root.foreground
                bordered: true
                text: ({
                  turnOn: I18n.t("jill.turnOn"), notNow: I18n.t("jill.notNow"), stop: I18n.t("jill.stop"),
                  undo: I18n.t("jill.undo"), fresh: I18n.t("jill.newConversation")
                })[modelData]
                onClicked: {
                  if (modelData === "turnOn") turnOn.running = true
                  else if (modelData === "notNow") root.dismiss()
                  else if (modelData === "fresh") root.send({ type: "new" })
                  else root.send({ type: modelData })
                  if (modelData === "fresh") Qt.callLater(root.focusCard)
                }
              }
            }
          }

          Label {
            text: !panel.focused ? I18n.t("jill.keyHint")
              : root.mood === "asking" ? I18n.t("jill.escRefuses")
              : root.mood === "working" ? I18n.t("jill.escStops")
              : root.mood === "off" ? I18n.t("jill.escCloses")
              : I18n.t("jill.enterSends")
            color: Util.alpha(root.foreground, 0.5)
            size: Style.font.bodySmall
          }
        }
      }
    }
  }

  // Moves the keyboard between the buttons on the card.
  function stepButton(by) {
    var row = root.question ? choices : actions
    var buttons = []
    for (var i = 0; i < row.children.length; i++)
      if (row.visible && row.children[i].focusable) buttons.push(row.children[i])
    if (!buttons.length) return false
    var at = buttons.findIndex(b => b.activeFocus)
    buttons[at < 0 ? (by > 0 ? 0 : buttons.length - 1) : (at + by + buttons.length) % buttons.length].forceActiveFocus()
    return true
  }

  component Label: Text {
    property real size: Style.font.subtitle
    width: parent ? parent.width : implicitWidth
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    elide: Text.ElideRight
    maximumLineCount: 8
    lineHeight: 1.15
    font.family: root.fontFamily
    font.pixelSize: size
  }
}
