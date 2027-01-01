pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "LauncherModel.js" as LauncherModel

// Every app, in the look the user picked (LauncherModel.js has the five). Type
// to narrow it, arrows to move, Enter to launch.
Item {
  id: root

  property var appLibrary: null
  property var dock: null

  property bool opened: false
  // While an app is dragged out toward the dock, the grid steps aside so the
  // dock shows through, and the app's icon follows the pointer. The grid keeps
  // the pointer for as long as the button is held, and tells the dock where it
  // is.
  property bool dragging: false
  property var dragEntry: null
  property point dragPoint
  // The app waiting on the user to confirm uninstalling it.
  property var uninstallEntry: null
  // The app whose menu is open, and where it opened.
  property var menuEntry: null
  property point menuPoint
  property string filterText: ""
  property int selectedIndex: 0
  property var apps: []
  // The apps launched last, in a row above the grid. A list starts with them
  // instead.
  property var recentApps: []
  property string category: "all"
  readonly property var categoryNames: ({
    all: Commons.I18n.t("launcher.all"),
    work: Commons.I18n.t("launcher.work"),
    media: Commons.I18n.t("launcher.media"),
    games: Commons.I18n.t("launcher.games"),
    system: Commons.I18n.t("launcher.system")
  })

  readonly property var options: LauncherModel.settings(root.dock && root.dock.shell && root.dock.shell.shellConfig ? root.dock.shell.shellConfig.launcher : null)
  onOptionsChanged: root.appsStale = true
  readonly property bool classic: options.style === "grid"
  readonly property bool drawer: options.style === "drawer"
  readonly property bool detailed: options.style === "details"
  readonly property bool recentShown: options.recent && !options.lines && filterText === "" && category === "all" && recentApps.length > 0
  readonly property int recents: recentShown ? recentApps.length : 0
  readonly property var selectedEntry: root.entryAt(selectedIndex)

  readonly property int iconSize: Math.round(options.icon * Style.fontScale)
  readonly property int labelHeight: Math.ceil(labelMetrics.height) * 2
  readonly property int versionHeight: Math.ceil(versionMetrics.height)
  readonly property int cellGutter: Style.spacing.sm
  readonly property int cellPadding: classic ? Style.spacing.lg : Style.space(10)
  readonly property int labelGap: classic ? Style.spacing.md : Style.space(6)
  readonly property int cellWidth: options.lines ? listWidth : classic ? Math.round(iconSize * 2.2) : iconSize + Style.space(48)
  readonly property int cellHeight: options.lines ? iconSize + Style.space(18)
    : cellPadding * 2 + iconSize + (options.names ? labelGap + labelHeight : 0) + (classic && options.names ? Style.spacing.xs + versionHeight : 0)
  readonly property int maxColumns: options.columns
  readonly property int visibleRows: options.rows
  readonly property int listWidth: Math.min(Style.space(detailed ? 330 : 396), panel.width - screenMargin * 2 - inset * 2)
  readonly property int detailsWidth: detailed ? Math.max(0, Math.min(Style.space(450), panel.width - screenMargin * 2 - inset * 2 - listWidth)) : 0
  readonly property int borderWidth: Math.max(1, Style.space(2))
  readonly property int contentMargin: classic ? Style.spacing.panelPadding : Style.space(12)
  readonly property int inset: contentMargin + borderWidth
  readonly property int headerHeight: Math.max(Style.space(36), Style.font.heading + Style.spacing.controlPaddingY * 2)
  readonly property int headerSpacing: classic ? Style.spacing.xl : Style.space(12)
  // The categories stand beside the search where there is room for both.
  readonly property bool categoriesBeside: !classic && gridWidth >= categoryRow.implicitWidth + Style.space(160)
  readonly property int categoriesHeight: options.categories && !categoriesBeside ? categoryRow.implicitHeight + headerSpacing : 0
  readonly property int recentIconSize: Math.round(iconSize * 0.86)
  // At least a row of the grid's, so without recent apps yet one more whole row fits.
  readonly property int recentHeight: options.recent && !options.lines ? Math.max(cellHeight, versionHeight + recentIconSize + cellPadding * 2 + Style.space(12)) : 0
  readonly property int screenMargin: Style.space(40)

  // The card fits whole columns, and the grid sits centered in it so any
  // leftover width splits evenly on both sides.
  readonly property int cardWidth: Math.min(panel.width - screenMargin * 2, maxColumns * cellWidth + detailsWidth + inset * 2)
  readonly property int columns: options.lines ? 1 : Math.max(1, Math.floor((cardWidth - inset * 2) / cellWidth))
  readonly property int gridWidth: columns * cellWidth
  // Until the window has its screen's size, every column is taken to fit.
  readonly property int recentRoom: panel.geometryReady ? columns : options.columns
  onRecentRoomChanged: {
    if (options.lines || recentApps.length <= recentRoom) return
    recentApps = recentApps.slice(0, recentRoom)
    selectedIndex = Math.max(-recents, selectedIndex)
    appsStale = true
  }
  readonly property int cardHeight: Math.min(panel.height - screenMargin * 2, inset * 2 + headerHeight + categoriesHeight + headerSpacing + recentHeight + visibleRows * cellHeight)

  function entryAt(index) {
    return (index < 0 ? root.recentApps[root.recentApps.length + index] : root.apps[index]) || null
  }

  // The pointer selects once it moves, not by where it happens to rest when the
  // launcher opens or the grid scrolls under it.
  property var pointerRest: null
  function hoverOver(place, point) {
    var rest = root.pointerRest
    root.pointerRest = point
    if (!rest || (rest.x === point.x && rest.y === point.y)) return
    if (!root.dragging && !root.menuEntry) root.selectedIndex = place
  }

  function onScreen(point) {
    return panel.contentItem.mapFromItem(null, point.x, point.y)
  }

  function open() {
    if (root.appLibrary) {
      root.appLibrary.refreshIcons()
      root.appLibrary.refreshVersions()
    }
    // The cells from last time are reused when nothing changed, so the grid
    // opens with its icons already drawn.
    if (root.appsStale || root.filterText !== "" || root.category !== "all" || root.apps.length === 0) {
      root.filterText = ""
      root.category = "all"
      root.rebuild()
    } else {
      grid.positionViewAtBeginning()
    }
    root.selectedIndex = -root.recents
    root.pointerRest = null
    root.opened = true
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    if (root.dragging && root.dock) root.dock.endExternalDrag()
    root.opened = false
    root.uninstallEntry = null
    root.dragging = false
    root.dragEntry = null
    root.menuEntry = null
  }

  function dragTo(entry, point) {
    if (!root.dragging) {
      root.menuEntry = null
      root.dragEntry = entry
      root.dragging = true
    }
    root.dragPoint = point
    if (root.dock) root.dock.moveExternalDrag(panel.screen, point.x, point.y)
  }

  function dropDrag() {
    var entry = root.dragEntry
    if (entry && root.dock) root.dock.dropExternalDrag(panel.screen, root.dragPoint.x, root.dragPoint.y, String(entry.id || ""))
    root.close()
  }

  function requestUninstall(entry) {
    if (!entry) return
    root.menuEntry = null
    uninstallConfirm.selectedIndex = 1
    root.uninstallEntry = entry
  }

  function cancelUninstall() {
    root.uninstallEntry = null
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function confirmUninstall() {
    var entry = root.uninstallEntry
    root.uninstallEntry = null
    // The grid stays open: the app drops out of it once it is gone, and only
    // an uninstall that needs a terminal closes it.
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
    if (entry && root.appLibrary) root.appLibrary.remove(entry.id, root.appLibrary.entryName(entry))
  }

  function openMenu(entry, point) {
    root.menuEntry = entry
    root.menuPoint = point
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function rebuild() {
    root.appsStale = false
    var rows = root.appLibrary ? root.appLibrary.sortedEntries(root.filterText) : []
    var entries = rows.map(function(row) { return row.entry })
    // Searching leaves the recent apps as they were, hidden.
    if (root.filterText === "") {
      root.recentApps = root.options.recent && root.appLibrary
        ? LauncherModel.recentEntries(root.appLibrary.recentIds, entries, root.options.lines ? 5 : root.recentRoom) : []
    }
    if (root.category !== "all")
      entries = entries.filter(function(entry) { return LauncherModel.category(entry.categories) === root.category })
    else if (root.options.lines && root.filterText === "")
      entries = root.recentApps.concat(entries.filter(function(entry) { return root.recentApps.indexOf(entry) < 0 }))
    root.apps = entries
    root.selectedIndex = Math.max(-root.recents, Math.min(root.selectedIndex, root.apps.length - 1))
    grid.positionViewAtBeginning()
  }

  // Apps came or went while the grid is open: keep the user where they were.
  function refresh() {
    var position = grid.contentY
    root.rebuild()
    grid.forceLayout()
    grid.contentY = Math.max(0, Math.min(position, grid.contentHeight - grid.height))
  }

  function setFilter(text) {
    root.filterText = text
    root.selectedIndex = 0
    root.rebuild()
  }

  function setCategory(category) {
    root.category = category
    root.selectedIndex = 0
    root.rebuild()
  }

  function stepCategory(step) {
    var all = LauncherModel.CATEGORIES
    root.setCategory(all[(all.indexOf(root.category) + step + all.length) % all.length])
  }

  function select(dx, dy) {
    if (root.apps.length === 0) return
    root.selectedIndex = LauncherModel.moved(root.selectedIndex, dx, dy, root.columns, root.recents, root.apps.length)
    if (root.selectedIndex >= 0) grid.positionViewAtIndex(root.selectedIndex, GridView.Contain)
  }

  function actionsOf(entry) {
    return entry && entry.actions ? Array.from(entry.actions).filter(function(action) { return !/^new-?window$/i.test(action.id) }).slice(0, 2) : []
  }

  function runAction(entry, action) {
    if (!entry || !action || !root.appLibrary) return
    root.close()
    root.appLibrary.launchAction(entry, action)
  }

  function showWindow(window) {
    root.close()
    if (root.dock) root.dock.bringForward(window)
  }

  function togglePinned(entry) {
    var id = entry ? String(entry.id || "") : ""
    if (id && root.dock) root.dock.setPinned(id, !root.dock.isPinned(id))
  }

  function launch(index) {
    root.launchEntry(root.entryAt(index))
  }

  function launchEntry(entry) {
    if (!entry || !root.appLibrary) return
    root.close()
    if (root.dock) root.dock.launchEntry(entry)
    else root.appLibrary.launch(entry.id, root.appLibrary.entryName(entry))
  }

  FontMetrics {
    id: labelMetrics
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.body
  }

  FontMetrics {
    id: versionMetrics
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.caption
  }

  // Apps installed or removed while the grid is closed are picked up when it
  // next opens.
  property bool appsStale: false

  Connections {
    target: root.appLibrary
    ignoreUnknownSignals: true
    function onRecentIdsChanged() { if (root.options.recent) root.appsStale = true }
    function onAppsChanged() {
      if (root.opened) root.refresh()
      else root.appsStale = true
    }
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "reynard-dock-apps"
    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
      opacity: root.dragging ? 0 : 1

      Behavior on opacity {
        id: scrimFade
        NumberAnimation { duration: Style.duration(scrimFade.targetValue > 0 ? Style.openDuration : Style.closeDuration); easing.type: Easing.OutCubic }
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: {
        if (root.menuEntry) root.menuEntry = null
        else root.close()
      }
    }

    BorderSurface {
      id: card
      scale: panel.entranceScale
      width: root.cardWidth
      height: root.cardHeight
      // The drawer comes out of the dock's edge of the screen, past the dock
      // while it is out.
      readonly property string edge: root.drawer ? (root.dock ? root.dock.position : "bottom") : ""
      readonly property var beside: root.drawer && root.opened && root.dock ? root.dock.dockOn(panel.screen) : null
      readonly property real depth: Style.gapsOut + (beside && beside.contentShown ? beside.standingDepth : 0) - (1 - panel.entranceScale) * Style.space(1500)
      transformOrigin: edge === "bottom" ? Item.Bottom : edge === "top" ? Item.Top : edge === "left" ? Item.Left : edge === "right" ? Item.Right : Item.Center
      x: edge === "left" ? depth : edge === "right" ? panel.width - width - depth : Math.round((panel.width - width) / 2)
      y: edge === "top" ? depth : edge === "bottom" ? panel.height - height - depth : Math.round((panel.height - height) / 2)
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, root.borderWidth)
      padding: root.contentMargin
      opacity: root.dragging ? 0 : 1

      Behavior on opacity {
        id: cardFade
        NumberAnimation { duration: Style.duration(cardFade.targetValue > 0 ? Style.openDuration : Style.closeDuration); easing.type: Easing.OutCubic }
      }

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: root.menuEntry = null
      }

      ConfirmDialog {
        id: uninstallConfirm

        anchors.fill: parent
        opened: !!root.uninstallEntry
        z: 10
        message: Commons.I18n.t("common.uninstallConfirm").arg(root.uninstallEntry && root.appLibrary ? root.appLibrary.entryName(root.uninstallEntry) : "")
        confirmText: Commons.I18n.t("common.uninstall")
        background: Commons.Color.menu.background
        foreground: Commons.Color.menu.text
        scrim: Commons.Color.menu.scrim
        selectedBackground: Commons.Color.menu.selectedBackground
        selectedText: Commons.Color.menu.selectedText
        fontFamily: Style.font.menuFamily
        cornerRadius: Style.cornerRadius
        onCanceled: root.cancelUninstall()
        onConfirmed: root.confirmUninstall()
      }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (root.uninstallEntry) {
            if (uninstallConfirm.handleKey(event)) event.accepted = true
            return
          }
          if (event.key === Qt.Key_Delete) {
            root.requestUninstall(root.selectedEntry)
          } else if (event.key === Qt.Key_Escape) {
            if (root.menuEntry) root.menuEntry = null
            else if (root.filterText) root.setFilter("")
            else root.close()
          } else if (root.options.categories && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
            root.stepCategory(event.key === Qt.Key_Tab ? 1 : -1)
          } else if (root.detailed && event.modifiers === Qt.ControlModifier && event.key === Qt.Key_D) {
            root.togglePinned(root.selectedEntry)
          } else if (root.detailed && event.modifiers === Qt.ControlModifier && (event.key === Qt.Key_1 || event.key === Qt.Key_2)) {
            root.runAction(root.selectedEntry, root.actionsOf(root.selectedEntry)[event.key - Qt.Key_1])
          } else if (Util.editsFilter(event, root.filterText)) {
            root.setFilter(Util.editedFilter(event, root.filterText))
          } else if (Util.readingKey(event) === Qt.Key_Left) {
            root.select(-1, 0)
          } else if (Util.readingKey(event) === Qt.Key_Right) {
            root.select(1, 0)
          } else if (event.key === Qt.Key_Up) {
            root.select(0, -1)
          } else if (event.key === Qt.Key_Down) {
            root.select(0, 1)
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.launch(root.selectedIndex)
          } else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
            root.setFilter(root.filterText + event.text)
          } else {
            return
          }
          event.accepted = true
        }
      }

      Column {
        width: root.gridWidth + root.detailsWidth
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: card.contentTopInset
        anchors.bottomMargin: card.contentBottomInset
        spacing: root.headerSpacing

        Item {
          x: root.classic ? root.cellGutter : 0
          width: parent.width - x * 2
          height: root.headerHeight + root.categoriesHeight

          Rectangle {
            width: parent.width
            height: root.headerHeight
            radius: Style.cornerRadius
            color: root.classic ? Util.alpha(Commons.Color.menu.text, 0.06) : "transparent"

            Text {
              id: searchGlyph
              visible: !root.classic
              x: Style.space(12)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: "\u{F0349}"
              color: Commons.Color.menu.selectedText
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.heading
            }

            Text {
              id: searchText
              x: searchGlyph.visible ? searchGlyph.x + searchGlyph.width + Style.space(12) : Style.spacing.controlPaddingX
              width: parent.width - x - (root.options.categories && root.categoriesBeside ? categoryRow.width + Style.spacing.md : Style.spacing.controlPaddingX)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              // Without names under the icons, the selected one's stands here.
              text: root.filterText || (!root.options.names && root.selectedEntry && root.appLibrary ? root.appLibrary.entryName(root.selectedEntry) : Commons.I18n.t("dock.searchApps"))
              color: Commons.Color.menu.text
              opacity: root.filterText ? 1 : 0.58
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.heading
              elide: Text.ElideRight
            }

            Rectangle {
              visible: !root.classic && root.filterText !== ""
              x: searchText.x + searchText.contentWidth + Style.spacing.xs
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(2)
              height: Style.font.heading * 1.2
              color: Commons.Color.menu.selectedText
            }
          }

          Row {
            id: categoryRow
            visible: root.options.categories
            x: root.categoriesBeside ? parent.width - width : Math.round((parent.width - width) / 2)
            y: root.categoriesBeside ? Math.round((root.headerHeight - height) / 2) : root.headerHeight + root.headerSpacing

            Repeater {
              model: LauncherModel.CATEGORIES

              Rectangle {
                id: chip
                required property string modelData
                readonly property bool current: modelData === root.category
                width: chipLabel.implicitWidth + Style.space(24)
                height: Style.space(30)
                radius: Style.cornerRadius
                color: current || chipMouse.containsMouse ? Commons.Color.menu.selectedBackground : "transparent"

                Text {
                  id: chipLabel
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.categoryNames[chip.modelData]
                  color: chip.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
                  opacity: chip.current ? 1 : 0.7
                  font.family: Style.font.menuFamily
                  font.pixelSize: Style.font.body
                }
                MouseArea {
                  id: chipMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.setCategory(chip.modelData)
                }
              }
            }
          }

          Rectangle {
            visible: !root.classic
            x: -root.contentMargin
            y: parent.height + Math.round(root.headerSpacing / 2)
            width: parent.width + root.contentMargin * 2
            height: 1
            color: Util.alpha(Commons.Color.menu.text, 0.12)
          }
        }

        Item {
          id: body
          width: parent.width
          height: parent.height - y

          Item {
            id: recentRow
            visible: root.recentShown
            width: parent.width
            height: visible ? root.recentHeight : 0

            Text {
              id: recentTitle
              x: Style.space(12)
              textFormat: Text.PlainText
              text: Commons.I18n.t("launcher.recent")
              color: Commons.Color.menu.text
              opacity: 0.5
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.caption
            }

            Row {
              y: Math.round((recentRow.height + recentTitle.height - Style.space(6) - height) / 2)

              Repeater {
                model: root.recentShown ? root.recentApps : []

                AppCell {
                  required property int index
                  required property var modelData
                  launcher: root
                  entry: modelData
                  place: index - root.recentApps.length
                  named: false
                  iconSize: root.recentIconSize
                  width: root.cellWidth
                  height: iconSize + root.cellPadding * 2
                }
              }
            }

            Rectangle {
              y: parent.height - Style.space(6)
              x: Style.space(8)
              width: parent.width - x * 2
              height: 1
              color: Util.alpha(Commons.Color.menu.text, 0.1)
            }
          }

          GridView {
            id: grid
            objectName: "appGrid"
            anchors.top: recentRow.bottom
            anchors.bottom: parent.bottom
            width: root.gridWidth
            model: root.apps
            clip: true
            cellWidth: root.cellWidth
            cellHeight: root.cellHeight
            boundsBehavior: Flickable.StopAtBounds

            // Mouse wheels keep the grid's own scrolling.
            WheelHandler {
              acceptedDevices: PointerDevice.TouchPad
              target: null
              onWheel: function(event) {
                var bottom = grid.originY + Math.max(0, grid.contentHeight - grid.height)
                grid.contentY = Math.max(grid.originY, Math.min(bottom, grid.contentY - event.pixelDelta.y * Style.touchpadScrollFactor))
              }
            }

            delegate: AppCell {
              required property int index
              required property var modelData
              launcher: root
              entry: modelData
              place: index
              width: root.cellWidth - (root.options.lines ? Style.space(12) : 0)
              height: root.cellHeight
            }
          }

          Text {
            anchors.centerIn: grid
            width: Math.min(implicitWidth, grid.width)
            visible: root.apps.length === 0
            textFormat: Text.PlainText
            text: root.filterText ? Commons.I18n.t("dock.noAppsMatch").arg(root.filterText) : Commons.I18n.t("launcher.noApps")
            color: Commons.Color.menu.text
            opacity: 0.7
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.title
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
          }

          Rectangle {
            visible: root.detailed
            x: root.gridWidth
            y: -Math.round(root.headerSpacing / 2)
            width: 1
            height: parent.height - y + root.contentMargin
            color: Util.alpha(Commons.Color.menu.text, 0.12)
          }

          Loader {
            active: root.detailed
            x: root.gridWidth + Style.space(24)
            y: Style.space(12)
            width: root.detailsWidth - Style.space(36)
            height: parent.height - y
            sourceComponent: AppDetails { launcher: root }
          }
        }
      }
    }
    // The dragged app's icon, under the pointer.
    MatchedIcon {
      visible: root.dragging && !!root.dragEntry
      x: root.dragPoint.x - width / 2
      y: root.dragPoint.y - height / 2
      width: root.iconSize
      height: root.iconSize
      side: root.iconSize * 2
      source: root.dragEntry && root.appLibrary ? root.appLibrary.iconSource(root.dragEntry.icon) : ""
      matched: !!root.dragEntry && !!root.appLibrary && root.appLibrary.iconMatched(source, root.dragEntry.id)
      matcher: root.appLibrary ? root.appLibrary.iconMatcher : null
      mipmap: true
    }

    // Right-click on an app: open it, or keep it in the dock or take it out.
    BorderSurface {
      id: menu
      objectName: "appGridMenu"

      // The app it was opened on, kept until it has faded out.
      property var entry: null
      readonly property bool open: !!root.menuEntry && !root.dragging
      property real shown: open ? 1 : 0
      Behavior on shown {
        id: menuShowing
        NumberAnimation {
          duration: Style.duration(menuShowing.targetValue > 0 ? Style.openDuration : Style.closeDuration)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }
      Connections {
        target: root
        function onMenuEntryChanged() { if (root.menuEntry) menu.entry = root.menuEntry }
      }
      readonly property bool pinned: !!entry && !!root.dock && root.dock.isPinned(String(entry.id || ""))

      visible: shown > 0
      enabled: open
      opacity: shown
      scale: Style.closedScale + (1 - Style.closedScale) * shown
      transformOrigin: Item.TopLeft
      // The rows fill the menu, so what they need is asked of their labels.
      readonly property real rowsWidth: menuColumn.children.reduce((widest, row) => row.visible ? Math.max(widest, row.contentWidth) : widest, 0)
      width: Math.max(Style.space(160), Math.ceil(rowsWidth)) + padding * 2
      height: menuColumn.implicitHeight + padding * 2
      x: Math.min(root.menuPoint.x, panel.width - width - Style.gapsOut)
      y: Math.min(root.menuPoint.y, panel.height - height - Style.gapsOut)
      radius: Style.cornerRadius
      color: Commons.Color.popups.background
      borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
      padding: Style.spacing.sm

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
      }

      Column {
        id: menuColumn
        x: menu.contentLeftInset
        y: menu.contentTopInset
        width: menu.width - menu.contentLeftInset - menu.contentRightInset

        MenuRow {
          text: Commons.I18n.t("dock.open")
          onTriggered: {
            var entry = menu.entry
            root.close()
            if (entry && root.dock) root.dock.launchEntry(entry)
            else if (entry && root.appLibrary) root.appLibrary.launch(entry.id, root.appLibrary.entryName(entry))
          }
        }

        MenuRow {
          visible: !!root.dock
          text: menu.pinned ? Commons.I18n.t("dock.removeFromDock") : Commons.I18n.t("dock.keepInDock")
          onTriggered: {
            if (root.dock && menu.entry) root.dock.setPinned(String(menu.entry.id || ""), !menu.pinned)
            root.menuEntry = null
          }
        }

        MenuRow {
          readonly property string icon: menu.entry && root.appLibrary ? root.appLibrary.iconSource(menu.entry.icon) : ""
          readonly property bool matched: icon !== "" && root.appLibrary.iconMatched(icon, menu.entry.id)
          visible: icon !== "" && root.appLibrary.iconMatchable(icon)
          text: matched ? Commons.I18n.t("dock.keepOriginalIcon") : Commons.I18n.t("dock.matchIcon")
          onTriggered: {
            root.appLibrary.setIconMatched(menu.entry.id, !matched)
            root.menuEntry = null
          }
        }

        MenuRow {
          text: Commons.I18n.t("dock.uninstall")
          onTriggered: root.requestUninstall(menu.entry)
        }
      }
    }
  }

  component MenuRow: Rectangle {
    id: row

    property string text: ""
    readonly property real contentWidth: label.implicitWidth + Style.spacing.controlPaddingX * 2
    signal triggered()

    width: parent ? parent.width : 0
    height: visible ? Style.spacing.popupRowHeight : 0
    radius: Style.cornerRadius
    color: rowMouse.containsMouse ? Style.hoverFill : "transparent"

    Text {
      id: label
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: Style.spacing.controlPaddingX
      textFormat: Text.PlainText
      text: row.text
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }

    MouseArea {
      id: rowMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: row.triggered()
    }
  }
}
