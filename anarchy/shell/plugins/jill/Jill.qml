import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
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
  // The larger card, with the whole conversation in it.
  property bool expanded: false
  property bool wantsHelper: false
  // Her last message: mood, asked, steps, question, said, note, undo.
  property var view: ({ mood: "hello" })
  // The card takes the keyboard outright when the user opens it, for as long as
  // the compositor needs to hand it over. After that it only holds on to it, or
  // the app under the mouse would have it back, and lets go the moment the user
  // clicks elsewhere or another window comes to the front.
  property bool grabs: false
  property bool holds: false
  // The address of the window that is active behind the card.
  property string front: ""
  // The conversation before `view`: asked, steps, said and note of each.
  property var earlier: []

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
    if (root.grabs) root.holds = false
    root.opened = true
    root.wantsHelper = true
    if (root.grabs) Qt.callLater(root.focusCard)
  }

  function close() {
    root.opened = false
    root.expanded = false
    root.grabs = false
    root.holds = false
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
    if (!text.trim() || !helper.connected || root.busy) return
    root.send({ type: "ask", text: text.trim() })
    input.text = ""
    keys.forceActiveFocus()
  }

  function answer(choice) {
    if (root.question) root.send({ type: "answer", id: root.question.id, choice: choice })
  }

  function resize() {
    if (root.off) return
    root.expanded = !root.expanded
    Qt.callLater(root.focusCard)
  }

  // Ctrl+E changes the card's size, also while typing.
  function resizeKey(event) {
    if (event.key !== Qt.Key_E || event.modifiers !== Qt.ControlModifier) return false
    root.resize()
    return true
  }

  function back() {
    if (root.mood === "asking") answer("no")
    else if (root.mood === "working") send({ type: "stop" })
    else if (root.expanded) root.expanded = false
    else dismiss()
  }

  // Hidden until her circle can come in on its own.
  onOpenedChanged: {
    entrance.stop()
    if (!opened) return
    front = Hyprland.activeToplevel ? Hyprland.activeToplevel.address : ""
    card.opacity = 0
    card.out = 0
    keys.opacity = 0
  }

  // One after the other: the compositor drops the hold if the keyboard changes
  // hands under it, and the keyboard goes back if nothing holds it.
  Timer {
    interval: 80
    repeat: true
    running: root.grabs && panel.shown
    onTriggered: {
      if (root.holds) root.grabs = false
      else root.holds = true
    }
  }

  HyprlandFocusGrab {
    windows: [panel]
    active: root.holds && panel.shown
    onCleared: root.holds = false
  }

  Connections {
    target: Hyprland
    enabled: root.opened
    function onRawEvent(event) {
      var turned = event.name === "openwindow" || event.name === "workspace" || event.name === "focusedmon"
      // Also sent for a new title of the same window.
      if (event.name === "activewindowv2" && event.data) {
        turned = root.front !== "" && event.data !== root.front
        root.front = event.data
      }
      if (turned && !root.grabs) root.holds = false
    }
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
          else if (message.type === "earlier") root.earlier = message.turns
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
        root.view = { mood: "hello", mind: root.view.mind }
        root.earlier = []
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

    // Both cards have one size on a screen, whatever they show. Larger screens
    // get larger ones, within reason, and none is larger than its screen.
    readonly property real screenWidth: screen ? screen.width : 1600
    readonly property real screenHeight: screen ? screen.height : 1000
    readonly property real fit: Math.max(1, Math.min(1.35, screenWidth / 1600, screenHeight / 1000))
    // The small one is as high as her circle, which is the same in both.
    readonly property size small: Qt.size(Math.min(screenWidth - Style.space(32), Math.round(Style.space(620) * fit)), card.circleRadius * 2)
    readonly property size large: Qt.size(Math.min(screenWidth - Style.space(32), Math.round(Style.space(880) * fit)),
                                          Math.min(screenHeight - Style.space(90), Math.round(Style.space(780) * fit)))

    visible: root.opened
    onBackingWindowVisibleChanged: shown = backingWindowVisible
    // In the corner her circle is on, so she stays put when the card grows.
    anchors.top: true
    anchors.left: true
    margins.top: Style.space(12)
    margins.left: Style.space(16)
    // Room for either card, because resizing the window would show the card in
    // the wrong place for a frame.
    implicitWidth: Math.max(small.width, large.width)
    implicitHeight: Math.max(small.height, large.height)
    color: "transparent"
    exclusiveZone: 0
    mask: Region {
      Region { item: face; shape: RegionShape.Ellipse }
      Region { item: words }
    }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "anarchy-jill"
    WlrLayershell.keyboardFocus: root.grabs ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

    Card {
      id: card
      expanded: root.expanded
      small: panel.small
      large: panel.large
      anchors.fill: parent

      // Her circle comes first, and then she pushes the sheet out of it.
      transform: Scale {
        id: pop
        origin.x: card.circleRadius
        origin.y: card.circleRadius
        yScale: xScale
      }
      // Her colors take a moment the first time, but never hold the card up.
      readonly property bool ready: panel.shown && (figure.colors !== null || late.done)
      onReadyChanged: if (ready) entrance.restart()
      Timer {
        id: late
        property bool done: false
        interval: 250
        running: panel.shown
        onRunningChanged: if (running) done = false
        onTriggered: done = true
      }
      SequentialAnimation {
        id: entrance
        PropertyAction { target: figure; property: "pushing"; value: root.mood !== "off" }
        ParallelAnimation {
          NumberAnimation { target: card; property: "opacity"; to: 1; duration: Style.duration(90); easing.type: Easing.OutCubic }
          NumberAnimation { target: pop; property: "xScale"; from: 0.86; to: 1; duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
        }
        ParallelAnimation {
          NumberAnimation { target: card; property: "out"; from: 0; to: 1; duration: Style.duration(380); easing.type: Easing.Bezier; easing.bezierCurve: [0.3, 0.1, 0.2, 1.07, 1, 1] }
          SequentialAnimation {
            PauseAnimation { duration: Style.duration(150) }
            NumberAnimation { target: keys; property: "opacity"; to: 1; duration: Style.duration(180); easing.type: Easing.OutCubic }
          }
        }
        PropertyAction { target: figure; property: "pushing"; value: false }
      }

      // The words are laid out for the new size at once, and come in while the
      // sheet is still on its way there.
      onExpandedChanged: if (panel.shown && card.out === 1) arrive.restart()
      SequentialAnimation {
        id: arrive
        PropertyAction { target: keys; property: "opacity"; value: 0 }
        PauseAnimation { duration: Style.duration(70) }
        NumberAnimation { target: keys; property: "opacity"; to: 1; duration: Style.duration(170); easing.type: Easing.OutCubic }
      }

      HoverHandler { id: hover }
      // Above everything, so it sees each press, and takes none.
      Item {
        anchors.fill: parent
        z: 1
        PointHandler { onActiveChanged: if (active && !root.grabs) root.holds = true }
      }

      Item {
        id: words
        x: card.sheetNow.x
        y: card.sheetNow.y
        width: card.sheetNow.width
        height: card.sheetNow.height
      }

      Item {
        id: face
        width: card.circleRadius * 2
        height: width

        Figure {
          id: figure
          anchors.centerIn: parent
          width: Math.round(card.circleRadius * 2.1)
          height: width
          property bool pushing: false
          live: root.opened
          pose: pushing ? "pushing" : root.mood === "off" ? "resting"
            : root.mood === "asking" ? "asking"
            : root.mood === "working" ? (root.view.said ? "speaking" : "working")
            : root.mood === "stopped" || root.mood === "trouble" ? "sorry"
            : root.mood === "done" ? "ready" : "hello"
        }
      }

      Item {
        // Crops what the sheet has not reached yet.
        width: words.x + words.width - card.borderWidth
        height: words.y + words.height - card.borderWidth
        clip: card.grown > 0 && card.grown < 1 || card.out !== 1

        Item {
          id: keys
          x: card.sheet.x + Style.space(root.expanded ? 36 : 22)
          width: card.sheet.width - Style.space(root.expanded ? 66 : 42)
          y: card.sheet.y + Style.space(root.expanded ? 28 : 12)
          height: card.sheet.height - Style.space(root.expanded ? 44 : 26)
          focus: true
          Keys.onEscapePressed: root.back()
          Keys.onPressed: function(event) {
            // Arrows and Tab reach the buttons; nothing else answers for them.
            if (root.resizeKey(event)) event.accepted = true
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab || event.key === Qt.Key_Down) event.accepted = root.stepButton(1)
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || event.key === Qt.Key_Up) event.accepted = root.stepButton(-1)
          }

          SizeButton {
            id: sizeButton
            visible: !root.off
            anchors.right: parent.right
            anchors.rightMargin: -Style.space(5)
            anchors.top: parent.top
            anchors.topMargin: -Style.space(root.expanded ? 12 : 2)
          }

          // Everything above the text box scrolls in what is left.
          Flickable {
            id: page
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.rightMargin: root.expanded || root.off ? 0 : sizeButton.width
            anchors.top: parent.top
            // Below her circle in the larger card, or words would slide under it.
            anchors.topMargin: root.expanded ? face.height + Style.space(8) - keys.y : 0
            anchors.bottom: foot.top
            anchors.bottomMargin: Style.space(root.expanded ? 10 : 6)
            contentHeight: talk.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            readonly property bool overflows: contentHeight > height + 1
            readonly property bool moreBelow: contentY + height < contentHeight - (root.question ? 1 : Style.space(8))
            // Where the latest turn starts, or her question: both are read from
            // the top.
            function toLatest() { contentY = Math.max(0, Math.min(latest.y + (root.question ? questionText.y : 0), contentHeight - height)) }
            onHeightChanged: Qt.callLater(toLatest)
            HoverHandler { id: overPage }
            // Beside the words, and only while the user is at them.
            ScrollBar.vertical: ScrollBar {
              id: bar
              parent: keys
              anchors.left: page.right
              anchors.leftMargin: Style.space(root.expanded ? 10 : 4)
              anchors.top: page.top
              anchors.bottom: page.bottom
              padding: 0
              policy: ScrollBar.AlwaysOn
              visible: opacity > 0
              opacity: page.overflows && (active || overPage.hovered) ? 1 : 0
              Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
              background: null
              contentItem: Rectangle {
                implicitWidth: Style.space(4)
                radius: Math.min(width / 2, Style.cornerRadius)
                color: Util.alpha(root.foreground, bar.pressed || bar.hovered ? 0.6 : 0.3)
              }
            }

            Column {
              id: talk
              width: page.width
              spacing: Style.space(20)
              onImplicitHeightChanged: if (root.busy || root.expanded) Qt.callLater(page.toLatest)

              Repeater {
                model: root.expanded && !root.off ? root.earlier : []
                Turn {
                  required property var modelData
                  turn: modelData
                }
              }

              Column {
                id: latest
                width: parent.width
                spacing: Style.space(root.expanded ? 12 : 6)

                Turn {
                  turn: root.view
                  now: true
                  visible: root.expanded || root.mood !== "asking"
                }

                // Her question, with exactly what would run.
                Column {
                  id: questionText
                  visible: root.question !== null
                  width: parent.width
                  spacing: Style.space(root.expanded ? 8 : 5)

                  Label {
                    text: root.question ? root.question.title : ""
                    size: root.expanded ? Style.font.heading : Style.font.title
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
                    height: whatText.implicitHeight + whatText.y * 2
                    radius: Style.cornerRadius
                    color: root.panelFill

                    Label {
                      id: whatText
                      x: Style.space(12)
                      y: Style.space(root.expanded ? 8 : 5)
                      width: parent.width - Style.space(24)
                      text: root.question ? root.question.what : ""
                      color: root.foreground
                      wrapMode: Text.WrapAnywhere
                      maximumLineCount: 4000
                    }
                  }
                  Label {
                    visible: text !== ""
                    text: root.question ? root.question.note : ""
                    color: root.quiet
                    size: Style.font.bodySmall
                  }
                }
              }
            }
          }

          // More than fits is said, never left to be noticed: above all in a
          // question, where it is what the user is about to allow.
          Button {
            visible: page.moreBelow && !root.off
            anchors.right: page.right
            anchors.bottom: page.bottom
            background: Commons.Color.menu.background
            foreground: root.mood === "asking" ? Commons.Color.urgent : root.quiet
            bordered: true
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            iconSize: Style.font.subtitle
            verticalPadding: Style.space(1)
            horizontalPadding: Style.space(6)
            iconText: String.fromCodePoint(0xF0140)
            text: root.mood === "asking" ? I18n.t("jill.moreBelow") : ""
            onClicked: page.contentY = Math.min(page.contentHeight - page.height, page.contentY + page.height * 0.8)
          }

          Item {
            id: foot
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: rows.implicitHeight

            Column {
              id: rows
              width: parent.width

              Flow {
                id: choices
                visible: root.question !== null
                width: parent.width
                spacing: Style.space(root.expanded ? 8 : 6)
                Repeater {
                  model: root.question ? root.question.choices : []
                  Button {
                    required property var modelData
                    required property int index
                    focusable: true
                    foreground: activeFocus ? Commons.Color.accent : root.foreground
                    bordered: true
                    selected: index === 0
                    fontSize: root.expanded ? Style.font.body : Style.font.bodySmall
                    horizontalPadding: Style.space(root.expanded ? 9 : 8)
                    text: modelData.id === "task" ? I18n.t("jill.allowTask") : modelData.id === "no" ? I18n.t("jill.refuse")
                      : root.question && root.question.choices.length > 2 ? I18n.t("jill.allowStep") : I18n.t("jill.allowOnce")
                    onClicked: root.answer(modelData.id)
                  }
                }
              }

              // It stays where it is while she works, with Stop in it.
              TextField {
                id: input
                visible: !root.question && !root.off
                readOnly: root.busy
                width: parent.width
                font.family: root.fontFamily
                font.pixelSize: Style.font.subtitle
                verticalPadding: Style.space(root.expanded ? 10 : 7)
                horizontalPadding: Style.space(11)
                leftPadding: fresh.x + fresh.width + Style.space(6)
                trailingPadding: inputEnd.width + Style.space(14)
                maximumLength: 4000
                placeholderText: root.busy ? I18n.t("jill.escStops") : panel.focused ? I18n.t("jill.typeHere") : I18n.t("jill.keyHint")
                onAccepted: root.ask(text)
                Keys.onPressed: function(event) { event.accepted = root.resizeKey(event) }
                Keys.onEscapePressed: root.back()
              }

              Item {
                visible: root.off
                width: parent.width
                height: Style.space(26)
              }
            }

            Row {
              id: inputEnd
              anchors.right: parent.right
              anchors.rightMargin: root.off ? 0 : Style.space(root.expanded ? 12 : 6)
              anchors.verticalCenter: parent.verticalCenter
              visible: !root.question
              spacing: Style.space(root.expanded ? 12 : 8)

              Row {
                id: actions
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(8)
                Repeater {
                  model: root.mood === "off" ? (turnOn.running ? [] : ["turnOn", "notNow"])
                    : root.mood === "working" ? ["stop"] : root.finished && root.view.undo ? ["undo"] : []
                  ActionButton {
                    required property string modelData
                    action: modelData
                    text: ({ turnOn: I18n.t("jill.turnOn"), notNow: I18n.t("jill.notNow"), stop: I18n.t("jill.stop"), undo: I18n.t("jill.undo") })[modelData]
                  }
                }
              }

              // Which agent and model she thinks with.
              Label {
                visible: root.expanded && text !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: implicitWidth
                wrapMode: Text.NoWrap
                elide: Text.ElideNone
                text: root.view.mind || ""
                size: Style.font.bodySmall
                color: root.quiet
              }
            }

            // After Undo for the keyboard: it is the one that clears the card.
            ActionButton {
              id: fresh
              visible: input.visible
              enabled: root.finished
              opacity: enabled ? 1 : 0.4
              x: Style.space(5)
              anchors.verticalCenter: parent.verticalCenter
              foreground: activeFocus ? Commons.Color.accent : root.quiet
              bordered: false
              verticalPadding: Style.space(3)
              horizontalPadding: Style.space(5)
              iconText: String.fromCodePoint(0xF0415)
              tooltipText: I18n.t("jill.newConversation")
              action: "new"
            }
          }
        }
      }
    }
  }

  component ActionButton: Button {
    property string action: ""
    focusable: true
    foreground: activeFocus ? Commons.Color.accent : root.foreground
    bordered: true
    fontSize: Style.font.bodySmall
    verticalPadding: Style.space(4)
    horizontalPadding: Style.space(9)
    onClicked: {
      if (action === "turnOn") turnOn.running = true
      else if (action === "notNow") root.dismiss()
      else root.send({ type: action })
      // The button may be gone now, and the keyboard with it.
      Qt.callLater(root.focusCard)
    }
  }

  // Between the small card and the one with the whole conversation.
  component SizeButton: Button {
    iconText: String.fromCodePoint(root.expanded ? 0xF0615 : 0xF0616)
    tooltipText: root.expanded ? I18n.t("jill.shrink") : I18n.t("jill.expand")
    foreground: root.quiet
    horizontalPadding: Style.space(5)
    verticalPadding: Style.space(3)
    onClicked: root.resize()
  }

  // One request and what came of it. The small card shows only the latest, and
  // of that only what the user needs next.
  component Turn: Column {
    id: turnItem

    property var turn: ({})
    property bool now: false
    readonly property bool working: now && root.mood === "working"

    width: parent ? parent.width : 0
    spacing: Style.space(root.expanded ? 10 : 5)

    Rectangle {
      visible: root.expanded && askedText.text !== ""
      anchors.right: parent.right
      width: askedText.width + Style.space(28)
      height: askedText.height + Style.space(18)
      radius: Style.cornerRadius
      color: Util.alpha(root.foreground, 0.1)
      Label {
        id: askedText
        x: Style.space(14)
        y: Style.space(9)
        width: Math.min(implicitWidth, turnItem.width * 0.8)
        maximumLineCount: 12
        text: turnItem.turn.asked || ""
        color: root.foreground
      }
    }

    // What was asked, while she works on it.
    Label {
      visible: !root.expanded && turnItem.working && !root.view.said
      text: turnItem.turn.asked || ""
      size: Style.font.title
      color: root.foreground
      maximumLineCount: 1
    }

    // Each step she took; in the small card the last few while she works, and
    // after that only what did not go as asked.
    Repeater {
      model: {
        var steps = turnItem.turn.steps || []
        if (root.off) return []
        if (root.expanded) return steps.slice(-12)
        return turnItem.working ? steps.slice(-3) : steps.filter(s => s.state !== "done").slice(-3)
      }

      Row {
        required property var modelData
        spacing: Style.space(10)
        width: turnItem.width

        Text {
          id: stateMark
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
          width: parent.width - stateMark.width - parent.spacing
          text: modelData.why
          color: modelData.state === "running" ? root.foreground : root.quiet
          maximumLineCount: 1
        }
      }
    }

    // What she says: the greeting, the answer, or why she can't.
    Answer {
      width: parent.width
      visible: text !== ""
      foreground: root.foreground
      fontFamily: root.fontFamily
      text: {
        if (!turnItem.now) return turnItem.turn.said || ""
        if (root.mood === "off") return turnOn.running ? I18n.t("jill.turningOn") : I18n.t("jill.off")
        if (root.mood === "hello") return I18n.t("jill.hello")
        if (root.mood === "stopped") return I18n.t("jill.stopped")
        return root.view.said || ""
      }
    }

    Label {
      visible: text !== "" && (!turnItem.now || root.finished)
      text: turnItem.turn.note || ""
      color: Commons.Color.urgent
      size: Style.font.bodySmall
    }
  }

  // Moves the keyboard between the buttons on the card.
  function stepButton(by) {
    var row = root.question ? choices : actions
    var buttons = [...row.children, fresh].filter(b => b.visible && b.enabled && b.focusable)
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
