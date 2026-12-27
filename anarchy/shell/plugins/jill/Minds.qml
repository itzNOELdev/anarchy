import QtQuick
import QtQuick.Controls as QQC
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Which agent Jill thinks with, and which of its models. The keyboard stays in
// the filter: up and down move through the models, left and right through the
// agents, and Enter chooses.
PhasedPopup {
  id: root

  // As the helper tells it: agent, and agents with id, name, models, model,
  // using, known and trouble.
  property var minds: ({ agents: [] })
  property color foreground: Commons.Color.menu.text
  property string fontFamily: Style.font.menuFamily

  signal chosen(string agent, string model)

  // The same marks the menu uses, from Anarchy's icon font.
  function logo(id) {
    var marks = { claude: 0xF200E, codex: 0xF2005, opencode: 0xF2002, agy: 0xF201C, pi: 0xF2001, ollama: 0xF2007 }
    return marks[id] ? String.fromCodePoint(marks[id]) : ""
  }

  readonly property var agents: minds.agents || []
  // The agent whose models are shown, which is not chosen until a model is.
  property string shownId: ""
  readonly property var shownAgent: agents.find(a => a.id === shownId) || agents.find(a => a.id === minds.agent) || agents[0] || null
  readonly property var models: {
    var words = filter.text.toLowerCase().split(/\s+/)
    return ((shownAgent && shownAgent.models) || []).filter(m => words.every(w => m.name.toLowerCase().indexOf(w) >= 0))
  }

  function isCurrent(model) {
    if (!shownAgent || shownAgent.id !== minds.agent) return false
    return shownAgent.model ? model.id === shownAgent.model : model.name.split(" / ").pop() === shownAgent.using
  }

  function showAgent(id) {
    shownId = id
    filter.text = ""
    toCurrent()
  }

  function step(by) {
    if (agents.length) showAgent(agents[(agents.findIndex(a => a.id === shownAgent.id) + by + agents.length) % agents.length].id)
  }

  function toCurrent() {
    moveGate.reset()
    list.currentIndex = Math.max(0, models.findIndex(isCurrent))
    list.positionViewAtIndex(list.currentIndex, ListView.Contain)
  }

  function choose(index) {
    if (!shownAgent || !models[index]) return
    chosen(shownAgent.id, models[index].id)
    close()
  }

  closePolicy: QQC.Popup.CloseOnPressOutsideParent
  focus: true
  transformOrigin: QQC.Popup.BottomRight
  padding: Style.space(6)
  background: Rectangle {
    color: Commons.Color.menu.background
    border.width: 1
    border.color: Util.alpha(root.foreground, 0.2)
    radius: Style.cornerRadius
  }

  onEngagedChanged: {
    shownId = ""
    filter.text = ""
    if (!engaged) return
    toCurrent()
    Qt.callLater(() => filter.forceActiveFocus())
  }
  onModelsChanged: if (engaged) Qt.callLater(toCurrent)

  PointerMoveGate {
    id: moveGate
    referenceItem: list
  }

  contentItem: Item {
    Column {
      id: names
      width: Style.space(156)

      Repeater {
        model: root.agents
        Choice {
          required property var modelData
          width: names.width
          text: modelData.name
          logo: root.logo(modelData.id)
          marked: modelData.id === root.minds.agent
          lit: root.shownAgent !== null && root.shownAgent.id === modelData.id
          onPicked: root.showAgent(modelData.id)
        }
      }
    }

    Rectangle {
      id: line
      x: names.width + Style.space(6)
      width: 1
      height: parent.height
      color: Util.alpha(root.foreground, 0.12)
    }

    Item {
      anchors.left: line.right
      anchors.leftMargin: Style.space(6)
      anchors.right: parent.right
      height: parent.height

      TextField {
        id: filter
        width: parent.width
        height: Style.spacing.popupRowHeight
        leftPadding: Style.space(10)
        background: null
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        placeholderText: I18n.t("common.search")
        placeholderTextColor: Util.alpha(root.foreground, 0.45)
        onAccepted: root.choose(list.currentIndex)
        Keys.onPressed: function(event) {
          event.accepted = true
          if (event.key === Qt.Key_Escape) root.close()
          else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
            moveGate.reset()
            list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + (event.key === Qt.Key_Down ? 1 : -1)))
          } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Right && !text) root.step(1)
          else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Left && !text) root.step(-1)
          else event.accepted = false
        }
      }

      ListView {
        id: list
        anchors.top: filter.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        highlightMoveDuration: 0
        model: root.models

        WheelScroll {
          flickable: list
          gate: moveGate
        }

        delegate: Choice {
          required property var modelData
          required property int index
          width: list.width
          text: modelData.name
          marked: root.isCurrent(modelData)
          lit: index === list.currentIndex
          onPointed: list.currentIndex = index
          onPicked: root.choose(index)
        }
      }

      Text {
        visible: list.count === 0
        anchors.top: filter.bottom
        anchors.topMargin: Style.space(8)
        x: Style.space(10)
        width: parent.width - Style.space(20)
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: {
          var agent = root.shownAgent
          if (!agent) return I18n.t("jill.noAgents")
          if (!agent.known) return I18n.t("jill.looking").arg(agent.name)
          return agent.trouble || I18n.t("common.noMatches")
        }
        color: Util.alpha(root.foreground, 0.62)
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        lineHeight: 1.15
      }
    }
  }

  component Choice: Rectangle {
    id: row

    property alias text: name.text
    property alias logo: mark.text
    // The one in use.
    property bool marked: false
    property bool lit: false
    signal picked()
    signal pointed()

    height: Style.spacing.popupRowHeight
    radius: Style.cornerRadius
    color: lit ? Util.alpha(root.foreground, 0.1) : over.containsMouse ? Util.alpha(root.foreground, 0.05) : "transparent"

    Text {
      id: mark
      visible: text !== ""
      anchors.verticalCenter: parent.verticalCenter
      x: Style.space(10)
      width: Style.space(16)
      horizontalAlignment: Text.AlignHCenter
      textFormat: Text.PlainText
      color: root.foreground
      font.family: "anarchy"
      font.pixelSize: Style.font.subtitle
    }
    Text {
      id: name
      anchors.verticalCenter: parent.verticalCenter
      x: mark.visible ? mark.x + mark.width + Style.space(9) : Style.space(10)
      width: tick.x - x - Style.space(6)
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }
    Text {
      id: tick
      anchors.verticalCenter: parent.verticalCenter
      x: parent.width - width - Style.space(10)
      visible: row.marked
      textFormat: Text.PlainText
      text: String.fromCodePoint(0xF012C)
      color: Commons.Color.accent
      font.family: root.fontFamily
      font.pixelSize: Style.font.subtitle
    }
    MouseArea {
      id: over
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onPositionChanged: function(mouse) { if (moveGate.moved(over, mouse)) row.pointed() }
      onClicked: row.picked()
    }
  }
}
