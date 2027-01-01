pragma ComponentBehavior: Bound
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

  property string reynardPath: Quickshell.env("REYNARD_PATH")
  property var shell: null
  property var manifest: null

  property bool opened: false
  // Closed, and still on her way out: she takes no keys or clicks meanwhile.
  property bool leaving: false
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
  // She is using the mouse or keyboard in the app behind the card.
  property bool typing: false
  // The address of the window that is active behind the card.
  property string front: ""
  // The conversation before `view`: asked, steps, said and note of each.
  property var earlier: []
  // The agents she can think with and their models, once they were asked for.
  property var minds: ({ agents: [] })
  property string mindsWere: ""
  property var chats: []

  // Her socket is not there, or her helper cannot be started.
  property bool off: false
  readonly property string mood: off ? "off" : view.mood || "hello"
  readonly property var question: off ? null : view.question || null
  readonly property var steps: view.steps || []
  // What her hearing is at: "listening", "hearing", "reading" or nothing.
  readonly property string ear: off || !view.ear ? "" : view.ear
  readonly property string earText: view.notice === "waiting" ? I18n.t("jill.waiting")
    : view.notice === "stop-or-go" ? I18n.t("jill.stopOrGo")
    : view.notice === "yes-or-no" ? I18n.t("jill.yesOrNo")
    : view.notice === "use-button" ? I18n.t("jill.useButton")
    : ear === "reading" ? I18n.t("jill.turningOn")
    : ear ? I18n.t("jill.listening") : ""
  readonly property bool busy: mood === "working" || mood === "asking"
  readonly property bool finished: mood === "done" || mood === "stopped" || mood === "trouble"

  readonly property color foreground: Commons.Color.menu.text
  readonly property color quiet: Util.alpha(foreground, 0.62)
  readonly property color panelFill: Util.alpha(foreground, 0.06)
  readonly property string fontFamily: Style.font.menuFamily

  function open(payloadJson) {
    var asked = {}
    try { asked = JSON.parse(payloadJson || "{}") || {} } catch (error) {}
    if (asked.stop) {
      if (root.busy) root.send({ type: "stop" })
      return
    }
    if (asked.talk === "up" || asked.talk === "cancel") {
      root.talk(asked.talk)
      return
    }
    // Her name may be misheard, so it takes the keyboard from nobody.
    var named = asked.talk === "name"
    var fromKey = asked.toggle === true || !!asked.talk && !named
    if (named && !root.opened) root.byName = true
    else if (fromKey) root.byName = false
    if (asked.toggle && root.opened && panel.focused) {
      dismiss()
      return
    }
    // A question that opens the card by itself leaves the keyboard alone, or
    // whatever the user was typing would answer it.
    root.grabs = fromKey || !named && !root.opened && !root.busy
    if (root.grabs) {
      root.holds = false
      root.typing = false
    }
    root.opened = true
    root.wantsHelper = true
    if (root.grabs) Qt.callLater(root.focusCard)
    if (asked.talk) root.talk(asked.talk)
    if (asked.job) root.tell({ type: "take-job", id: asked.job })
  }

  // Opened by her name, and nothing was said since.
  property bool byName: false
  onEarChanged: if (!ear && byName && mood === "hello") dismiss()

  // Tells her helper what the talk key does, or which job to take up, once it
  // is there.
  property var talks: []
  function talk(key) { root.tell({ type: "key", key: key }) }
  function tell(message) {
    root.talks = root.talks.concat([message])
    root.sendTalks()
  }
  function sendTalks() {
    if (!helper.connected) return
    for (var i = 0; i < root.talks.length; i++) root.send(root.talks[i])
    root.talks = []
  }

  function close() {
    if (root.opened) root.leaving = panel.shown && !Style.reduceMotion
    root.opened = false
    if (!root.leaving) root.expanded = false
    if (root.ear) root.talk("cancel")
    root.talks = []
    picker.close()
    past.close()
    root.grabs = false
    root.holds = false
    if (!root.busy) root.wantsHelper = false
  }

  function dismiss() {
    close()
    if (root.shell && typeof root.shell.hide === "function") root.shell.hide("reynard.jill")
  }

  function focusCard() {
    if (picker.engaged || past.engaged) return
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

  // The list needs the larger card to open in, and that to have opened.
  property bool picking: false
  function pickMind() {
    if (root.off) return
    root.send({ type: "minds" })
    root.expanded = true
    root.picking = true
    if (card.grown === 1) openPicker()
  }

  function openPicker() {
    if (!root.picking) return
    root.picking = false
    picker.open()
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
    else if (root.ear) root.talk("cancel")
    else if (root.expanded) root.expanded = false
    else dismiss()
  }

  // Hidden until her circle can come in on its own.
  onOpenedChanged: {
    if (helper.connected) root.send({ type: "card", open: opened })
    entrance.stop()
    if (!opened) {
      if (leaving) exit.restart()
      return
    }
    front = Hyprland.activeToplevel ? Hyprland.activeToplevel.address : ""
    if (leaving) {
      // Called back on her way out: she turns round where she is.
      exit.stop()
      leaving = false
      entrance.restart()
      return
    }
    card.opacity = 0
    card.out = 0
    pop.xScale = 0.86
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

  // She has the mouse and keyboard until this goes.
  Variants {
    model: root.view.hands === true && root.busy ? Quickshell.screens : []

    PanelWindow {
      id: border
      required property var modelData
      screen: modelData
      anchors { top: true; bottom: true; left: true; right: true }
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      mask: Region {}
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "reynard-jill-border"
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      Component.onCompleted: ClickAreas.add(border, "reynard-jill-border", () => [])
      Component.onDestruction: ClickAreas.remove(border)

      Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: Style.space(3)
        border.color: Commons.Color.accent
      }
    }
  }

  onMoodChanged: {
    if (mood !== "working") typing = false
    // Closed on her while she worked: come back with the answer.
    if (!opened && (mood === "asking" || finished)) opened = true
    if (opened && panel.focused) Qt.callLater(focusCard)
  }

  Socket {
    id: helper
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/reynard-jill.sock"
    connected: false
    parser: SplitParser {
      onRead: function(line) {
        try {
          var message = JSON.parse(line)
          if (message.type === "view") root.view = message
          else if (message.type === "earlier") root.earlier = message.turns
          else if (message.type === "minds") {
            // Only what is new, or an open list would be built again under the user.
            if (line !== root.mindsWere) root.minds = message
            root.mindsWere = line
          } else if (message.type === "chats") {
            root.chats = message.chats
            past.open()
          }
          else if (message.type === "pick") root.pickMind()
          else if (message.type === "areas") root.send({ type: "areas", layers: ClickAreas.all() })
          else if (message.type === "hands") {
            if (message.on) {
              handsOff.stop()
              root.typing = true
              root.grabs = root.holds = false
            } else handsOff.restart()
          }
        } catch (error) {
          console.warn("jill: unreadable message from the helper")
        }
      }
    }
    onConnectedChanged: {
      if (connected) {
        root.off = false
        root.send({ type: "watch" })
        root.send({ type: "card", open: root.opened })
        root.sendTalks()
      } else if (root.wantsHelper) {
        // It ended on its own. Its socket starts a new one, once.
        root.view = { mood: "hello", mind: root.view.mind }
        root.earlier = []
        again.restart()
      }
    }
    onError: if (!connected) root.off = root.wantsHelper
  }

  // Another step often follows at once.
  Timer {
    id: handsOff
    interval: 400
    onTriggered: root.typing = false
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
    command: [root.reynardPath + "/bin/reynard-toggle-jill", "on"]
    onExited: {
      helper.connected = root.wantsHelper
      Qt.callLater(root.focusCard)
    }
  }

  // The answer has been there a while and the user has gone back to work.
  Timer {
    interval: 20000
    running: root.opened && root.finished && !root.ear && !root.view.speaking && !panel.focused && !hover.hovered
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

    visible: root.opened || root.leaving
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
    // While she uses the mouse, clicks go through to what is under her.
    readonly property bool clickable: root.opened && !root.typing
    mask: Region {
      Region { item: panel.clickable ? face : null; shape: RegionShape.Ellipse }
      Region { item: panel.clickable ? words : null }
    }
    Component.onCompleted: ClickAreas.add(panel, "reynard-jill", () => panel.clickable ? [face, words] : [])
    Component.onDestruction: ClickAreas.remove(panel)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "reynard-jill"
    WlrLayershell.keyboardFocus: !root.opened || root.typing ? WlrKeyboardFocus.None : root.grabs ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

    Card {
      id: card
      expanded: root.expanded
      small: panel.small
      large: panel.large
      onGrownChanged: if (grown === 1) root.openPicker()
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
        PropertyAction { target: figure; property: "act"; value: root.mood === "off" ? "" : "pushing" }
        ParallelAnimation {
          NumberAnimation { target: card; property: "opacity"; to: 1; duration: Style.duration(90); easing.type: Easing.OutCubic }
          NumberAnimation { target: pop; property: "xScale"; to: 1; duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
        }
        ParallelAnimation {
          NumberAnimation { target: card; property: "out"; to: 1; duration: Style.duration(380); easing.type: Easing.Bezier; easing.bezierCurve: [0.3, 0.1, 0.2, 1.07, 1, 1] }
          SequentialAnimation {
            PauseAnimation { duration: Style.duration(150) }
            NumberAnimation { target: keys; property: "opacity"; to: 1; duration: Style.duration(180); easing.type: Easing.OutCubic }
          }
        }
        PropertyAction { target: figure; property: "act"; value: "" }
      }
      // The same backwards: she pulls the sheet in, waves, and is gone.
      SequentialAnimation {
        id: exit
        PropertyAction { target: figure; property: "act"; value: root.mood === "off" ? "" : "pulling" }
        ParallelAnimation {
          NumberAnimation { target: keys; property: "opacity"; to: 0; duration: Style.duration(90); easing.type: Easing.OutCubic }
          SequentialAnimation {
            PauseAnimation { duration: Style.duration(60) }
            NumberAnimation { target: card; property: "out"; to: 0; duration: Style.duration(260); easing.type: Easing.Bezier; easing.bezierCurve: [0.3, 0, 0.1, 1, 1, 1] }
          }
        }
        PropertyAction { target: figure; property: "act"; value: root.mood === "off" ? "" : "bye" }
        PauseAnimation { duration: Style.duration(root.mood === "off" ? 0 : 600) }
        ParallelAnimation {
          NumberAnimation { target: card; property: "opacity"; to: 0; duration: Style.duration(90); easing.type: Easing.OutCubic }
          NumberAnimation { target: pop; property: "xScale"; to: 0.86; duration: Style.duration(90); easing.type: Easing.OutCubic }
        }
        ScriptAction {
          script: {
            root.leaving = false
            root.expanded = false
            figure.act = ""
          }
        }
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
          // What she does as the card comes and goes, over her mood.
          property string act: ""
          live: root.opened || root.leaving
          pose: act ? act : root.mood === "off" ? "resting"
            : root.mood === "asking" ? "asking"
            : root.mood === "working" ? (root.view.said ? "speaking" : "working")
            : root.view.speaking && root.ear !== "hearing" ? "speaking"
            : root.ear ? "listening"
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
          // The message box is this far from the card's edge on every side, and
          // the words above it start where the words in it do.
          readonly property real margin: Style.space(root.expanded ? 14 : 10)
          readonly property real indent: Style.space(root.expanded ? 16 : 13)
          x: card.sheet.x + margin
          y: card.sheet.y + margin
          width: card.sheet.width - margin * 2
          height: card.sheet.height - margin * 2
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
            // In line with the button that sends.
            anchors.rightMargin: foot.inset + (foot.tile - width) / 2
            anchors.top: parent.top
            anchors.topMargin: Style.space(root.expanded ? 8 : 6)
          }

          // Everything above the text box scrolls in what is left.
          Flickable {
            id: page
            anchors.left: parent.left
            anchors.leftMargin: keys.indent
            anchors.right: parent.right
            anchors.rightMargin: root.expanded ? 0 : root.off ? keys.indent : foot.inset * 2 + foot.tile
            anchors.top: parent.top
            // Below her circle in the larger card, or words would slide under it.
            anchors.topMargin: root.expanded ? face.height + Style.space(8) - keys.y : Style.space(8)
            anchors.bottom: foot.top
            anchors.bottomMargin: Style.space(root.expanded ? 14 : 7)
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
            // In the middle of the card's own margin, and only while the user is at
            // the words. The whole margin takes the pointer.
            ScrollBar.vertical: ScrollBar {
              id: bar
              parent: keys
              anchors.left: parent.right
              // Set here, or the Qt style in use brings its own.
              width: keys.margin
              anchors.top: page.top
              anchors.bottom: page.bottom
              topPadding: 0
              bottomPadding: 0
              leftPadding: 0
              rightPadding: 0
              policy: ScrollBar.AlwaysOn
              visible: opacity > 0
              opacity: page.overflows && (active || hovered || overPage.hovered) ? 1 : 0
              Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
              background: null
              contentItem: Item {
                Rectangle {
                  readonly property bool wide: bar.pressed || bar.hovered
                  anchors.horizontalCenter: parent.horizontalCenter
                  width: Style.space(wide ? 4 : 2)
                  height: parent.height
                  radius: Math.min(width / 2, Style.cornerRadius)
                  color: Util.alpha(root.foreground, bar.pressed ? 0.55 : wide ? 0.4 : 0.25)
                  Behavior on width { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                }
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
                    text: !root.question ? "" : root.view.notice && !root.expanded ? root.earText : root.question.why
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
                    text: !root.question ? "" : root.ear && root.expanded ? (root.question.note + "\n" + (root.view.notice ? root.earText : I18n.t("jill.sayYes"))).trim() : root.question.note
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

          // Her message box. In the large card the words have a line of their
          // own above the buttons; the small one has room for a single line.
          Rectangle {
            id: foot
            readonly property bool roomy: root.expanded && input.visible
            readonly property real inset: Style.space(root.expanded ? 9 : 6)
            readonly property real tile: Style.space(root.expanded ? 30 : 28)
            readonly property real listBottom: height - inset - tile - Style.space(6)
            readonly property real listHeight: Math.min(Style.space(330), y + listBottom)
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: tile + inset * 2 + (roomy ? input.height + Style.space(20) : 0)
            radius: Style.cornerRadius
            color: root.off ? "transparent" : Util.alpha(root.foreground, 0.07)
            border.width: root.off ? 0 : 1
            border.color: Util.alpha(root.foreground, input.activeFocus ? 0.2 : 0.12)
            Behavior on border.color { ColorAnimation { duration: Style.duration(120) } }

            TextField {
              id: input
              visible: !root.question && !root.off
              readOnly: root.busy
              x: foot.roomy ? keys.indent : fresh.x + fresh.width + Style.space(10)
              y: foot.roomy ? Style.space(14) : (foot.height - height) / 2
              width: (foot.roomy ? foot.width - keys.indent : inputEnd.x - Style.space(8)) - x
              font.family: root.fontFamily
              font.pixelSize: root.expanded ? Style.font.title : Style.font.subtitle
              leftPadding: 0
              rightPadding: 0
              verticalPadding: Style.space(2)
              background: null
              placeholderTextColor: Util.alpha(root.foreground, root.earText ? 0.85 : 0.45)
              maximumLength: 4000
              placeholderText: root.earText ? root.earText : root.busy ? I18n.t("jill.escStops") : panel.focused || root.leaving ? I18n.t("jill.typeHere") : I18n.t("jill.keyHint")
              onAccepted: root.ask(text)
              Keys.onPressed: function(event) { event.accepted = root.resizeKey(event) }
              Keys.onEscapePressed: root.back()
            }

            Row {
              id: choices
              visible: root.question !== null
              x: foot.inset
              y: foot.inset
              spacing: Style.space(root.expanded ? 6 : 4)
              Repeater {
                id: answers
                model: root.question ? root.question.choices : []
                BoxButton {
                  required property var modelData
                  required property int index
                  solid: index === 0
                  // The box is theirs alone, so they share all of it.
                  width: (foot.width - foot.inset * 2 - choices.spacing * (answers.count - 1)) / answers.count
                  text: modelData.id === "task" ? I18n.t("jill.allowTask") : modelData.id === "no" ? I18n.t("jill.refuse")
                    : root.question && root.question.choices.length > 2 ? I18n.t("jill.allowStep") : I18n.t("jill.allowOnce")
                  onClicked: root.answer(modelData.id)
                }
              }
            }

            Row {
              id: inputEnd
              visible: !root.question
              anchors.right: parent.right
              anchors.rightMargin: root.off ? 0 : foot.inset
              anchors.bottom: parent.bottom
              anchors.bottomMargin: foot.inset
              spacing: Style.space(root.expanded ? 6 : 4)

              Row {
                id: actions
                spacing: Style.space(4)
                Repeater {
                  model: root.mood === "off" ? (turnOn.running ? [] : ["turnOn", "notNow"])
                    : root.finished && root.view.undo ? ["undo"] : []
                  ActionButton {
                    required property string modelData
                    action: modelData
                    solid: modelData === "turnOn"
                    text: ({ turnOn: I18n.t("jill.turnOn"), notNow: I18n.t("jill.notNow"), undo: I18n.t("jill.undo") })[modelData]
                  }
                }
              }

              BoxButton {
                visible: !root.off
                width: foot.tile
                solid: root.ear !== ""
                iconText: String.fromCodePoint(root.ear ? 0xF036C : 0xF036E)
                iconSize: Style.font.subtitle
                tooltipText: root.ear ? I18n.t("jill.micOff") : I18n.t("jill.micOn")
                onClicked: root.talk(root.ear ? "cancel" : "tap")
              }

              // Which agent and model she thinks with, and how hard.
              BoxButton {
                id: mind
                readonly property string effort: root.view.effort ? " · " + picker.effortName(root.view.effort) : ""
                visible: root.expanded && !root.off
                enabled: !root.busy
                hasCursor: picker.engaged
                text: root.view.mind ? root.view.mind + effort : I18n.t("jill.chooseMind")
                iconText: picker.logo(root.view.agent)
                iconFontFamily: "reynard"
                iconSize: Style.font.subtitle
                tooltipText: picker.engaged ? "" : I18n.t("jill.mindHint")
                onClicked: picker.engaged ? picker.close() : root.pickMind()
              }

              // Sends, and stops her while she works.
              ActionButton {
                id: go
                visible: input.visible
                enabled: root.busy || input.text.trim() !== ""
                opacity: enabled ? 1 : 0.45
                solid: true
                width: height
                horizontalPadding: 0
                iconText: String.fromCodePoint(root.busy ? 0xF04DB : 0xF005D)
                tooltipText: root.busy ? I18n.t("jill.stop") : I18n.t("jill.send")
                action: root.busy ? "stop" : "ask"
              }
            }

            // After Undo for the keyboard: it is the one that clears the card.
            ActionButton {
              id: fresh
              visible: input.visible
              enabled: root.finished
              opacity: enabled ? 1 : 0.4
              x: foot.inset
              anchors.bottom: parent.bottom
              anchors.bottomMargin: foot.inset
              width: height
              horizontalPadding: 0
              iconText: String.fromCodePoint(0xF0415)
              tooltipText: I18n.t("jill.newConversation")
              action: "new"
            }

            BoxButton {
              id: older
              visible: root.expanded && input.visible
              enabled: !root.busy
              opacity: enabled ? 1 : 0.4
              x: fresh.x + fresh.width + Style.space(6)
              anchors.bottom: parent.bottom
              anchors.bottomMargin: foot.inset
              width: height
              horizontalPadding: 0
              hasCursor: past.engaged
              iconText: String.fromCodePoint(0xF02DA)
              tooltipText: past.engaged ? "" : I18n.t("jill.pastChats")
              onClicked: past.engaged ? past.close() : root.send({ type: "chats" })
            }

            // Both lists stand on the buttons and span the words above.
            Minds {
              id: picker
              x: foot.width - width - foot.inset
              y: foot.listBottom - height
              width: Math.min(foot.width - foot.inset * 2, Style.space(640))
              height: foot.listHeight
              minds: root.minds
              foreground: root.foreground
              fontFamily: root.fontFamily
              onChosen: (agent, model, effort) => root.send({ type: "think", agent: agent, model: model, effort: effort })
              onEngagedChanged: if (!engaged) Qt.callLater(root.focusCard)
            }
            Chats {
              id: past
              x: foot.inset
              y: foot.listBottom - height
              width: Math.min(foot.width - foot.inset * 2, Style.space(560))
              height: foot.listHeight
              chats: root.chats
              current: root.view.chat || 0
              foreground: root.foreground
              fontFamily: root.fontFamily
              onChosen: chat => root.send({ type: "open", id: chat })
              onEngagedChanged: if (!engaged) Qt.callLater(root.focusCard)
            }
          }
        }
      }
    }
  }

  // The buttons in her box, each in one of its own. Only the one that matters
  // most is solid.
  component BoxButton: Button {
    property bool solid: false
    focusable: true
    height: foot.tile
    verticalPadding: 0
    horizontalPadding: Style.space(10)
    fontFamily: root.fontFamily
    fontSize: Style.font.body
    // On the solid one a ring in the accent would not show.
    accent: solid ? root.foreground : Commons.Color.accent
    foreground: solid ? Commons.Color.menu.background : activeFocus ? Commons.Color.accent : hot ? root.foreground : Util.alpha(root.foreground, 0.75)
    color: solid ? (hot ? Qt.lighter(Commons.Color.accent, 1.15) : Commons.Color.accent)
      : Util.alpha(root.foreground, hot || activeFocus ? 0.17 : 0.09)
    borderSpec: activeFocus ? _focusBorderSpec : Border.none()
  }

  component ActionButton: BoxButton {
    property string action: ""
    onClicked: {
      if (action === "turnOn") turnOn.running = true
      else if (action === "notNow") root.dismiss()
      else if (action === "ask") root.ask(input.text)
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
        id: stepRow
        required property var modelData
        spacing: Style.space(10)
        width: turnItem.width

        Text {
          id: stateMark
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(18)
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: String.fromCodePoint(stepRow.modelData.state === "done" ? 0xF012C : stepRow.modelData.state === "running" ? 0xF0142 : 0xF0156)
          color: stepRow.modelData.state === "done" ? Commons.Color.accent : stepRow.modelData.state === "running" ? root.foreground : Commons.Color.urgent
          font.family: root.fontFamily
          font.pixelSize: Style.font.title
        }
        Label {
          width: parent.width - stateMark.width - parent.spacing
          text: stepRow.modelData.why
          color: stepRow.modelData.state === "running" ? root.foreground : root.quiet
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
    var buttons = [...row.children, mind, go, fresh, older].filter(b => b.visible && b.enabled && b.focusable)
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
