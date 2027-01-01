pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui

// Which agent Jill thinks with, which of its models, and how hard. The keyboard
// stays in the filter: left and right move between the three columns, up and
// down within one, and Enter chooses what is lit.
Drawer {
  id: root

  // As the helper tells it: agent, and agents with id, name, models, model,
  // effort, using, known and trouble.
  property var minds: ({ agents: [] })
  property string fontFamily: Style.font.menuFamily

  signal chosen(string agent, string model, string effort)

  // The same marks the menu uses, from Reynard's icon font.
  function logo(id) {
    var marks = { claude: 0xF200E, codex: 0xF2005, opencode: 0xF2002, agy: 0xF201C, pi: 0xF2001, ollama: 0xF2007 }
    return marks[id] ? String.fromCodePoint(marks[id]) : ""
  }

  function effortName(effort) {
    var names = {
      "": I18n.t("jill.effortAuto"), none: I18n.t("jill.effortOff"), off: I18n.t("jill.effortOff"), on: I18n.t("jill.effortOn"),
      low: I18n.t("jill.effortLow"), medium: I18n.t("jill.effortMedium"), high: I18n.t("jill.effortHigh"),
      xhigh: I18n.t("jill.effortExtraHigh"), max: I18n.t("jill.effortMax")
    }
    return names[effort] || effort.charAt(0).toUpperCase() + effort.slice(1)
  }

  readonly property var agents: minds.agents || []
  // The agent whose models are shown, which is not chosen until a model is.
  property string shownId: ""
  readonly property var shownAgent: agents.find(a => a.id === shownId) || agents.find(a => a.id === minds.agent) || agents[0] || null
  readonly property var models: {
    var words = filter.text.toLowerCase().split(/\s+/)
    return ((shownAgent && shownAgent.models) || []).filter(m => words.every(w => m.name.toLowerCase().indexOf(w) >= 0))
  }
  readonly property var model: models[list.currentIndex] || null
  readonly property var levels: model && model.efforts && model.efforts.length ? [""].concat(model.efforts) : []
  readonly property string level: shownAgent && levels.indexOf(shownAgent.effort || "") >= 0 ? shownAgent.effort || "" : ""

  // 0 is the agents, 1 the models and 2 the effort.
  property int column: 1
  property int levelIndex: 0

  function isCurrent(model) {
    if (!shownAgent || shownAgent.id !== minds.agent) return false
    return shownAgent.model ? model.id === shownAgent.model : model.name.split(" / ").pop() === shownAgent.using
  }

  function showAgent(id) {
    shownId = id
    filter.text = ""
    toCurrent()
  }

  function toCurrent() {
    list.currentIndex = Math.max(0, models.findIndex(isCurrent))
    list.positionViewAtIndex(list.currentIndex, ListView.Contain)
  }

  function toColumn(to) {
    if (to < 0 || to > (levels.length ? 2 : 1)) return
    column = to
    levelIndex = Math.max(0, levels.indexOf(level))
  }

  function step(by) {
    if (column === 0) {
      const at = agents.findIndex(a => shownAgent && a.id === shownAgent.id) + by
      if (agents[at]) showAgent(agents[at].id)
    } else if (column === 1) list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + by))
    else levelIndex = Math.max(0, Math.min(levels.length - 1, levelIndex + by))
  }

  function choose(model, effort) {
    if (!shownAgent || !model) return
    chosen(shownAgent.id, model.id, effort)
    close()
  }

  onEngagedChanged: {
    shownId = ""
    filter.text = ""
    column = 1
    toCurrent()
    if (engaged) Qt.callLater(() => filter.forceActiveFocus())
  }
  onModelsChanged: Qt.callLater(toCurrent)

  contentItem: Item {
    Column {
      id: names
      width: Style.space(150)

      Repeater {
        model: root.agents
        Choice {
          required property var modelData
          width: names.width
          foreground: root.foreground
          fontFamily: root.fontFamily
          text: modelData.name
          logo: root.logo(modelData.id)
          marked: modelData.id === root.minds.agent
          lit: root.shownAgent !== null && root.shownAgent.id === modelData.id
          border.width: lit && root.column === 0 ? 1 : 0
          border.color: Util.alpha(root.foreground, 0.35)
          onPicked: root.showAgent(modelData.id)
        }
      }
    }

    Line { id: line; x: names.width + Style.space(6) }

    Item {
      id: middle
      anchors.left: line.right
      anchors.leftMargin: Style.space(6)
      anchors.right: secondLine.left
      anchors.rightMargin: Style.space(6)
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
        onTextEdited: root.column = 1
        onAccepted: {
          if (root.column === 0) root.toColumn(1)
          else root.choose(root.model, root.column === 2 ? root.levels[root.levelIndex] : root.level)
        }
        Keys.onPressed: function(event) {
          event.accepted = true
          var typing = root.column === 1 && text !== ""
          if (event.key === Qt.Key_Escape) root.close()
          else if (event.key === Qt.Key_Down) root.step(1)
          else if (event.key === Qt.Key_Up) root.step(-1)
          else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Right && !typing) root.toColumn(root.column + 1)
          else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Left && !typing) root.toColumn(root.column - 1)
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
        WheelScroll { flickable: list }
        delegate: Choice {
          required property var modelData
          required property int index
          width: list.width
          foreground: root.foreground
          fontFamily: root.fontFamily
          text: modelData.name
          marked: root.isCurrent(modelData)
          lit: index === list.currentIndex
          border.width: lit && root.column === 1 ? 1 : 0
          border.color: Util.alpha(root.foreground, 0.35)
          onPicked: root.choose(modelData, root.level)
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

    Line { id: secondLine; x: efforts.x - Style.space(7) }

    Column {
      id: efforts
      anchors.right: parent.right
      width: Style.space(124)

      Text {
        height: Style.spacing.popupRowHeight
        leftPadding: Style.space(10)
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        text: I18n.t("jill.effort")
        color: Util.alpha(root.foreground, 0.45)
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
      }
      Repeater {
        model: root.levels
        Choice {
          required property var modelData
          required property int index
          width: efforts.width
          foreground: root.foreground
          fontFamily: root.fontFamily
          text: root.effortName(modelData)
          marked: root.shownAgent !== null && root.shownAgent.id === root.minds.agent && modelData === root.level
          lit: root.column === 2 ? index === root.levelIndex : modelData === root.level
          border.width: lit && root.column === 2 ? 1 : 0
          border.color: Util.alpha(root.foreground, 0.35)
          onPicked: root.choose(root.model, modelData)
        }
      }
    }
  }

  component Line: Rectangle {
    width: 1
    height: parent.height
    color: Util.alpha(root.foreground, 0.12)
  }
}
