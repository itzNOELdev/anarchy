pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui
import "Model.js" as Model

// What one app may use. Every change is made at once, for this time or for always.
Column {
  id: root

  required property var panel
  required property var app
  readonly property var has: Model.limits(app)
  readonly property var full: panel.full
  readonly property var steps: Model.memorySteps(app, full ? full.memory : 0)
  readonly property bool mixed: !!full && full.cores.mixed
  // Which of the two was picked while there is nothing to keep yet.
  property bool only: Model.onlyNow(app)
  property bool choosing: false
  readonly property string coresNow: choosing || (has.cores && has.cores !== "fast" && has.cores !== "slow") ? "choose" : has.cores || "any"
  readonly property string waitText: {
    var seconds = Number(app.wait)
    if (!(seconds > 0) || app.full || !Model.pauses(app, full)) return ""
    var why = (app.waitWhy || []).map(function(code) { return Model.waitWhy(code, I18n.t) }).filter(function(text) { return text })
    var time = Model.duration(seconds, I18n.t)
    return why.length ? I18n.t("backstage.waitsWhy").arg(time).arg(why.join(", ")) : I18n.t("backstage.waits").arg(time)
  }

  topPadding: Style.space(2)
  spacing: Style.space(10)

  function give(name, value) { panel.act(Model.limitWords(app, name, value, only)) }
  function keep(once) {
    only = once
    for (const words of Model.keepWords(app, once)) panel.act(words)
  }

  readonly property var hiddenChoices: [
    { value: "none", label: I18n.t("backstage.hidden.usual") },
    { value: "leave", label: I18n.t("backstage.hidden.leave") },
    { value: "slow", label: I18n.t("backstage.hidden.slow") },
    { value: "slow-pause", label: I18n.t("backstage.hidden.pause") }
  ]
  readonly property var coreChoices: (mixed
    ? [{ value: "any", label: I18n.t("backstage.cores.any") }, { value: "fast", label: I18n.t("backstage.cores.fast") }, { value: "slow", label: I18n.t("backstage.cores.slow") }]
    : [{ value: "any", label: I18n.t("backstage.cores.any") }]).concat([{ value: "choose", label: I18n.t("backstage.cores.choose") }])
  readonly property var priorityChoices: [
    { value: "low", label: I18n.t("backstage.priority.low") },
    { value: "normal", label: I18n.t("backstage.priority.normal") },
    { value: "high", label: I18n.t("backstage.priority.high") }
  ]
  readonly property var keepChoices: [
    { value: "once", label: I18n.t("backstage.keep.once") },
    { value: "always", label: I18n.t("backstage.keep.always") }
  ]
  readonly property string hiddenNow: has.hidden === "pause" ? "slow-pause" : has.hidden || "none"

  function pickCores(value) {
    choosing = value === "choose"
    if (!choosing) give("cores", value)
  }
  function step(choices, now, by) {
    var at = 0
    for (let i = 0; i < choices.length; i++) if (choices[i].value === now) at = i
    return choices[Math.max(0, Math.min(choices.length - 1, at + by))].value
  }
  function setProcessor(percent) { give("processor", percent >= 100 ? "none" : Math.max(5, percent) + "%") }
  function setMemory(at) { give("memory", steps[at] ? Math.round(steps[at] / Model.MEGABYTE) + "M" : "none") }

  Connections {
    target: root.panel
    function onKeyed(stop, by, pressed) {
      if (root.panel.openedKey !== root.app.key) return
      switch (stop) {
      case "limit:hidden": root.give("hidden", root.step(root.hiddenChoices, root.hiddenNow, by)); break
      case "limit:cores": root.pickCores(root.step(root.coreChoices, root.coresNow, by)); break
      case "limit:priority": root.give("priority", root.step(root.priorityChoices, root.has.priority || "normal", by)); break
      case "limit:processor": root.setProcessor((parseInt(root.has.processor) || 100) + by * 5); break
      case "limit:memory": root.setMemory(Math.max(0, Math.min(root.steps.length - 1, Model.memoryAt(root.app, root.full.memory) + by))); break
      case "limit:keep": root.keep(root.step(root.keepChoices, root.only ? "once" : "always", by) === "once"); break
      }
    }
  }

  component Words: Text {
    textFormat: Text.PlainText
    color: root.panel.foreground
    font.family: root.panel.fontFamily
    font.pixelSize: Style.font.bodySmall
  }
  component Line: Item {
    id: line
    property string stop: ""
    property alias label: name.text
    default property alias inside: holder.data
    width: root.width
    height: Math.max(name.height, holder.childrenRect.height)
    HoverHandler { onPointChanged: if (hovered) root.panel.point(line.stop) }
    Words {
      id: name
      y: (Math.min(line.height, Style.spacing.controlHeight) - height) / 2
      color: root.panel.has(line.stop) ? root.panel.foreground : root.panel.dim
    }
    Item {
      id: holder
      x: Style.space(100)
      width: parent.width - x
      height: childrenRect.height
    }
  }
  component Choices: ButtonGroup {
    property string stop: ""
    focusable: false
    spacing: Style.space(6)
    foreground: root.panel.foreground
    accent: root.panel.accent
    fontFamily: root.panel.fontFamily
    fontSize: Style.font.bodySmall
    cursorIndex: root.panel.has(stop) ? selectedOptionIndex() : -1
  }

  Words {
    width: parent.width
    visible: text !== ""
    text: root.waitText
    color: root.panel.dim
    wrapMode: Text.WordWrap
  }

  Line {
    stop: "limit:hidden"
    label: I18n.t("backstage.whenHidden")
    Choices {
      stop: "limit:hidden"
      options: root.hiddenChoices
      value: root.hiddenNow
      onChanged: function(value) { root.give("hidden", value) }
    }
  }
  Line {
    stop: "limit:cores"
    label: I18n.t("backstage.coresLabel")
    Column {
      width: parent.width
      spacing: Style.space(8)
      Choices {
        stop: "limit:cores"
        options: root.coreChoices
        value: root.coresNow
        onChanged: function(value) { root.pickCores(value) }
      }
      Grid {
        visible: root.coresNow === "choose"
        columns: 8
        spacing: Style.space(4)
        Repeater {
          model: root.coresNow === "choose" && root.full ? root.full.cores.all : []
          Rectangle {
            id: chip
            required property var modelData
            required property int index
            readonly property bool used: Model.coresOf(root.full, root.app).some(function(core) { return core.id === chip.modelData.id })
            width: Style.space(30)
            height: Style.space(22)
            radius: Math.min(Style.cornerRadius, height / 2)
            color: used ? Style.selectedFillFor(root.panel.foreground, root.panel.accent) : "transparent"
            border.color: used ? root.panel.accent : root.panel.dim
            border.width: 1
            opacity: modelData.parked ? 0.4 : 1
            Words {
              anchors.centerIn: parent
              text: chip.index + 1
              font.pixelSize: Style.font.caption
              color: chip.used ? root.panel.foreground : root.panel.dim
            }
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                var cores = Model.chosen(root.full, root.app, chip.modelData)
                if (cores !== "") root.give("cores", cores)
              }
            }
          }
        }
      }
    }
  }
  Line {
    stop: "limit:priority"
    label: I18n.t("backstage.priorityLabel")
    Choices {
      stop: "limit:priority"
      options: root.priorityChoices
      value: root.has.priority || "normal"
      onChanged: function(value) { root.give("priority", value) }
    }
  }
  Line {
    stop: "limit:processor"
    label: I18n.t("backstage.processor")
    PanelSlider {
      id: processor
      width: parent.width - Style.space(90)
      bar: root.panel.bar
      minimum: 5
      maximum: 100
      step: 5
      integer: true
      value: parseInt(root.has.processor) || 100
      onReleased: function(value) { root.setProcessor(Math.round(value / 5) * 5) }
      onRightClicked: root.setProcessor(100)
    }
    Words {
      anchors.right: parent.right
      anchors.verticalCenter: processor.verticalCenter
      readonly property int percent: Math.round(processor.liveValue / 5) * 5
      text: percent >= 100 ? I18n.t("backstage.noLimit") : percent + "%"
    }
  }
  Line {
    stop: "limit:memory"
    label: I18n.t("backstage.memory")
    PanelSlider {
      id: memory
      width: parent.width - Style.space(90)
      bar: root.panel.bar
      minimum: 0
      maximum: Math.max(1, root.steps.length - 1)
      step: 1
      integer: true
      enabled: root.steps.length > 1
      value: root.full && root.steps.length > 1 ? Model.memoryAt(root.app, root.full.memory) : 1
      onReleased: function(value) { root.setMemory(Math.round(value)) }
      onRightClicked: root.setMemory(root.steps.length - 1)
    }
    Words {
      anchors.right: parent.right
      anchors.verticalCenter: memory.verticalCenter
      readonly property real amount: root.steps[Math.round(memory.liveValue)] || 0
      text: amount > 0 ? Model.bytes(amount) : I18n.t("backstage.noLimit")
    }
    Words {
      anchors.top: memory.bottom
      anchors.topMargin: Style.space(2)
      width: parent.width
      text: I18n.t("backstage.memoryHint")
      color: root.panel.dim
      font.pixelSize: Style.font.caption
      wrapMode: Text.WordWrap
    }
  }
  Line {
    stop: "limit:keep"
    label: I18n.t("backstage.keepLabel")
    Choices {
      stop: "limit:keep"
      options: root.keepChoices
      value: root.only ? "once" : "always"
      onChanged: function(value) { root.keep(value === "once") }
    }
  }
}
