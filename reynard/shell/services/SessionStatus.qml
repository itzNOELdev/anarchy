pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// What the startup cover says while the apps of the last session open behind it,
// under the logo: their icons, lit as each is ready, how far it is, and which one
// is being waited for. Or, before anything opens, whether to open them. The keys
// are Hyprland's (default/hypr/reopen.lua), as the windows behind have the focus.
Item {
  id: root

  // BackgroundIntro
  property var intro: null
  property var appLibrary: null
  readonly property var session: intro ? intro.session : null
  readonly property bool asking: !!session && session.state === "ask"
  readonly property var apps: session && session.apps ? session.apps : []
  readonly property int ready: {
    var count = 0
    for (const app of apps) if (app.state !== "waiting") count += 1
    return count
  }
  readonly property var current: {
    for (const app of apps) if (app.state === "waiting") return app
    return null
  }
  // While it asks: the ones that are not left out, and the one the keys or the pointer
  // are on.
  readonly property int wanted: apps.filter(function(app) { return !app.left }).length
  property int hovered: -1
  readonly property int at: !asking ? -1 : hovered >= 0 ? hovered : (session.at || 0) - 1
  // One app holds up the rest.
  readonly property bool slow: !!intro && intro.sessionSlow
  readonly property color text: Commons.Color.splashForeground
  readonly property color dim: Qt.alpha(text, 0.55)
  readonly property color background: Commons.Color.splashBackground
  // Of the logo above, in this item.
  property real logoBottom: height / 2
  property bool shown: false

  function tell(code) {
    Quickshell.execDetached(["hyprctl", "eval", code])
  }

  opacity: shown ? 1 : 0
  Behavior on opacity {
    NumberAnimation { duration: Style.duration(250); easing.type: Easing.OutCubic }
  }

  component Words: Text {
    textFormat: Text.PlainText
    color: root.text
    font.family: Style.font.family
    font.pixelSize: Math.round(Style.font.body * 1.2)
    elide: Text.ElideRight
  }

  component KeyCap: Rectangle {
    property alias text: caption.text
    property color tone: root.dim
    implicitWidth: caption.implicitWidth + 18
    implicitHeight: caption.implicitHeight + 8
    radius: Style.cornerRadius
    color: "transparent"
    border.color: tone
    border.width: 1
    Words {
      id: caption
      anchors.centerIn: parent
      color: parent.tone
      font.pixelSize: Style.font.body
    }
  }

  // An app's icon from the set in use. The set's own folder is known before the
  // shell has read what is in it.
  component AppMark: MatchedIcon {
    id: mark
    required property var modelData
    readonly property bool lit: root.asking || modelData.state !== "waiting"
    property int attempt: 0
    readonly property var places: {
      var icon = String(modelData.icon || "")
      var known = icon.charAt(0) === "/" ? Util.fileUrl(icon) : icon ? Util.fileUrl(Quickshell.env("HOME") + "/.local/state/reynard/current/icons/" + icon + ".svg") : ""
      var found = root.appLibrary ? root.appLibrary.iconSource(icon) : ""
      return [known, found].filter(function(place) { return place !== "" })
    }
    width: Style.space(44)
    height: width
    side: Math.ceil(width * 2)
    source: places[Math.min(attempt, places.length - 1)] || ""
    matcher: root.appLibrary ? root.appLibrary.iconMatcher : null
    matched: attempt > 0 && !!root.appLibrary && root.appLibrary.iconMatchable(source)
    onStatusChanged: if (status === Image.Error && attempt < places.length - 1) attempt += 1
    opacity: status !== Image.Ready ? 0 : root.asking && modelData.left ? 0.22 : lit ? (modelData.state === "failed" ? 0.4 : 1) : modelData === root.current ? 0.6 : 0.22
    Behavior on opacity {
      NumberAnimation { duration: Style.duration(250); easing.type: Easing.OutCubic }
    }
  }

  // Which app the pointer or the keys are on.
  component Around: Rectangle {
    property bool on: false
    anchors.fill: parent
    anchors.margins: -Style.space(8)
    radius: Style.cornerRadius
    color: "transparent"
    border.color: root.text
    border.width: 1
    opacity: on ? 0.7 : 0
    Behavior on opacity {
      NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
    }
  }

  Column {
    id: report
    anchors.horizontalCenter: parent.horizontalCenter
    y: root.logoBottom + Style.space(52)
    width: Math.min(Style.space(420), root.width - Style.space(80))
    spacing: Style.space(26)

    Words {
      visible: root.asking
      anchors.horizontalCenter: parent.horizontalCenter
      text: I18n.t("startup.ask")
      font.pixelSize: Math.round(Style.font.body * 1.5)
    }

    Grid {
      id: marks
      anchors.horizontalCenter: parent.horizontalCenter
      columns: Math.max(1, Math.min(12, root.apps.length))
      spacing: Style.space(22)
      Repeater {
        // By place, so that an app getting ready lights its icon and nothing else.
        model: root.apps.length
        Item {
          id: place
          required property int index
          readonly property var app: root.apps[index] || ({})
          width: Style.space(44)
          height: width
          AppMark {
            modelData: place.app
          }
          Around { on: root.at === place.index }
          MouseArea {
            anchors.fill: parent
            anchors.margins: -Style.space(11)
            hoverEnabled: true
            enabled: root.asking && root.shown
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: if (containsMouse) root.hovered = place.index; else if (root.hovered === place.index) root.hovered = -1
            onClicked: root.tell("o.session.pick(" + (place.app.launch || 0) + ")")
          }
        }
      }
    }

    Item {
      visible: !root.asking
      width: parent.width
      height: Style.space(4)
      Rectangle {
        anchors.fill: parent
        radius: Math.min(height / 2, Style.cornerRadius)
        color: Qt.alpha(root.text, 0.14)
        Rectangle {
          width: parent.width * (root.apps.length > 0 ? root.ready / root.apps.length : 0)
          height: parent.height
          radius: parent.radius
          color: root.text
          Behavior on width {
            NumberAnimation { duration: Style.duration(250); easing.type: Easing.OutCubic }
          }
        }
      }
    }

    Item {
      visible: !root.asking
      width: parent.width
      height: opening.implicitHeight
      Words {
        id: opening
        anchors.left: parent.left
        anchors.right: count.left
        anchors.rightMargin: Style.space(16)
        // The last one stays named until the desktop shows.
        property string name: ""
        readonly property string waiting: root.current ? root.current.name : ""
        onWaitingChanged: if (waiting) name = waiting
        Component.onCompleted: name = waiting
        text: name ? (root.slow ? I18n.t("startup.stillOpening") : I18n.t("startup.opening")).arg(name) : ""
      }
      Words {
        id: count
        anchors.right: parent.right
        color: root.dim
        text: I18n.t("startup.count").arg(root.ready).arg(root.apps.length)
      }
    }

    Words {
      visible: root.asking
      anchors.horizontalCenter: parent.horizontalCenter
      color: root.dim
      font.pixelSize: Style.font.body
      text: {
        // The room is kept, so nothing moves as the pointer goes over the icons.
        var app = root.apps[root.at]
        if (app) return (app.left ? I18n.t("startup.staysClosed") : I18n.t("startup.opens")).arg(app.name)
        if (!root.session || !root.session.saved) return ""
        var saved = new Date(root.session.saved * 1000), now = new Date()
        var time = saved.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)
        var when = saved.toDateString() === now.toDateString() ? I18n.t("startup.today").arg(time)
          : I18n.t("startup.day").arg(saved.toLocaleDateString(Qt.locale(), now - saved < 6 * 86400000 ? "dddd" : "d MMMM")).arg(time)
        return I18n.t("startup.from").arg(I18n.tn("startup.apps", root.wanted).arg(root.wanted)).arg(I18n.tn("startup.workspaces", root.session.workspaces).arg(root.session.workspaces)).arg(when)
      }
    }

    Row {
      visible: root.asking
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(14)
      Repeater {
        model: [{ text: I18n.t("startup.continue"), yes: true }, { text: I18n.t("startup.fresh"), yes: false }]
        Rectangle {
          id: answer
          required property var modelData
          width: Style.space(170)
          height: Style.space(42)
          radius: Style.cornerRadius
          color: modelData.yes ? root.text : over.containsMouse ? Qt.alpha(root.text, 0.1) : "transparent"
          border.color: modelData.yes ? root.text : root.dim
          border.width: 1
          Words {
            anchors.centerIn: parent
            text: answer.modelData.text
            color: answer.modelData.yes ? root.background : root.text
          }
          MouseArea {
            id: over
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.asking && root.shown
            cursorShape: Qt.PointingHandCursor
            onClicked: root.tell("o.session.answer(" + answer.modelData.yes + ")")
          }
        }
      }
    }
  }

  Item {
    id: skip
    property color tone: root.slow || skipArea.containsMouse ? root.text : root.dim
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Style.space(56)
    width: keys.width + Style.space(24)
    height: keys.height + Style.space(16)
    Behavior on tone {
      ColorAnimation { duration: Style.duration(250) }
    }

    Row {
      id: keys
      anchors.centerIn: parent
      spacing: Style.space(10)
      component Between: Words {
        anchors.verticalCenter: parent.verticalCenter
        color: skip.tone
        font.pixelSize: Style.font.body
      }
      KeyCap { text: root.asking ? I18n.t("startup.enter") : I18n.t("startup.space"); tone: skip.tone }
      Between { text: root.asking ? I18n.t("startup.continue") : I18n.t("startup.or") }
      Item { visible: root.asking; width: Style.space(16); height: 1 }
      KeyCap { text: root.asking ? I18n.t("startup.escape") : I18n.t("startup.enter"); tone: skip.tone }
      Between { text: root.asking ? I18n.t("startup.fresh") : I18n.t("startup.skip") }
      Item { visible: root.asking; width: Style.space(16); height: 1 }
      KeyCap { visible: root.asking; text: "\u2190 \u2192"; tone: skip.tone }
      KeyCap { visible: root.asking; text: I18n.t("startup.space"); tone: skip.tone }
      Between { visible: root.asking; text: I18n.t("startup.leaveOut") }
    }

    MouseArea {
      id: skipArea
      anchors.fill: parent
      hoverEnabled: true
      enabled: !root.asking && root.shown
      cursorShape: Qt.PointingHandCursor
      onClicked: root.tell("o.session.skip()")
    }
  }
}
