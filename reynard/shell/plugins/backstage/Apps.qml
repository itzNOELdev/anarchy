pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui

// Every app, sorted into paused, slowed down, running and without a window. An app that
// changes group glides to its new place.
Item {
  id: root

  required property var panel
  signal reveal(real top, real height)

  readonly property real rowHeight: Style.space(50)
  readonly property real headHeight: Style.space(30)
  // The app whose limits are open, how far, and the one closing them meanwhile.
  property string openKey: ""
  property string closingKey: ""
  property real openness: 0
  property real limitsHeight: 0
  // The first look puts everything where it is; from then on it moves.
  property bool settled: false

  function extra(key) {
    return key === "" ? 0 : key === openKey ? openness * limitsHeight : key === closingKey ? (1 - openness) * limitsHeight : 0
  }

  // Where every row and heading is.
  readonly property var places: {
    var out = { rows: {}, heads: {}, height: 0 }
    var y = 0
    for (const row of panel.rows) {
      if (row.first) {
        if (y > 0) y += Style.space(8)
        out.heads[row.group] = y
        y += headHeight
      }
      out.rows[row.key] = y
      y += rowHeight + extra(row.key)
    }
    out.height = y
    return out
  }

  implicitHeight: panel.rows.length ? places.height : empty.height

  Connections {
    target: root.panel
    function onOpenedKeyChanged() {
      root.closingKey = root.openKey
      root.openKey = root.panel.openedKey
      opening.restart()
    }
    function onRowsChanged() { root.sync() }
    function onCursorChanged() {
      if (!root.panel.cursorActive) return
      var stop = root.panel.cursor
      if (stop.indexOf("app:") === 0 && root.places.rows[stop.slice(4)] !== undefined) root.reveal(root.places.rows[stop.slice(4)], root.rowHeight)
      else if (stop.indexOf("limit:") === 0) root.reveal(root.places.rows[root.openKey], root.rowHeight + root.limitsHeight)
    }
  }
  NumberAnimation {
    id: opening
    target: root
    property: "openness"
    from: 0
    to: 1
    duration: Style.duration(200)
    easing.type: Easing.Bezier
    easing.bezierCurve: Style.easeOut
    onFinished: if (root.openKey !== "") root.reveal(root.places.rows[root.openKey], root.rowHeight + root.limitsHeight)
  }

  // Kept by key, so that a row stays itself while the numbers in it change.
  ListModel { id: keys }
  function sync() {
    var wanted = {}
    for (const row of panel.rows) wanted[row.key] = true
    for (let i = keys.count - 1; i >= 0; i--) {
      const key = keys.get(i).key
      if (wanted[key]) delete wanted[key]
      else keys.remove(i)
    }
    for (const fresh in wanted) keys.append({ key: fresh })
  }
  Component.onCompleted: {
    openKey = panel.openedKey
    openness = openKey === "" ? 0 : 1
    sync()
    Qt.callLater(function() { root.settled = true })
  }

  component Glide: NumberAnimation {
    duration: Style.duration(240)
    easing.type: Easing.Bezier
    easing.bezierCurve: Style.easeOut
  }

  Text {
    id: empty
    visible: root.panel.rows.length === 0
    textFormat: Text.PlainText
    text: I18n.t("backstage.noApps")
    color: root.panel.dim
    font.family: root.panel.fontFamily
    font.pixelSize: Style.font.body
  }

  Repeater {
    model: [
      { group: "paused", title: I18n.t("backstage.groupPaused") },
      { group: "slowed", title: I18n.t("backstage.groupSlowed") },
      { group: "running", title: I18n.t("backstage.groupRunning") },
      { group: "background", title: I18n.t("backstage.groupBackground") }
    ]
    PanelSectionHeader {
      id: heading
      required property var modelData
      readonly property bool there: root.places.heads[modelData.group] !== undefined
      property real at: 0
      readonly property real wanted: there ? root.places.heads[modelData.group] : at
      onWantedChanged: at = wanted
      Component.onCompleted: at = wanted
      Behavior on at { enabled: root.settled && heading.opacity > 0 && !opening.running; Glide {} }
      y: at
      height: root.headHeight
      verticalAlignment: Text.AlignVCenter
      text: modelData.title
      foreground: root.panel.foreground
      fontFamily: root.panel.fontFamily
      fontSize: Style.font.bodySmall
      opacity: there ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    }
  }

  Repeater {
    model: keys
    AppRow {
      id: row
      required property string key
      panel: root.panel
      appKey: key
      width: root.width
      rowHeight: root.rowHeight
      openness: key === root.openKey ? root.openness : key === root.closingKey ? 1 - root.openness : 0
      onLimitsHeightChanged: if (key === root.openKey && limitsHeight > 0) root.limitsHeight = limitsHeight
      y: root.places.rows[key] === undefined ? 0 : root.places.rows[key]
      Behavior on y { enabled: root.settled && row.there && !opening.running; Glide {} }
      property bool there: false
      opacity: there || !root.settled ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
      Component.onCompleted: Qt.callLater(function() { row.there = true })
    }
  }
}
