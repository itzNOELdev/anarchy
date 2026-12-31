import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "LockModel.js" as LockModel

// Everything on the lock screen that isn't needed to unlock it: what is
// playing, the keyboard layout and power. LockView loads it once the lock
// already holds, so a fault in here leaves the password field alone.
Item {
  id: root

  property var settings: ({})
  property var media: null
  property var keyboard: null
  // Which of these the keyboard is on (LockView's Tab), and the open list.
  property string spot: ""
  property string openList: ""
  property int row: -1

  // Nobody is using it: the buttons go, and only music that plays stays.
  property real rest: 0

  readonly property int margin: 34
  readonly property var player: settings.media && media && media.hasMedia ? media.activePlayer : null
  readonly property var layouts: settings.layout && keyboard ? keyboard.layouts : []
  readonly property var spots: {
    var list = []
    if (player) {
      if (player.canGoPrevious) list.push("previous")
      list.push("playPause")
      if (player.canGoNext) list.push("next")
    }
    if (layouts.length > 1) list.push("layout")
    if (settings.power) list.push("power")
    return list
  }
  onSpotsChanged: if (openList !== "" && spots.indexOf(openList) === -1) openList = ""

  signal used()

  property bool sleepOffered: false
  property bool othersHere: false
  property bool updating: false
  readonly property var powerRows: {
    var list = []
    if (updating) list.push({ note: true, glyph: "󰚰", text: I18n.t("lock.updating") })
    if (sleepOffered) list.push({ action: "suspend", glyph: "󰖔", text: I18n.t("lock.sleep") })
    if (othersHere) list.push({ action: "switch-user", glyph: "󰀔", text: I18n.t("lock.switchUser") })
    list.push({ action: "logout", glyph: "󰍃", text: I18n.t("lock.logOut") })
    list.push({ action: "reboot", glyph: "󰜉", text: I18n.t("lock.restart") })
    list.push({ action: "shutdown", glyph: "󰐥", text: I18n.t("lock.shutDown") })
    return list
  }
  readonly property var layoutRows: layouts.map(function(layout, i) {
    return { code: layout.code, text: layout.name, chosen: !!root.keyboard && i === root.keyboard.index }
  })

  function rowsOf(list) {
    return list === "power" ? powerRows : list === "layout" ? layoutRows : []
  }

  function toggle(list) {
    used()
    row = -1
    openList = openList === list ? "" : list
    if (openList === "power" && !powerState.running) powerState.running = true
  }

  function close() {
    openList = ""
    row = -1
  }

  // The arrow keys within the open list, past the notes.
  function moveRow(step) {
    var rows = rowsOf(openList)
    // From the chosen one, which is lit when the list opens.
    var from = row === -1 ? rows.findIndex(function(r) { return r.chosen === true }) : row
    for (var i = 0, at = from; i < rows.length; i++) {
      at = at === -1 && step < 0 ? rows.length - 1 : (at + step + rows.length) % rows.length
      if (rows[at].note) continue
      row = at
      return
    }
  }

  function pick(list, index) {
    var chosen = rowsOf(list)[index]
    if (!chosen || chosen.note) return
    used()
    close()
    if (list === "layout") keyboard.choose(index)
    else run(chosen.action)
  }

  // Out here so a test can stand in for it.
  property var run: function(action) { Quickshell.execDetached(action === "switch-user" ? ["anarchy-system-switch-user"] : ["anarchy-system", action]) }

  // Enter, on whatever the keyboard is on.
  function activate() {
    if (openList !== "" && row !== -1) pick(openList, row)
    else if (spot === "layout" || spot === "power") toggle(spot)
    else if (spot !== "" && media) {
      used()
      media.runAction(spot, false, media.playerKey(player))
    }
  }

  Process {
    id: powerState
    command: ["bash", "-c", "anarchy-toggle-enabled suspend-off || anarchy-sleep-disabled || echo sleep; anarchy-system-switch-user --available && echo others; lock=\"${XDG_RUNTIME_DIR:-/tmp/anarchy-$EUID}/anarchy-update.lock\"; [[ -f $lock && ! -L $lock ]] && ! flock -n \"$lock\" true && echo updating"]
    stdout: StdioCollector { id: powerText; waitForEnd: true }
    onExited: {
      var lines = String(powerText.text || "").split("\n")
      root.sleepOffered = lines.indexOf("sleep") !== -1
      root.othersHere = lines.indexOf("others") !== -1
      root.updating = lines.indexOf("updating") !== -1
    }
  }
  Component.onCompleted: if (settings.power) powerState.running = true

  // It comes and goes with the music, always in the same place.
  Rectangle {
    id: card
    objectName: "lockMedia"
    x: root.margin
    y: parent.height - height - root.margin
    width: Math.min(400, parent.width / 2 - root.margin * 2)
    height: 88
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.background, 0.72)
    opacity: shown * (root.media && root.player && root.player.isPlaying ? 1 : 1 - root.rest)
    visible: opacity > 0
    property real shown: root.player ? 1 : 0
    Behavior on shown { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }

    // Kept while the card fades, so it doesn't empty first.
    property string title: ""
    property string artist: ""
    property string picture: ""
    readonly property string titleNow: root.player ? LockModel.hintText(root.media.title) : ""
    readonly property string artistNow: root.player ? LockModel.hintText(root.media.artist) : ""
    readonly property string pictureNow: root.player ? LockModel.localPicture(root.media.artUrl) : ""
    onTitleNowChanged: if (root.player) title = titleNow
    onArtistNowChanged: if (root.player) artist = artistNow
    onPictureNowChanged: if (root.player) picture = pictureNow
    Component.onCompleted: { title = titleNow; artist = artistNow; picture = pictureNow }

    Rectangle {
      x: 12
      y: 12
      width: 64
      height: 64
      radius: Math.max(0, Style.cornerRadius - 4)
      color: Util.alpha(Commons.Color.lock.text, 0.1)
      clip: true

      Text {
        textFormat: Text.PlainText
        anchors.centerIn: parent
        visible: art.status !== Image.Ready
        text: "󰝚"
        color: Commons.Color.lock.placeholder
        font.family: Style.font.family
        font.pixelSize: Style.font.display
      }

      SizedImage {
        id: art
        anchors.fill: parent
        crop: true
        url: card.picture
      }
    }

    Column {
      x: 92
      width: controls.x - x - 12
      anchors.verticalCenter: parent.verticalCenter
      spacing: 5

      Text {
        textFormat: Text.PlainText
        width: parent.width
        text: card.title || card.artist
        elide: Text.ElideRight
        color: Commons.Color.lock.text
        font.family: Style.font.family
        font.pixelSize: Style.font.heading
        font.bold: true
      }

      Text {
        textFormat: Text.PlainText
        width: parent.width
        visible: text !== ""
        text: card.title ? card.artist : ""
        elide: Text.ElideRight
        color: Commons.Color.lock.placeholder
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
      }
    }

    Row {
      id: controls
      anchors.right: parent.right
      anchors.rightMargin: 12
      anchors.verticalCenter: parent.verticalCenter

      Repeater {
        model: ["previous", "playPause", "next"]

        Item {
          id: control
          required property string modelData
          readonly property bool able: root.spots.indexOf(modelData) !== -1
          width: 38
          height: 44

          Rectangle {
            anchors.fill: parent
            radius: Math.max(0, Style.cornerRadius - 4)
            color: Util.alpha(Commons.Color.lock.text, control.able && press.containsMouse ? 0.12 : 0)
            border.width: root.spot === control.modelData ? 2 : 0
            border.color: Commons.Color.lock.borderActive
          }

          Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: control.modelData === "previous" ? "󰒮" : control.modelData === "next" ? "󰒭"
              : root.player && root.player.isPlaying ? "󰏤" : "󰐊"
            opacity: control.able ? 1 : 0.35
            color: Commons.Color.lock.text
            font.family: Style.font.family
            font.pixelSize: Style.font.display
          }

          MouseArea {
            id: press
            anchors.fill: parent
            enabled: control.able
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.used()
              root.media.runAction(control.modelData, false, root.media.playerKey(root.player))
            }
          }
        }
      }
    }
  }

  LockButton {
    id: power
    objectName: "lockPower"
    anchors.right: parent.right
    anchors.rightMargin: root.margin
    anchors.bottom: parent.bottom
    anchors.bottomMargin: root.margin
    visible: root.settings.power === true
    opacity: 1 - root.rest
    label: "󰐥"
    labelSize: Style.font.iconLarge + 4
    rows: root.powerRows
    open: root.openList === "power"
    row: open ? root.row : -1
    focused: root.spot === "power"
    onToggled: root.toggle("power")
    onPicked: function(index) { root.pick("power", index) }
  }

  LockButton {
    objectName: "lockLayout"
    anchors.right: parent.right
    // Beside where the power button stands, however wide its list is by now.
    anchors.rightMargin: root.margin + (power.visible ? power.restWidth + 12 : 0)
    anchors.bottom: parent.bottom
    anchors.bottomMargin: root.margin
    restWidth: 76
    visible: root.layouts.length > 1
    // Under the power list while that is open over it.
    opacity: (1 - power.progress) * (1 - root.rest)
    z: open ? 1 : 0
    label: root.keyboard && root.layouts[root.keyboard.index] ? root.layouts[root.keyboard.index].code : ""
    rows: root.layoutRows
    open: root.openList === "layout"
    row: open ? root.row : -1
    focused: root.spot === "layout"
    onToggled: root.toggle("layout")
    onPicked: function(index) { root.pick("layout", index) }
  }
}
