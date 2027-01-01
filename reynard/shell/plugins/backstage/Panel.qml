pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Backstage in the bar: its symbol with a count while something is slowed down, paused
// or parked, and the panel with every app, the cores and what was saved.
Panel {
  id: root
  moduleName: "reynard.backstage"
  manageIpc: false

  readonly property var helper: bar && bar.shell ? bar.shell.firstPartyServiceFor("reynard.backstage") : null
  readonly property var appLibrary: bar && bar.shell ? bar.shell.appLibrary : null
  readonly property var brief: helper ? helper.brief : null
  readonly property var full: helper ? helper.full : null
  readonly property bool on: !!brief && brief.on === true
  readonly property int count: Model.count(brief)

  readonly property color foreground: bar ? bar.foreground : Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property color dim: Qt.darker(foreground, 1.4)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property string symbol: "\u{f205b}"
  readonly property real inset: Style.space(8)

  property string tab: "apps"
  // The app whose limits are open under it.
  property string openedKey: ""
  // What the keyboard is on, by name, so it stays there while rows come and go.
  property bool cursorActive: false
  property string cursor: "tabs"
  property int coreAt: 0

  readonly property var rows: Model.rows(full)
  readonly property var stops: {
    if (tab === "saved") return ["tabs"]
    if (tab === "processor") {
      const kinds = Model.cores(full).map(function(kind) { return "cores:" + kind.kind })
      return ["tabs", "mode"].concat(kinds, full && full.cores.mixed ? ["parkOnBattery"] : [])
    }
    var out = ["tabs"]
    for (const row of rows) {
      out.push("app:" + row.key)
      if (row.key === openedKey) out = out.concat(["limit:hidden", "limit:cores", "limit:priority", "limit:processor", "limit:memory", "limit:keep"])
    }
    return out
  }
  // Its limits closing leave the keyboard on the app itself.
  property string lastKey: ""
  onOpenedKeyChanged: if (openedKey !== "") lastKey = openedKey
  onStopsChanged: {
    if (stops.indexOf(cursor) >= 0) return
    var app = "app:" + lastKey
    cursor = cursor.indexOf("limit:") === 0 && stops.indexOf(app) >= 0 ? app : "tabs"
  }

  function has(stop) { return cursorActive && cursor === stop }
  function point(stop) {
    cursorActive = true
    cursor = stop
  }

  function act(words) { if (helper) helper.act(words) }
  function appOf(key) {
    for (const app of full ? full.apps : []) if (app.key === key) return app
    return null
  }

  function showTab(name) {
    tab = name
    cursor = "tabs"
  }

  function toggleOn() { act([on ? "off" : "on"]) }
  // Bring it back, or send it backstage.
  function flip(app) { act([app.level === "paused" ? "wake" : "now", app.key]) }
  function flipFull(app) { act([app.full ? "allow" : "full", app.key]) }

  function openSettings() {
    root.close()
    if (root.bar) root.bar.run("den open backstage")
  }

  // Where the pointer or a key asked for something to be seen in the list.
  signal keyed(string stop, int by, bool pressed)

  function moveCursor(dx, dy) {
    if (!cursorActive) {
      cursorActive = true
      return
    }
    if (dy !== 0) cursor = stops[Model.move(stops.indexOf(cursor), dy, stops.length)]
    else if (cursor === "tabs") tab = Model.nextTab(tab, dx)
    else keyed(cursor, dx, false)
  }

  function activate() {
    if (!cursorActive) return
    if (cursor === "tabs") tab = Model.nextTab(tab, 1)
    else if (cursor.indexOf("app:") === 0) {
      const key = cursor.slice(4)
      if (appOf(key)) openedKey = openedKey === key ? "" : key
    } else keyed(cursor, 1, true)
  }

  function pressed(letter) {
    var at = "123".indexOf(letter)
    if (letter !== "" && at >= 0) return showTab(Model.TABS[at])
    if (letter === "w") return act(["wake", "all"])
    if (letter === "s") return openSettings()
    var app = cursorActive && cursor.indexOf("app:") === 0 ? appOf(cursor.slice(4)) : null
    if (!app) return
    if (letter === "b") flip(app)
    else if (letter === "f") flipFull(app)
    else if (letter === "g") go(app)
  }

  function go(app) {
    act(["go", app.key])
    root.close()
  }

  function removePressed() {
    if (!cursorActive || cursor.indexOf("app:") !== 0) return
    for (const one of full ? full.background : []) if (one.unit === cursor.slice(4)) act(["close", one.unit])
  }

  onOpenedChanged: {
    if (helper) helper.panelOpened(opened)
    if (!opened) return
    cursorActive = false
    cursor = "tabs"
    openedKey = ""
  }
  Component.onDestruction: if (opened && helper) helper.panelOpened(false)

  Commons.ShellIpc {
    target: root.moduleName
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    // apps, processor or saved
    function tab(name: string): void {
      root.open()
      if (Model.TABS.indexOf(name) >= 0) root.showTab(name)
    }
  }

  present: count > 0 || opened
  arrival.button: button
  implicitWidth: arrival.implicitWidth
  implicitHeight: arrival.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: root.arrival
    arrival: root.arrival
    bar: root.bar
    text: root.symbol
    fontFamily: "reynard"
    labelFamily: root.fontFamily
    labelText: root.count > 0 ? String(root.count) : ""
    tooltipText: Model.summary(root.brief, I18n.t, I18n.tn)
    onPressed: function(which) {
      if (which === Qt.MiddleButton) root.act(["wake", "all"])
      else if (which === Qt.RightButton) root.toggleOn()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(500))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(860))

    content: PanelKeyCatcher {
      id: keys
      implicitHeight: head.height + Style.space(14) + view.implicitHeight
      anchors.fill: parent
      onMoveRequested: function(dx, dy) { root.moveCursor(dx, dy) }
      onActivateRequested: root.activate()
      onCloseRequested: root.openedKey !== "" ? root.openedKey = "" : root.close()
      onDeleteRequested: root.removePressed()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) { root.pressed(text.toLowerCase()) }

      Column {
        id: head
        width: parent.width
        spacing: Style.space(12)

        PanelHero {
          width: parent.width
          title: I18n.t("backstage.name")
          meta: Model.summary(root.brief, I18n.t, I18n.tn)
          foreground: root.foreground
          fontFamily: root.fontFamily
          iconComponent: Text {
            textFormat: Text.PlainText
            text: root.symbol
            color: root.foreground
            font.family: "reynard"
            font.pixelSize: Style.font.display
          }
          trailingControl: Row {
            spacing: Style.space(8)
            PanelActionButton {
              anchors.verticalCenter: parent.verticalCenter
              iconText: "\u{f0493}"
              tooltipText: I18n.t("backstage.settings")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.openSettings()
            }
            ToggleSwitch {
              anchors.verticalCenter: parent.verticalCenter
              checked: root.on
              interactive: !!root.brief
              cursorRing: false
              foreground: root.foreground
              accent: root.accent
              onToggled: root.toggleOn()
            }
          }
        }

        ButtonGroup {
          spacing: Style.space(8)
          options: [
            { value: "apps", label: I18n.t("backstage.apps") },
            { value: "processor", label: I18n.t("backstage.processor") },
            { value: "saved", label: I18n.t("backstage.saved") }
          ]
          value: root.tab
          focusable: false
          cursorIndex: root.has("tabs") ? Model.TABS.indexOf(root.tab) : -1
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          onChanged: function(name) { root.showTab(name) }
        }

        PanelSeparator { foreground: root.foreground }

        Text {
          width: parent.width
          visible: text !== ""
          textFormat: Text.PlainText
          text: root.helper ? root.helper.problem : ""
          wrapMode: Text.WordWrap
          color: root.bar ? root.bar.urgent : Commons.Color.urgent
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }

      Flickable {
        id: view
        anchors.top: head.bottom
        anchors.topMargin: Style.space(14)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        implicitHeight: (page.item as Item)?.implicitHeight ?? 0
        contentWidth: width
        contentHeight: implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height + 1
        ScrollBar.vertical: ScrollBar { policy: view.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

        function reveal(top, height) {
          var margin = Style.space(20)
          var most = Math.max(0, contentHeight - view.height)
          if (top - margin < contentY) contentY = Math.max(0, Math.min(most, top - margin))
          else if (top + height + margin > contentY + view.height) contentY = Math.max(0, Math.min(most, top + height + margin - view.height))
        }

        Loader {
          id: page
          width: view.width
          sourceComponent: !root.full ? waiting : root.tab === "apps" ? apps : root.tab === "processor" ? processor : saved
          onSourceComponentChanged: view.contentY = 0
          onLoaded: if (root.full) appear.restart()
        }
        NumberAnimation {
          id: appear
          target: page.item
          property: "opacity"
          from: 0
          to: 1
          duration: Style.duration(120)
          easing.type: Easing.OutCubic
        }
      }

      Component {
        id: waiting
        Text {
          textFormat: Text.PlainText
          text: root.brief ? "" : I18n.t("backstage.notRunningLong")
          wrapMode: Text.WordWrap
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }
      }
      Component {
        id: apps
        Apps {
          panel: root
          onReveal: function(top, height) { view.reveal(top, height) }
        }
      }
      Component {
        id: processor
        Processor { panel: root }
      }
      Component {
        id: saved
        Saved { panel: root }
      }
    }
  }
}
