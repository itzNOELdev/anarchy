pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Every core as a tile that fills with its load. A click parks one, a click on a heading
// parks a kind.
Column {
  id: root

  required property var panel
  readonly property var full: panel.full
  readonly property var kinds: Model.cores(full)
  readonly property string mode: full ? full.mode : "all"
  readonly property var modes: full && full.cores.mixed
    ? [{ value: "all", label: I18n.t("backstage.mode.all") }, { value: "quiet", label: I18n.t("backstage.mode.quiet") }, { value: "focus", label: I18n.t("backstage.mode.focus") }]
    : [{ value: "all", label: I18n.t("backstage.mode.all") }, { value: "focus", label: I18n.t("backstage.mode.focus") }]
  // Whose the fast cores are, in Focus.
  readonly property var focused: {
    for (const app of full ? full.apps : []) if (app.active) return app
    return null
  }

  spacing: Style.space(14)

  function titleOf(kind) {
    return kind === "fast" ? (full.cores.byCache ? I18n.t("backstage.coresCache") : I18n.t("backstage.coresFast"))
      : kind === "slow" ? (full.cores.byCache ? I18n.t("backstage.coresOther") : I18n.t("backstage.coresSlow")) : I18n.t("backstage.coresAll")
  }
  function hintOf(kind) {
    if (Model.allParked(kind)) return I18n.t("backstage.parked")
    if (mode === "focus" && kind.kind !== "slow" && focused) return I18n.t("backstage.onlyFor").arg(focused.name)
    return kind.kind === "slow" ? "" : I18n.t("backstage.parkHint")
  }
  function setMode(value) { panel.act(["set", "cores", value]) }
  function park(cores) { panel.act(Model.parkWords(full, cores)) }

  Connections {
    target: root.panel
    function onKeyed(stop, by, pressed) {
      if (stop === "mode") {
        const at = Math.max(0, root.modes.findIndex(function(one) { return one.value === root.mode }))
        root.setMode(root.modes[(at + by + root.modes.length) % root.modes.length].value)
      } else if (stop === "parkOnBattery") battery.flip()
      else if (stop.indexOf("cores:") === 0) {
        const kind = root.kinds.find(function(one) { return "cores:" + one.kind === stop })
        if (!kind) return
        const core = Math.min(root.panel.coreAt, kind.cores.length - 1)
        if (pressed) root.park([kind.cores[core]])
        else root.panel.coreAt = Model.move(core, by, kind.cores.length)
      }
    }
  }

  component Words: Text {
    textFormat: Text.PlainText
    color: root.panel.foreground
    font.family: root.panel.fontFamily
    font.pixelSize: Style.font.body
  }

  ButtonGroup {
    spacing: Style.space(8)
    options: root.modes
    value: root.mode
    focusable: false
    cursorIndex: root.panel.has("mode") ? selectedOptionIndex() : -1
    foreground: root.panel.foreground
    accent: root.panel.accent
    fontFamily: root.panel.fontFamily
    onChanged: function(value) { root.setMode(value) }
  }

  Repeater {
    // By place, so a tile stays itself while its load changes.
    model: root.kinds.length
    Column {
      id: kind
      required property int index
      readonly property var given: root.kinds[index] || ({ kind: "all", cores: [] })
      readonly property bool slow: given.kind === "slow"
      width: root.width
      spacing: Style.space(8)

      Item {
        width: parent.width
        height: title.implicitHeight
        PanelSectionHeader {
          id: title
          text: root.titleOf(kind.given.kind)
          foreground: root.panel.foreground
          fontFamily: root.panel.fontFamily
          fontSize: Style.font.bodySmall
        }
        Words {
          anchors.right: parent.right
          text: root.hintOf(kind.given)
          color: root.panel.dim
          font.pixelSize: Style.font.bodySmall
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.park(kind.given.cores)
        }
      }

      Grid {
        id: tiles
        readonly property int across: Math.max(1, Math.min(8, kind.given.cores.length))
        readonly property real side: (root.width - (across - 1) * spacing) / across
        columns: across
        spacing: Style.space(8)
        Repeater {
          model: kind.given.cores.length
          CoreTile {
            required property int index
            readonly property var core: kind.given.cores[index] || ({})
            width: tiles.side
            height: Math.min(tiles.side * 1.2, Style.space(kind.slow ? 44 : 66))
            load: Number(core.load) || 0
            parked: core.parked === true
            hasCursor: root.panel.has("cores:" + kind.given.kind) && Math.min(root.panel.coreAt, kind.given.cores.length - 1) === index
            symbol: root.panel.symbol
            foreground: root.panel.foreground
            accent: root.panel.accent
            onClicked: root.park([core])
            onHovered: {
              root.panel.coreAt = index
              root.panel.point("cores:" + kind.given.kind)
            }
            AppIcon {
              anchors.centerIn: parent
              width: Style.space(26)
              library: root.panel.appLibrary
              name: root.focused ? String(root.focused.icon || "") : ""
              desktopId: root.focused ? String(root.focused.id || root.focused.class) : ""
              opacity: root.mode === "focus" && !kind.slow && !!root.focused && !parent.parked ? 1 : 0
              visible: opacity > 0
              Behavior on opacity { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }
            }
          }
        }
      }
    }
  }

  Column {
    width: parent.width
    PanelSectionHeader {
      text: I18n.t("backstage.busiest")
      foreground: root.panel.foreground
      fontFamily: root.panel.fontFamily
      fontSize: Style.font.bodySmall
      bottomPadding: Style.space(6)
    }
    Repeater {
      id: busiest
      readonly property var apps: Model.busiest(root.full, 3)
      // The room for three is kept, so what is under it stays where it is.
      model: 3
      Item {
        id: row
        required property int index
        readonly property var app: busiest.apps[index] || null
        width: root.width
        height: Style.space(46)
        AppIcon {
          id: icon
          x: root.panel.inset
          anchors.verticalCenter: parent.verticalCenter
          library: root.panel.appLibrary
          name: row.app ? String(row.app.icon || "") : ""
          desktopId: row.app ? String(row.app.id || row.app.class) : ""
          visible: !!row.app
        }
        Column {
          anchors.left: icon.right
          anchors.leftMargin: Style.space(14)
          anchors.right: uses.left
          anchors.rightMargin: Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          Words {
            width: parent.width
            elide: Text.ElideRight
            text: row.app ? row.app.name : ""
          }
          Words {
            width: parent.width
            elide: Text.ElideRight
            text: row.app ? Model.line(row.app, I18n.t) : ""
            color: root.panel.dim
            font.pixelSize: Style.font.bodySmall
          }
        }
        Words {
          id: uses
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: row.app ? Model.share(row.app.processor, root.full) : ""
          color: root.panel.dim
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
  }

  PanelSeparator {
    visible: battery.visible
    foreground: root.panel.foreground
  }

  Item {
    id: battery
    readonly property bool checked: !!root.full && root.full.settings.parkOnBattery === "true"
    function flip() { root.panel.act(["set", "parkOnBattery", checked ? "off" : "on"]) }
    visible: !!root.full && root.full.cores.mixed
    width: parent.width
    height: flick.implicitHeight
    Words {
      anchors.verticalCenter: parent.verticalCenter
      text: I18n.t("backstage.parkOnBattery")
    }
    ToggleSwitch {
      id: flick
      anchors.right: parent.right
      // The room for its cursor's ring.
      anchors.rightMargin: -cursorPad
      anchors.verticalCenter: parent.verticalCenter
      checked: battery.checked
      hasCursor: root.panel.has("parkOnBattery")
      foreground: root.panel.foreground
      accent: root.panel.accent
      onHovered: function(over) { if (over) root.panel.point("parkOnBattery") }
      onToggled: battery.flip()
    }
  }
}
