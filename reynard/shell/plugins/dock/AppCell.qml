pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One app in the launcher: an icon over its name, or beside it in a list.
Item {
  id: cell

  required property var launcher
  required property var entry
  // Its place in the launcher: from 0, or below it for the recent apps.
  required property int place
  property bool named: launcher.options.names
  property int iconSize: launcher.iconSize

  readonly property bool selected: place === launcher.selectedIndex
  readonly property bool lines: launcher.options.lines
  // The first look marks the app's name, the rest the whole cell.
  readonly property bool classic: launcher.classic

  Rectangle {
    visible: cell.selected && !cell.classic
    anchors.fill: parent
    anchors.margins: cell.lines ? 0 : Style.spacing.xs
    anchors.bottomMargin: cell.lines ? Style.spacing.xs : anchors.margins
    radius: Style.cornerRadius
    color: Commons.Color.menu.selectedBackground

    Rectangle {
      visible: cell.lines && Style.cornerRadius === 0
      width: Style.space(3)
      height: parent.height
      color: Commons.Color.menu.selectedText
    }
  }

  MatchedIcon {
    id: icon
    x: cell.lines ? Style.space(14) : Math.round((cell.width - width) / 2)
    y: cell.lines ? Math.round((cell.height - Style.spacing.xs - height) / 2) : cell.launcher.cellPadding
    width: cell.iconSize
    height: cell.iconSize
    side: cell.iconSize * 2
    source: cell.launcher.appLibrary ? cell.launcher.appLibrary.iconSource(cell.entry.icon) : ""
    matched: !!cell.launcher.appLibrary && cell.launcher.appLibrary.iconMatched(source, cell.entry.id)
    matcher: cell.launcher.appLibrary ? cell.launcher.appLibrary.iconMatcher : null
    // Loaded with the cell, from Qt's image cache after the first
    // open, so icons do not pop in after the grid has appeared.
    asynchronous: false
    mipmap: true
  }

  Rectangle {
    visible: cell.classic && cell.named && cell.selected
    anchors.centerIn: label
    width: Math.min(cell.width - cell.launcher.cellGutter * 2, label.contentWidth + Style.spacing.md * 2)
    height: label.contentHeight + Style.spacing.xs * 2
    radius: Style.cornerRadius
    color: Commons.Color.menu.selectedBackground
  }

  Text {
    id: label
    visible: cell.named
    x: cell.lines ? icon.x + icon.width + Style.space(14) : cell.launcher.cellGutter + (cell.classic ? Style.spacing.md : 0)
    y: cell.lines ? icon.y + Math.round((icon.height - height) / 2) : icon.y + icon.height + cell.launcher.labelGap
    width: cell.width - x - (cell.lines ? enterHint.width + Style.space(24) : x)
    textFormat: Text.PlainText
    text: cell.launcher.appLibrary ? cell.launcher.appLibrary.entryName(cell.entry) : ""
    color: cell.selected ? Commons.Color.menu.selectedText : Commons.Color.menu.text
    font.family: Style.font.menuFamily
    font.pixelSize: cell.lines ? Style.font.subtitle : Style.font.body
    horizontalAlignment: cell.lines ? Text.AlignLeft : Text.AlignHCenter
    verticalAlignment: Text.AlignTop
    wrapMode: cell.lines ? Text.NoWrap : Text.Wrap
    maximumLineCount: cell.lines ? 1 : 2
    elide: Text.ElideRight
  }

  Text {
    id: enterHint
    visible: cell.lines && cell.selected && cell.launcher.options.style === "list"
    anchors.right: parent.right
    anchors.rightMargin: Style.space(14)
    anchors.verticalCenter: label.verticalCenter
    textFormat: Text.PlainText
    text: Commons.I18n.t("launcher.enterKey")
    color: Commons.Color.menu.text
    opacity: 0.5
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.caption
  }

  // The focused app reveals its version beneath its name.
  Text {
    anchors.top: label.bottom
    anchors.topMargin: Style.spacing.xs * 2
    anchors.horizontalCenter: parent.horizontalCenter
    width: label.width
    visible: cell.classic && cell.named && cell.selected
    textFormat: Text.PlainText
    text: cell.launcher.appLibrary ? cell.launcher.appLibrary.version(cell.entry) : ""
    color: Commons.Color.menu.text
    opacity: 0.58
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.caption
    horizontalAlignment: Text.AlignHCenter
    elide: Text.ElideRight
  }

  HoverHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    cursorShape: Qt.PointingHandCursor
    onPointChanged: if (hovered) cell.launcher.hoverOver(cell.place, Qt.point(point.scenePosition.x, point.scenePosition.y))
  }

  DragHandler {
    // Touch and pen drags belong to the scrolling grid.
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    target: null
    grabPermissions: PointerHandler.CanTakeOverFromItems

    function moveTo(point) {
      cell.launcher.dragTo(cell.entry, cell.launcher.onScreen(point))
    }

    onCentroidChanged: if (active) moveTo(centroid.scenePosition)
    onGrabChanged: function(transition, point) {
      if (transition === PointerDevice.GrabExclusive) moveTo(point.scenePosition)
      else if (transition === PointerDevice.UngrabExclusive && cell.launcher.dragging) cell.launcher.dropDrag()
      else if (transition === PointerDevice.CancelGrabExclusive && cell.launcher.dragging) cell.launcher.close()
    }
  }

  TapHandler {
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onTapped: function(point, button) {
      cell.launcher.selectedIndex = cell.place
      if (button === Qt.RightButton) {
        cell.launcher.openMenu(cell.entry, cell.launcher.onScreen(point.scenePosition))
        return
      }
      if (cell.launcher.menuEntry) {
        cell.launcher.menuEntry = null
        return
      }
      cell.launcher.launch(cell.place)
    }
  }
}
