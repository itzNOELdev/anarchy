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
    fontSize: Style.font.caption
    foreground: root.foreground
    accent: root.accent
    fontFamily: root.fontFamily
    horizontalPadding: Style.spacing.sm
    verticalPadding: Style.spacing.controlPaddingY
    bordered: true
  }

  // Two answers side by side; the second always goes back.
  component Answers: Row {
    id: answers
    property string yes: ""
    property string no: ""
    spacing: Style.spacing.xs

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
    readonly property real gap: Style.spacing.xs
    readonly property real cellHeight: Style.space(38)
    height: Model.rows(root.count) * (cellHeight + gap) - gap

    Repeater {
      model: root.count

      Choice {
        id: tile
        required property int index

        readonly property bool custom: index === root.buttons.length
        readonly property real value: custom ? 0 : Number(root.buttons[index])
        readonly property bool lit: root.currentIndex === index
        readonly property bool recommended: !custom && root.scales !== null && Model.same(value, root.scales.recommended)
        readonly property var place: Model.cell(index, root.count, grid.width, grid.cellHeight, grid.gap)

        x: place.x
        y: place.y
        width: place.w
        height: grid.cellHeight
        active: lit || (custom && root.customOpen)
        hasCursor: root.cursor === index
        onHasCursorChanged: if (hasCursor) root.reveal(tile)
        onClicked: root.activate(index)
        onHovered: function(isHovered) { if (isHovered) root.pointed(index) }

        Column {
          anchors.centerIn: parent
          width: parent.width - Style.spacing.xs * 2

          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: tile.custom ? Commons.I18n.t("monitor.scaleCustom") : root.shown(tile.value)
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: tile.lit
            elide: Text.ElideRight
          }

          // What each leaves room for. The one that suits the screen says so,
          // and Custom says what it is at, or how far it goes.
          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: {
              if (tile.recommended) return Commons.I18n.t("monitor.scaleRecommended")
              if (!tile.custom) return root.room(tile.value)
              if (tile.lit) return root.shown(root.current)
              const all = root.scales ? root.scales.all : []
              return all.length > 0 ? Commons.I18n.t("monitor.scaleRange").arg(root.shown(all[0])).arg(root.shown(all[all.length - 1])) : ""
            }
            color: tile.recommended ? root.accent : Qt.darker(root.foreground, 1.5)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption - 2
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Style.font.caption - 4
            elide: Text.ElideRight
          }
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
      spacing: Style.spacing.xs

      Choice {
        text: "−"
        width: height
        height: field.height
        onClicked: root.step(-1)
      }
      TextField {
        id: field
        width: editor.width - Style.spacing.xs * 3 - height * 2 - apply.width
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
      spacing: Style.spacing.xs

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
      text: (warning.big ? Commons.I18n.t("monitor.scaleWarnBig") : Commons.I18n.t("monitor.scaleWarnSmall"))
        .arg(root.shown(warning.about)).arg(root.room(warning.about))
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
