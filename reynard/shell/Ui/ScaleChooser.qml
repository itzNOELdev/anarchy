pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "ScaleModel.js" as Model

// The scales a screen can be set to: a button for each one offered, three to a
// row, and Custom for the rest. What they are comes with the display, from
// reynard-monitor-state. The display panel and Hob both show this one.
//
// Nothing here applies a scale; chosen() asks for it. One that is hard to use is
// warned about first, and the command that applies it takes it back after a few
// seconds unless it is kept, which the last part here asks about.
//
// The keyboard cursor is the panel's: it holds which cell has it in `cursor` and
// calls activate(). While `asking`, its keys go to movePrompt(), answer() and
// dismiss() instead, and while `editing` to the field.
Column {
  id: root

  // An entry of reynard-monitor-state's displays.
  property var display: null
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  property int cursor: -1
  // Hob's theme, where its buttons are drawn its own way.
  property var look: null
  readonly property real gap: look ? Style.space(6) : Style.spacing.xs

  signal chosen(string scale)
  signal kept()
  signal undone()
  signal pointed(int index)
  // Something that should be on screen came up.
  signal reveal(Item item)
  // The seconds are over, so the display is back at its old scale.
  signal expired()

  readonly property var scales: display && display.scales ? display.scales : null
  readonly property var buttons: scales ? scales.buttons : []
  readonly property int count: buttons.length + 1
  readonly property real current: display ? Number(display.scale) : 0
  readonly property int currentIndex: {
    var index = Model.indexOf(buttons, current)
    return index >= 0 ? index : buttons.length
  }

  readonly property int recommendedIndex: scales ? Model.indexOf(buttons, scales.recommended) : -1

  // What the button under the cursor or pointer leaves room for, or the scale
  // in use: for the section's title, as the resolution's has the exact mode.
  property int hoveredIndex: -1
  readonly property string note: {
    var index = hoveredIndex >= 0 ? hoveredIndex : cursor
    if (index < 0 || index > buttons.length) return room(current)
    if (index === buttons.length) {
      const all = scales ? scales.all : []
      return all.length > 0 ? Commons.I18n.t("monitor.scaleRange").arg(shown(all[0])).arg(shown(all[all.length - 1])) : ""
    }
    var size = room(buttons[index])
    return index === recommendedIndex ? Commons.I18n.t("monitor.scaleRecommended") + " · " + size : size
  }

  property bool customOpen: false
  // A scale waiting for "Use it anyway", or 0.
  property real warned: 0
  readonly property bool tooBig: warned > 1
  readonly property bool trying: secondsLeft > 0
  readonly property bool editing: field.activeFocus
  readonly property bool asking: trying || warned > 0
  // 0 is the answer that goes on, 1 the one that goes back, where it starts.
  property int promptIndex: 1

  property double now: 0
  readonly property int secondsLeft: display && display.tryingUntil ? Math.max(0, Math.ceil((display.tryingUntil - now) / 1000)) : 0

  spacing: Style.spacing.sm

  // Another display, or a closed panel: what was being asked is over.
  readonly property string displayName: display ? String(display.name) : ""
  onDisplayNameChanged: reset()

  function reset() {
    warned = 0
    customOpen = false
  }

  function shown(scale) {
    return Commons.I18n.formatNumber(Model.rounded(scale)) + "x"
  }

  // The room a scale leaves, as the screen is turned.
  function room(scale) {
    if (!display || !(scale > 0)) return ""
    var w = Commons.I18n.formatNumber(Math.round(display.width / scale))
    var h = Commons.I18n.formatNumber(Math.round(display.height / scale))
    return Number(display.transform) % 2 === 1 ? h + " × " + w : w + " × " + h
  }

  function choose(scale) {
    customOpen = false
    if (Model.comfortable(scales, scale)) {
      warned = 0
      chosen(String(scale))
      return
    }
    promptIndex = 1
    warned = scale
    reveal(warning)
  }

  function activate(index) {
    if (index < buttons.length) choose(buttons[index])
    else if (customOpen) customOpen = false
    else openCustom()
  }

  function openCustom() {
    warned = 0
    field.text = Commons.I18n.formatNumber(Model.rounded(current))
    customOpen = true
    field.forceActiveFocus()
    field.selectAll()
    reveal(customPart)
  }

  // The next one up or down the screen can take, in the field until Apply.
  function step(direction) {
    var from = Model.parse(field.text)
    var near = Model.around(scales.all, isFinite(from) ? from : current)
    var next = direction > 0 ? near.above : near.below
    if (next) field.text = Commons.I18n.formatNumber(Model.rounded(next))
  }

  function applyCustom() {
    var typed = Model.read(scales.all, field.text)
    if (typed.scale) choose(typed.scale)
  }

  function movePrompt(delta) {
    promptIndex = Math.max(0, Math.min(1, promptIndex + delta))
  }

  function answer() {
    if (promptIndex === 1) {
      dismiss()
    } else if (trying) {
      kept()
    } else {
      const scale = warned
      warned = 0
      chosen(String(scale))
    }
  }

  function dismiss() {
    if (trying) undone()
    else warned = 0
  }

  Timer {
    interval: 250
    repeat: true
    triggeredOnStart: true
    // Counts only while a scale is being tried.
    running: !!(root.display && root.display.tryingUntil)
    onTriggered: {
      root.now = Date.now()
      if (root.now > root.display.tryingUntil + 700) root.expired()
    }
  }

  onTryingChanged: {
    if (!trying) return
    warned = 0
    customOpen = false
    promptIndex = 1
    reveal(trial)
  }

  // A part that opens below the grid: its room grows, and it stays cropped to
  // that until it is all there.
  component Fold: Item {
    id: fold
    property bool open: false
    default property alias content: inside.data

    width: root.width
    height: open ? inside.implicitHeight : 0
    visible: height > 0
    opacity: open ? 1 : 0
    enabled: open
    clip: true

    Behavior on height { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    Column {
      id: inside
      width: parent.width
      spacing: Style.spacing.sm
    }
  }

  component Note: Text {
    width: root.width
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: Qt.darker(root.foreground, 1.35)
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }

  component Choice: Button {
    id: choice
    fontSize: Style.font.caption
    foreground: root.look && active ? root.look.badgeOnText : root.foreground
    accent: root.accent
    fontFamily: root.fontFamily
    horizontalPadding: Style.spacing.sm
    verticalPadding: Style.spacing.controlPaddingY
    bordered: true

    Binding on color {
      when: root.look !== null
      value: root.look ? (choice.active ? root.look.badgeOnFill : choice.hot ? root.look.cardHoverFill
        : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.06)) : "transparent"
    }
    Binding on borderSpec {
      when: root.look !== null
      value: !root.look || choice.active ? Border.none() : Border.flat(choice.hot ? root.look.cardHoverBorder : root.look.cardBorder, 1)
    }
  }

  // Two answers side by side; the second always goes back.
  component Answers: Row {
    id: answers
    property string yes: ""
    property string no: ""
    spacing: root.gap

    Repeater {
      model: [answers.yes, answers.no]

      Choice {
        required property string modelData
        required property int index

        width: (root.width - answers.spacing) / 2
        text: modelData
        hasCursor: root.promptIndex === index
        onHovered: function(isHovered) { if (isHovered) root.promptIndex = index }
        onClicked: {
          root.promptIndex = index
          root.answer()
        }
      }
    }
  }

  Item {
    id: grid
    width: root.width
    readonly property real gap: root.gap
    // As tall as any other button in the panel.
    readonly property real cellHeight: root.look ? Style.space(28) : sample.implicitHeight
    height: Model.rows(root.count) * (cellHeight + gap) - gap

    Choice {
      id: sample
      visible: false
      text: "1x"
    }

    Repeater {
      model: root.count

      Choice {
        id: tile
        required property int index

        readonly property bool custom: index === root.buttons.length
        readonly property bool lit: root.currentIndex === index
        readonly property var place: Model.cell(index, root.count, grid.width, grid.cellHeight, grid.gap)

        x: place.x
        y: place.y
        width: place.w
        height: grid.cellHeight
        text: !custom ? root.shown(root.buttons[index])
          : Commons.I18n.t("monitor.scaleCustom") + (lit ? " " + root.shown(root.current) : "")
        active: lit || (custom && root.customOpen)
        hasCursor: root.cursor === index
        onHasCursorChanged: if (hasCursor) root.reveal(tile)
        onClicked: root.activate(index)
        onHovered: function(isHovered) {
          if (isHovered) root.hoveredIndex = index
          else if (root.hoveredIndex === index) root.hoveredIndex = -1
          if (isHovered) root.pointed(index)
        }

        // The one that suits the screen.
        Rectangle {
          visible: tile.index === root.recommendedIndex
          anchors.top: parent.top
          anchors.right: parent.right
          anchors.margins: Style.space(5)
          width: Style.space(4)
          height: width
          radius: width / 2
          color: root.look && tile.active ? tile.foreground : root.accent
        }
      }
    }
  }

  Fold {
    id: customPart
    open: root.customOpen

    Row {
      id: editor
      width: root.width
      spacing: root.gap

      Choice {
        text: "−"
        width: height
        height: field.height
        onClicked: root.step(-1)
      }
      TextField {
        id: field
        width: editor.width - editor.spacing * 3 - height * 2 - apply.width
        horizontalAlignment: TextInput.AlignHCenter
        foreground: root.foreground
        accent: root.accent
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        onAccepted: root.applyCustom()
        Keys.onEscapePressed: root.customOpen = false
        Keys.onUpPressed: root.step(1)
        Keys.onDownPressed: root.step(-1)
      }
      Choice {
        text: "+"
        width: height
        height: field.height
        onClicked: root.step(1)
      }
      Choice {
        id: apply
        text: Commons.I18n.t("monitor.scaleApply")
        horizontalPadding: Style.spacing.controlPaddingX
        height: field.height
        opacity: customPart.typed.scale ? 1 : 0.45
        onClicked: root.applyCustom()
      }
    }

    readonly property var typed: Model.read(root.scales ? root.scales.all : [], field.text)

    Note {
      text: {
        const typed = customPart.typed
        if (typed.scale) return Commons.I18n.t("monitor.scaleRoom").arg(root.shown(typed.scale)).arg(root.room(typed.scale))
        if (typed.problem === "small") return Commons.I18n.t("monitor.scaleTooSmall").arg(root.shown(typed.above))
        if (typed.problem === "large") return Commons.I18n.t("monitor.scaleTooLarge").arg(root.shown(typed.below))
        if (typed.problem === "fit") return Commons.I18n.t("monitor.scaleNoFit").arg(root.shown(typed.wanted))
        return Commons.I18n.t("monitor.scaleNotNumber")
      }
    }

    // The nearest it can take, one press away.
    Row {
      id: nearest
      readonly property var offers: [customPart.typed.below, customPart.typed.above].filter(function(scale) { return scale > 0 })
      visible: offers.length > 0
      spacing: root.gap

      Repeater {
        model: nearest.offers

        Choice {
          required property real modelData
          width: (root.width - nearest.spacing * (nearest.offers.length - 1)) / nearest.offers.length
          text: root.shown(modelData)
          onClicked: root.choose(modelData)
        }
      }
    }
  }

  Fold {
    id: warning
    open: root.warned > 0 && !root.trying
    // What it was about, held while it folds away.
    property real about: 0
    readonly property bool big: about > 1

    Connections {
      target: root
      function onWarnedChanged() { if (root.warned > 0) warning.about = root.warned }
    }

    Text {
      width: root.width
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      text: Commons.I18n.t("monitor.scaleWarnTitle")
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: true
    }
    Note {
      text: warning.big
        ? Commons.I18n.t("monitor.scaleWarnBig").arg(root.shown(warning.about)).arg(root.room(warning.about))
        : Commons.I18n.t("monitor.scaleWarnSmall").arg(root.shown(warning.about))
    }
    Answers {
      yes: Commons.I18n.t("monitor.scaleAnyway")
      no: Commons.I18n.t("monitor.scaleBack")
    }
  }

  Fold {
    id: trial
    open: root.trying

    Note {
      text: Commons.I18n.t("monitor.scaleKeepQuestion").arg(Commons.I18n.formatNumber(root.secondsLeft))
      color: root.foreground
    }
    Answers {
      yes: Commons.I18n.t("monitor.scaleKeep")
      no: Commons.I18n.t("monitor.scaleUndo")
    }
  }
}
