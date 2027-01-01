pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui

// The user's past conversations with Jill, to read or go on with. The keyboard
// stays in the filter, which looks through everything that was asked.
Drawer {
  id: root

  // As the helper tells it, latest first: id, made, turns and asked, which has
  // each request on a line of its own.
  property var chats: []
  // The one on the card.
  property int current: 0
  property string fontFamily: Style.font.menuFamily

  signal chosen(int chat)

  readonly property var found: {
    var words = filter.text.toLowerCase().split(/\s+/)
    return chats.filter(c => words.every(w => c.asked.toLowerCase().indexOf(w) >= 0))
  }

  function when(made) {
    var date = new Date(made * 1000), now = new Date()
    if (date.toDateString() === now.toDateString()) return date.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)
    return date.toLocaleDateString(Qt.locale(), date.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy")
  }

  function choose(index) {
    if (!found[index]) return
    chosen(found[index].id)
    close()
  }

  onEngagedChanged: {
    filter.text = ""
    list.currentIndex = 0
    list.positionViewAtBeginning()
    if (engaged) Qt.callLater(() => filter.forceActiveFocus())
  }

  contentItem: Item {
    TextField {
      id: filter
      width: parent.width
      height: Style.spacing.popupRowHeight
      leftPadding: Style.space(10)
      background: null
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      placeholderText: I18n.t("jill.searchChats")
      placeholderTextColor: Util.alpha(root.foreground, 0.45)
      onTextChanged: list.currentIndex = 0
      onAccepted: root.choose(list.currentIndex)
      Keys.onPressed: function(event) {
        event.accepted = true
        if (event.key === Qt.Key_Escape) root.close()
        else if (event.key === Qt.Key_Down) list.currentIndex = Math.min(list.count - 1, list.currentIndex + 1)
        else if (event.key === Qt.Key_Up) list.currentIndex = Math.max(0, list.currentIndex - 1)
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
      model: root.found
      WheelScroll { flickable: list }
      delegate: Choice {
        required property var modelData
        required property int index
        width: list.width
        foreground: root.foreground
        fontFamily: root.fontFamily
        text: modelData.asked.split("\n")[0]
        detail: root.when(modelData.made)
        marked: modelData.id === root.current
        lit: index === list.currentIndex
        onPicked: root.choose(index)
      }
    }

    Text {
      visible: list.count === 0
      anchors.top: filter.bottom
      anchors.topMargin: Style.space(8)
      x: Style.space(10)
      textFormat: Text.PlainText
      text: root.chats.length ? I18n.t("common.noMatches") : I18n.t("jill.noChats")
      color: Util.alpha(root.foreground, 0.62)
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }
  }
}
