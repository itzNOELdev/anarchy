pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockModel.js" as DockModel

// One screen's dock. Mapped only while this screen is on a workspace that has
// one, so a session with the tiled dock turned off holds no live layer surface
// and dmabuf swapchain on its tiled workspaces. Under a fullscreen window it
// stays mapped and as it was, since the compositor keeps it out of sight:
// mapping it again would bring the dock in several frames late on the way
// back to a workspace that shows it.
PanelWindow {
  id: window
  visible: window.present


  property var dock: null

  readonly property string position: dock ? dock.position : "bottom"
  readonly property bool vertical: dock ? dock.vertical : false
  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property var workspace: monitor ? monitor.activeWorkspace : null
  readonly property int workspaceId: workspace ? workspace.id : -1
  // The most fullscreen window on the workspace, as Hyprland counts it: 1 is
  // maximized, and 2 or 3 fullscreen.
  readonly property int fullscreenMode: currentFullscreenMode()

  function currentFullscreenMode() {
    var mode = 0
    var toplevels = Hyprland.toplevels.values
    for (let i = 0; i < toplevels.length; i++) {
      const toplevel = toplevels[i]
      if (!toplevel.workspace || toplevel.workspace.id !== workspaceId) continue
      const ipc = toplevel.lastIpcObject
      mode = Math.max(mode, ipc && ipc.fullscreen ? ipc.fullscreen : 0)
    }
    return mode
  }

  // Whether a fullscreen window is over the dock, worked out afresh: asked in
  // the middle of a switch of workspace, the properties above may not have
  // caught up with it yet.
  function covered() {
    return currentFullscreenMode() >= 2
  }
  readonly property bool floating: !!dock && dock.isFloating(workspaceId)
  // Whether the workspace has a window on it. One minimized to the dock waits
  // on a workspace of its own, so it does not count.
  readonly property bool occupied: {
    var toplevels = Hyprland.toplevels.values
    for (let i = 0; i < toplevels.length; i++) {
      if (toplevels[i].workspace && toplevels[i].workspace.id === workspaceId) return true
    }
    return false
  }
  // An auto dock is glassy once its workspace has a window, and clear on
  // the wallpaper of an empty one.
  readonly property bool glassy: !!dock && (dock.background === "glassy" || (dock.background === "auto" && occupied))
  readonly property bool opaque: !!dock && dock.background === "opaque"
  readonly property bool shelved: glassy || opaque
  readonly property bool present: !!dock && dock.visibility !== "off" && (floating || !!workspace)
  readonly property bool shown: present && (fullscreenMode < 2 || raised)
  // A hidden dock waits off screen until the pointer reaches its edge, and
  // stays while the pointer, a menu, or a drag still needs it. As it comes, the
  // dock stays out on an empty workspace, where it is the way to start
  // something, and hides once the workspace has a window. It can also be set to
  // float over the windows, always or until the active one is where it stands,
  // or to hide always. A maximized window hides a floating dock too, so it can
  // still be called up. A dock with space of its own is never in the way.
  readonly property bool reserves: !!dock && dock.visibility === "always"
  readonly property bool autohide: {
    if (!dock || reserves) return false
    if (dock.visibility === "smart") return dodging
    return dock.visibility === "hidden" || fullscreenMode === 1 || (dock.visibility === "first-app" && occupied)
  }

  // How far the dock stands into the screen, up to its shelf's inward edge.
  readonly property int standingDepth: gap + slotDepth - shelf.inset

  // Where a smart dock stands in the layout, as Hyprland is told it.
  readonly property string dodgeArea: {
    if (!dock || !dock.dodges || !monitor) return ""
    var at = window.origin()
    var length = (vertical ? body.height : body.width) + shelf.past * 2
    var along = Math.round(((vertical ? window.height : window.width) - length) / 2)
    var across = position === "right" ? window.width - standingDepth : position === "bottom" ? window.height - standingDepth : 0
    return "[" + JSON.stringify(monitor.name) + "] = { x = " + (monitor.x + at.x + (vertical ? across : along))
      + ", y = " + (monitor.y + at.y + (vertical ? along : across))
      + ", width = " + (vertical ? standingDepth : length)
      + ", height = " + (vertical ? length : standingDepth) + " }"
  }
  onDodgeAreaChanged: if (dock) Qt.callLater(dock.watchDodge)

  // Whether the active window is there. The dock makes way at once, and comes
  // back once the window has stayed clear a moment: focus passing from one
  // window to the next is not a gap to show in. On a workspace just switched to
  // it is where it belongs at once. The answer can come before or after the
  // switch itself, and counts once both are in.
  readonly property var dodgeReport: dock && dock.dodges && monitor ? dock.dodgeReports[monitor.name] || null : null
  property int dodgeWorkspace: -1
  property bool dodging: false
  onDodgeReportChanged: applyDodge()

  function applyDodge() {
    if (!dodgeReport || dodgeReport.workspace !== workspaceId) return
    var arrived = dodgeWorkspace !== workspaceId
    if (dodgeReport.dodge || arrived) {
      dodgeTimer.stop()
      window.dodging = dodgeReport.dodge
    } else if (window.dodging) {
      dodgeTimer.restart()
    }
    if (!arrived) return
    dodgeWorkspace = workspaceId
    Qt.callLater(body.settleWorkspace)
  }

  Timer {
    id: dodgeTimer
    interval: 150
    onTriggered: window.dodging = false
  }
  property bool revealed: false
  property bool menuOpen: false
  readonly property bool tucked: autohide && !(revealed || menuOpen || dragging || movingDock || holdOpen || filesOver > 0 || cardHover.hovered || insertIndex >= 0)
  readonly property bool contentShown: shown && !tucked

  readonly property int gap: Style.spacing.xs
  // Its own size on top of the text's, and smaller where the dock would run off
  // the screen.
  readonly property int lineRoom: Style.spacing.xxl + 1
  // The gap between the icons and the glass around them, each on top of what
  // the theme gives it.
  readonly property real spacing: dock ? dock.spacing / 100 : 1
  readonly property real padding: dock ? dock.padding / 100 : 1
  readonly property real sizing: DockModel.fitScale(dock ? dock.size / 100 : 1, appCount + (dock && dock.trashShown ? 2 : 1),
    36 * Style.fontScale + Style.spacing.md * 2 * spacing, lineRoom * 2 + Style.spacing.md * 2 * Math.max(0, padding - spacing), (vertical ? height : width) - gap * 2)
  readonly property int iconSize: Math.round(36 * Style.fontScale * sizing)
  // Each slot includes the gap at the screen edge. These offsets keep the
  // icons and shelf inset when the extra space comes before them.
  readonly property int iconInset: Math.round(Style.spacing.md * sizing * spacing)
  readonly property int slotSize: iconSize + iconInset * 2
  // The glass reaches past the icons by the same on every side, and the marks of
  // the apps that run stand within it. A slot keeps its usual depth until the
  // glass needs more.
  readonly property int usualInset: Math.round(Style.spacing.md * sizing)
  readonly property int glassPadding: Math.round(usualInset * padding)
  readonly property int acrossInset: Math.max(usualInset, glassPadding)
  readonly property int slotDepth: iconSize + acrossInset * 2
  readonly property int leftInset: position === "left" ? gap : 0
  readonly property int topInset: position === "top" ? gap : 0
  // Where the slots stand along the dock, and the line between the pinned apps
  // and the running ones.
  readonly property int appCount: dock ? dock.itemModel.count : 0
  readonly property int pinnedCount: dock ? Math.min(dock.pinnedCount, appCount) : 0
  readonly property var plan: DockModel.layout(pinnedCount, appCount - pinnedCount, !!dock && dock.trashShown, slotSize, lineRoom)
  // The icons grow as the pointer passes over them, as macOS's do, the nearest
  // the most. Not while something is dragged or a menu is open, nor with
  // animations off.
  readonly property real peak: dock && !Style.reduceMotion ? dock.magnification / 100 : 1
  readonly property bool waving: peak > 1 && bodyHover.hovered && contentShown && !menuOpen && !dragging && !movingDock && !hoverStale && insertIndex < 0
  property real waveGrow: waving ? iconSize * (peak - 1) : 0
  Behavior on waveGrow { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
  property real wavePointer: 0
  readonly property var wave: DockModel.magnify(plan, slotSize, waveGrow, waveGrow > 0 ? wavePointer : 0)
  // How far past the slots the largest icon stands, which names and previews
  // keep clear of.
  readonly property int waveRise: peak > 1 ? Math.max(0, Math.ceil(iconSize * (peak - 1)) - acrossInset + Style.spacing.xs) : 0
  // The trash steps aside for an app from the app grid, and closes up behind
  // one pulled off the dock.
  readonly property real trashShift: insertIndex >= 0 ? slotSize / 2 : removing ? -slotSize : 0
  // An app that is starting pulses down to this.
  readonly property real pulseOpacity: 0.7
  // Room inward of the dock for its menus, the tallest of which has nine rows,
  // and for what stands clear of a magnified icon.
  readonly property int popupRoom: waveRise + Style.spacing.popupRowHeight * 9 + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap * 2
  // A submenu opens beside the menu, which a vertical dock needs the width for.
  // It is as wide as the widest choice any of the submenus holds, so none is
  // clipped by the window, and the window does not resize as one opens.
  readonly property int submenuRoom: Math.max(Style.space(140), Math.ceil(submenu.widestOf(false))) + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap
  // Icons pop away from the screen edge.
  readonly property int popOrigin: position === "top" ? Item.Top
    : position === "left" ? Item.Left
    : position === "right" ? Item.Right
    : Item.Bottom

  // The app being dragged along the dock, how far the pointer has taken it,
  // and the slot it would land in.
  property int dragIndex: -1
  property int dropIndex: -1
  property bool dropPinned: false
  property real dragOffset: 0
  readonly property bool dragging: dragIndex >= 0
  // How far a pinned app has been pulled off the dock, into the screen. Past a
  // slot's depth, letting go takes it out of the dock.
  property real dragOut: 0
  readonly property bool removing: dragOut > slotSize
  // Off while a drop resets the slots: they snap to where the reorder puts
  // them rather than sliding back from where they stepped aside. Set before
  // the drag state changes, so the slots never see the reset animated.
  property bool animateShifts: true
  // After a drop the slots have moved under a pointer that has not, so what
  // they think is hovered is stale until it moves again.
  property bool hoverStale: false
  property point dropPoint
  // How many of the dock's drop areas a dragged file is over. The dock comes out
  // for one at its edge, and stays while it is there.
  property int filesOver: 0
  onFilesOverChanged: {
    if (filesOver > 0) window.revealed = true
    else if (window.autohide) hideTimer.restart()
  }

  // What was dropped, as paths, and anything that isn't a file as its address.
  function droppedFiles(drop) {
    var addresses = drop.hasUrls ? drop.urls.map(String) : []
    if (!addresses.some(function(address) { return address.indexOf(":") > 0 }))
      addresses = drop.getDataAsString("text/uri-list").split(/\r?\n/)
    return addresses.filter(function(address) { return address && address.charAt(0) !== "#" }).map(function(address) {
      return address.indexOf("file://") === 0 ? decodeURIComponent(address.slice(address.indexOf("/", 7))) : address
    })
  }

  // Where an app dragged in from the app grid would land, or -1.
  property int insertIndex: -1
  // The apps button dragged toward another screen edge moves the dock there,
  // to any edge but the bar's.
  property bool movingDock: false
  // A dock that has just moved stays out a moment, auto-hide or not, so it is
  // seen to have arrived rather than vanishing as it lands.
  property bool holdOpen: false

  function holdOpenBriefly() {
    window.holdOpen = true
    holdTimer.restart()
  }

  // A move asked for here: by the drag or the Position menu. The saved
  // position lands a moment later, so the dock is held open from the request
  // and again from its arrival. A position that arrives unasked, as the saved
  // one does at startup, holds nothing open.
  property bool moveRequested: false

  function moveTo(edge) {
    window.moveRequested = true
    window.holdOpenBriefly()
    Util.execDetached("reynard-dock position " + edge)
  }

  onPositionChanged: {
    if (!window.moveRequested) return
    window.moveRequested = false
    window.holdOpenBriefly()
  }

  Timer {
    id: holdTimer
    interval: 1000
    onTriggered: {
      window.holdOpen = false
      if (window.autohide) hideTimer.restart()
    }
  }

  // The edge the pointer is nearest while the dock is dragged, shown by the
  // outline that previews the move.
  function trackMove(point) {
    if (!window.dock) return
    window.dock.moveScreen = window.screen
    window.dock.moveLength = window.vertical ? body.height : body.width
    window.dock.moveThickness = window.slotDepth
    window.dock.moveReserved = window.reservedByOthers()
    window.dock.moveEdge = DockModel.nearestEdge(point.x, point.y, window.screen.width, window.screen.height, window.barEdge)
  }

  function endMove() {
    window.movingDock = false
    if (!window.dock) return
    window.dock.moveEdge = ""
    window.dock.moveScreen = null
  }
  // The bar's edge, which the dock keeps off. A hidden bar holds none.
  readonly property string barEdge: dock && dock.shell && dock.shell.bar && !dock.shell.bar.barHidden ? String(dock.shell.bar.position || "top") : ""

  function reservedByOthers() {
    var reserved = monitor && monitor.lastIpcObject ? monitor.lastIpcObject.reserved : null
    return DockModel.reservedByOthers(reserved, window.position, window.exclusiveZone)
  }

  // Where this window sits on its screen, which a point from the app grid's
  // fullscreen surface is given in: against its edge, clear of the space
  // other surfaces such as the bar reserve. Hyprland lists that space as
  // left, top, right, bottom.
  function origin() {
    var reserved = window.reservedByOthers()
    var left = reserved[0], top = reserved[1], right = reserved[2], bottom = reserved[3]
    var x = window.position === "right" ? screen.width - right - window.width : left
    var y = window.position === "bottom" ? screen.height - bottom - window.height : top
    return Qt.point(x, y)
  }

  // An app from the app grid lands where the pointer is, once it is over the
  // dock or close to it on the inward side.
  function moveExternalDrag(screenX, screenY) {
    var at = window.origin()
    var point = Qt.point(screenX - at.x - body.x, screenY - at.y - body.y)
    var reach = window.slotSize
    var along = window.vertical ? point.y : point.x
    var across = window.vertical ? point.x : point.y
    var length = window.vertical ? body.height : body.width
    var depth = window.vertical ? body.width : body.height
    var near = along >= -window.slotSize && along <= length + window.slotSize && across >= -reach && across <= depth + reach
    if (window.shown && window.autohide && near) window.revealed = true
    window.insertIndex = window.shown && near ? window.slotIndexAt(point) : -1
  }

  function dropExternalDrag(screenX, screenY, key) {
    window.moveExternalDrag(screenX, screenY)
    window.settleShifts()
    if (window.insertIndex >= 0 && key && window.dock) window.dock.pinAt(key, window.insertIndex)
    window.endExternalDrag()
  }

  function endExternalDrag() {
    window.insertIndex = -1
    if (window.autohide) hideTimer.restart()
  }

  // The slot among the pinned apps a point along the dock falls before.
  function slotIndexAt(point) {
    var along = window.vertical ? point.y : point.x
    return Math.max(0, Math.min(window.pinnedCount, Math.round((along - window.slotSize) / window.slotSize)))
  }
  // The slot whose name shows beside it: a moment after the pointer comes to
  // the dock, then at once from slot to slot. A press or a menu puts it away.
  property Slot hoverSlot: null
  property bool hoverShown: false

  function enterSlot(slot) {
    leaveTimer.stop()
    window.hoverSlot = slot
    if (!window.hoverShown) enterTimer.restart()
  }

  function leaveSlot(slot) {
    if (window.hoverSlot !== slot) return
    enterTimer.stop()
    leaveTimer.restart()
  }

  function endHover() {
    enterTimer.stop()
    window.hoverShown = false
  }

  // A running app shows its windows in place of its name.
  readonly property var hoverWindows: hoverSlot && dock && dock.previewsShown ? hoverSlot.windows : []
  readonly property bool hoverReady: hoverShown && contentShown && !menuOpen && !!hoverSlot

  Timer {
    id: enterTimer
    interval: 400
    onTriggered: window.hoverShown = !!window.hoverSlot
  }

  Timer {
    id: leaveTimer
    interval: 150
    onTriggered: if (!cardHover.hovered) window.endHover()
  }

  property var menuItem: null
  property Item menuSlot: null
  // The apps button's menu: where the dock sits, the layout, and when the dock
  // is out. Each opens its choices in a submenu beside it, on hover as a menu
  // bar's do, or on a click.
  property bool settingsMenu: false
  property string openSubmenu: ""
  // The trash's menu, which asks before it empties it.
  property bool trashMenu: false
  property bool emptying: false
  // Whether the submenu opens on the near side of the menu, for the rows'
  // marks to point that way.
  readonly property bool submenuBefore: submenu.x < menu.x

  onWorkspaceIdChanged: {
    if (dock) dock.readMode(workspaceId)
    applyDodge()
  }
  onShownChanged: {
    if (shown) return
    closeMenu()
    endMove()
    window.revealed = false
  }
  Component.onCompleted: {
    if (dock) dock.readMode(workspaceId)
    ClickAreas.add(window, "reynard-dock", () => [
      window.dragging ? window.contentItem : window.contentShown ? inputArea : null,
      window.shown && window.autohide ? edgeTrigger : null, window.menuOpen && menu.visible ? menu : null,
      previews.shown ? previews : null, window.menuOpen && submenu.visible ? submenu : null])
  }

  function openMenu(item, slot) {
    window.settingsMenu = false
    window.trashMenu = false
    window.menuItem = item
    window.menuSlot = slot
    window.menuOpen = true
  }

  function openTrashMenu(slot) {
    window.menuItem = null
    window.settingsMenu = false
    window.emptying = false
    window.trashMenu = true
    window.menuSlot = slot
    window.menuOpen = true
  }

  function openSettingsMenu(slot) {
    window.menuItem = null
    window.trashMenu = false
    window.openSubmenu = ""
    window.settingsMenu = true
    window.menuSlot = slot
    window.menuOpen = true
  }

  // The layout picked here goes to the workspace the dock is on and becomes
  // the default every workspace uses, as under Appearance > Workspace Layout.
  // Other workspaces with windows on them keep the layout they have. The
  // layout commands act on the focused workspace, so a choice on another
  // screen's dock focuses that screen first. The default is saved only when
  // it changes, as saving it reloads Hyprland, and not at all for a workspace
  // that cannot take a layout, such as a named one.
  function setLayout(mode) {
    // Zones asks which areas first, and Tiling and Scrolling which way. All are set the same way after.
    var command = ["zones", "dwindle", "scrolling"].includes(mode) ? "hyprctl eval 'o.layout_picker.ask(\"" + mode + "\", true)'"
      : "reynard-hyprland-workspace-layout-toggle " + mode
      + " && if [[ $(reynard-hyprland-workspace-layout-default) != \"" + mode + "\" ]]; then reynard-hyprland-workspace-layout-default " + mode + "; fi"
    if (window.monitor && !window.monitor.focused)
      command = "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + window.monitor.name + "\" })") + " >/dev/null && { " + command + "; }"
    Util.execDetached(command)
  }

  function settleShifts() {
    window.animateShifts = false
    Qt.callLater(function() { window.animateShifts = true })
  }

  function endDrag() {
    window.settleShifts()
    window.hoverStale = true
    window.dragIndex = -1
    window.dropIndex = -1
    window.dragOffset = 0
    window.dragOut = 0
  }

  // What the menu was about stays until it has faded out.
  function closeMenu() {
    window.menuOpen = false
    if (menu.shown === 0) window.clearMenu()
    if (window.autohide) hideTimer.restart()
  }

  // Places the menu inward of the dock, centered on a slot.
  function clearMenu() {
    if (window.menuOpen) return
    window.menuItem = null
    window.settingsMenu = false
    window.trashMenu = false
    window.openSubmenu = ""
    window.menuSlot = null
  }

  // A name follows its icon as the dock grows; a menu or the previews, which the
  // pointer goes on to, stand still where the slot is at rest.
  function popupCenter(slot, popup) {
    return popup === nameTag ? slot.along + slot.length / 2 : (window.plan.starts[slot.place] || 0) + window.slotSize / 2
  }

  function popupGap(popup) {
    return window.gap + (popup === menu ? 0 : window.waveRise)
  }

  function popupX(slot, popup) {
    if (!slot) return 0
    var center = body.x + window.popupCenter(slot, popup)
    if (window.position === "left") return body.x + body.width + window.popupGap(popup)
    if (window.position === "right") return body.x - window.popupGap(popup) - popup.width
    return Math.max(window.gap, Math.min(window.width - popup.width - window.gap, center - popup.width / 2))
  }

  // A submenu sits beside the menu, away from the dock, with its first row
  // level with the row that opened it, as far as the room inward of the dock
  // allows. It overlaps the menu by a border, as macOS's do, so the two share
  // one edge rather than standing a sliver apart.
  function submenuX(popup) {
    var after = menu.x + menu.width - Style.normalBorderWidth
    var before = menu.x - popup.width + Style.normalBorderWidth
    if (window.position === "left") return after
    if (window.position === "right") return before
    return after + popup.width <= window.width - window.gap ? after : before
  }

  function submenuY(row, popup) {
    if (!row) return 0
    var top = menu.y + menuColumn.y + row.y - popup.contentTopInset
    var low = window.position === "top" ? body.y + body.height + window.gap : window.gap
    var high = window.position === "bottom" ? body.y - window.gap - popup.height : window.height - popup.height - window.gap
    return Math.max(low, Math.min(high, top))
  }

  function popupY(slot, popup) {
    if (!slot) return 0
    var center = body.y + window.popupCenter(slot, popup)
    if (window.position === "top") return body.y + body.height + window.popupGap(popup)
    if (window.position === "bottom") return body.y - window.popupGap(popup) - popup.height
    return Math.max(window.gap, Math.min(window.height - popup.height - window.gap, center - popup.height / 2))
  }

  color: "transparent"
  WlrLayershell.namespace: "reynard-dock"
  // The overview shows the dock over a fullscreen window as well.
  readonly property var overview: dock && dock.shell ? dock.shell.firstPartyServiceFor("reynard.overview") : null
  readonly property bool raised: !!overview && !!screen && overview.raisedOn === screen.name
  WlrLayershell.layer: raised ? WlrLayer.Overlay : WlrLayer.Top
  // Set by Hyprland and not by drawing anything, which a dock out of sight under
  // that window isn't asked to do.
  HyprlandWindow.opacity: raised ? overview.raisedOpacity : 1
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  // Kept clear of the bar's reserved edge. Only a dock that is always out
  // reserves its own; the others stand over the windows.
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: window.reserves ? window.standingDepth : 0

  anchors {
    top: window.position !== "bottom"
    bottom: window.position !== "top"
    left: window.position !== "right"
    right: window.position !== "left"
  }

  implicitWidth: window.vertical ? window.gap + window.slotDepth + window.popupRoom + window.submenuRoom : 0
  implicitHeight: window.vertical ? 0 : window.gap + window.slotDepth + window.popupRoom

  mask: Region {
    // An app being dragged can be pulled off the dock, and the pointer is lost
    // where the window takes no input.
    item: window.dragging ? window.contentItem : window.contentShown ? inputArea : null

    Region { item: window.shown && window.autohide ? edgeTrigger : null }
    Region { item: window.menuOpen && menu.visible ? menu : null }
    Region { item: previews.shown ? previews : null }
    Region { item: window.menuOpen && submenu.visible ? submenu : null }
  }
  Component.onDestruction: ClickAreas.remove(window)

  // Where hoverArea stands in the window. The input region follows an item's own
  // place and size and not its parent's, so on hoverArea itself it was left
  // behind when only the dock around it moved.
  Item {
    id: inputArea
    x: body.x + hoverArea.x
    y: body.y + hoverArea.y
    width: hoverArea.width
    height: hoverArea.height
  }

  // A click on the dock can bring forward the very window it dodges. It stays
  // out while the pointer is still on it.
  onAutohideChanged: window.revealed = window.autohide && !!window.dock && window.dock.dodges && bodyHover.hovered

  Timer {
    id: hideTimer
    // Long enough to cross a gap between the edge and the icons, no longer.
    interval: 150
    onTriggered: {
      if (!bodyHover.hovered && !edgeHover.hovered && !window.menuOpen && !window.dragging && !window.movingDock && !window.holdOpen && window.filesOver === 0 && !cardHover.hovered) window.revealed = false
    }
  }

  // The zone that brings an auto-hidden dock back and keeps it out. Tucked, it
  // is a strip along the screen edge, running past both ends of the dock so a
  // pointer aimed at the last icon still lands in it. Out, it reaches around
  // the dock by half its depth, so a pointer straying just off the icons does
  // not send the dock away.
  Item {
    id: edgeTrigger

    readonly property int margin: Math.round((window.slotDepth + window.gap) / 2)
    readonly property int depth: window.tucked ? (window.gap + Style.spacing.xxs) * 2 : window.gap + window.slotDepth + margin
    readonly property int length: (window.vertical ? body.height : body.width) + margin * 2

    x: window.position === "left" ? 0 : window.position === "right" ? window.width - depth : body.x - margin
    y: window.position === "top" ? 0 : window.position === "bottom" ? window.height - depth : body.y - margin
    width: window.vertical ? depth : length
    height: window.vertical ? length : depth

    FileArea {}

    HoverHandler {
      id: edgeHover
      onHoveredChanged: {
        if (hovered) window.revealed = true
        else hideTimer.restart()
      }
    }
  }

  HyprlandFocusGrab {
    active: window.menuOpen
    windows: [window]
    onCleared: window.closeMenu()
  }

  // A glassy dock stands its icons on a see-through shelf of the theme's
  // background, which Hyprland blurs behind (the dock-glassy toggle, as for a
  // glassy bar), and an opaque one on a solid shelf; a clear one leaves them
  // bare on whatever is under them. An
  // auto dock goes by its workspace having a window and not by what the
  // dock is over: any choice made by that was wrong on some window.
  //
  // The shelf belongs to the dock, and slides and dims with it. It wraps the
  // icons and not the slots the icons sit in, as far past them at the ends as
  // across.
  Rectangle {
    readonly property int inset: window.acrossInset - window.glassPadding
    readonly property int past: window.glassPadding - window.iconInset

    id: shelf

    // The window that makes an auto dock glassy can also send the dock
    // off, and the shelf would flash onto it as it left. A dock on its way out
    // stays as it was, and has the shelf the next time it comes. Asked once
    // everything the window changes has settled, in whichever order the
    // bindings update.
    property bool on: false
    readonly property bool leaving: window.tucked && body.tuck < body.tuckTarget

    function place() {
      if (!(window.shelved && leaving)) on = window.shelved
    }

    onLeavingChanged: place()
    Component.onCompleted: place()

    Connections {
      target: window
      function onShelvedChanged() { Qt.callLater(shelf.place) }
    }

    visible: on && window.present && body.tuck < window.slotDepth + window.gap
    opacity: body.opacity
    color: Util.alpha(Commons.Color.background, window.opaque ? 1 : 0.35)
    radius: Style.cornerRadius
    x: window.vertical ? body.x + (window.position === "left" ? window.gap : 0) + inset : body.x + window.wave.start - past
    y: window.vertical ? body.y + window.wave.start - past : body.y + (window.position === "top" ? window.gap : 0) + inset
    width: window.vertical ? window.slotDepth - inset * 2 : window.wave.length + past * 2
    height: window.vertical ? window.wave.length + past * 2 : window.slotDepth - inset * 2
  }

  Item {
    id: body

    // Dimmed while the dock is being dragged to another edge.
    opacity: window.movingDock ? 0.45 : 1
    Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }


    width: slots.width
    height: slots.height
    // How far the dock is tucked past its edge. Auto-hide slides it, but only
    // on the workspace it was already out on: a dock that was not shown, or
    // one arriving with a switch of workspace, is where it belongs at once.
    // Switching happens all day, and a dock sliding off as the windows come
    // in says nothing about where either went.
    readonly property real tuckTarget: window.tucked ? window.slotDepth + window.gap : 0
    property real tuck: 0
    // The workspace the dock has been placed on. It follows a switch only
    // once everything the switch changes has settled, so whatever comes of
    // the switch finds the two apart, in whichever order the bindings update.
    property int tuckWorkspace: -1

    // Under a fullscreen window the dock is out of sight and stays where it
    // was on the workspace before. The compositor brings a layer it hid back
    // as last drawn, some frames before the shell can draw it again, and the
    // workspace gone back to is most often the one just left: tucked here, the
    // wallpaper would stand without its dock for those frames.
    function placeTuck() {
      if (window.covered()) return
      tuckMotion.stop()
      if (window.present && tuckWorkspace === window.workspaceId) {
        tuckMotion.to = tuckTarget
        tuckMotion.start()
      } else {
        tuck = tuckTarget
      }
    }

    function catchUpTuck() {
      if (window.covered()) return
      tuckMotion.stop()
      tuck = tuckTarget
    }

    function settleWorkspace() {
      if (window.dock && window.dock.dodges && window.dodgeWorkspace !== window.workspaceId) return
      tuckWorkspace = window.workspaceId
    }

    onTuckTargetChanged: placeTuck()
    Component.onCompleted: {
      settleWorkspace()
      tuck = tuckTarget
    }

    Connections {
      target: window
      function onWorkspaceIdChanged() { Qt.callLater(body.settleWorkspace) }
      function onShownChanged() { body.catchUpTuck() }
    }

    // Tucking away is quicker than coming back, though not so quick that the
    // dock seems to vanish rather than slide off. A gentler curve than
    // Style.easeOut, which crosses the short slide in a frame or two.
    NumberAnimation {
      id: tuckMotion
      target: body
      property: "tuck"
      duration: Style.duration(tuckMotion.to > 0 ? 156 : 180)
      easing.type: Easing.OutCubic
    }

    x: window.position === "left" ? -tuck
      : window.position === "right" ? window.width - width + tuck
      : Math.round((window.width - width) / 2)
    y: window.position === "top" ? -tuck
      : window.position === "bottom" ? window.height - height + tuck
      : Math.round((window.height - height) / 2)

    // Where the pointer is on the dock, up to the tops of the icons it has
    // magnified.
    Item {
      id: hoverArea
      readonly property int rise: window.waving ? window.waveRise : 0
      // A mouse can report a thousand times a second, and the dock is laid out
      // no more often than a fast screen can show it.
      property real pointer: 0
      function follow() {
        if (window.wavePointer === pointer) return
        window.wavePointer = pointer
        pace.start()
      }

      Timer {
        id: pace
        interval: 4
        onTriggered: hoverArea.follow()
      }
      x: window.position === "right" ? -rise : 0
      y: window.position === "bottom" ? -rise : 0
      width: parent.width + (window.vertical ? rise : 0)
      height: parent.height + (window.vertical ? 0 : rise)

      HoverHandler {
        id: bodyHover
        onHoveredChanged: if (!hovered && window.autohide) hideTimer.restart()
        onPointChanged: {
          if (!hovered) return
          if (window.peak > 1) {
            hoverArea.pointer = window.vertical ? point.position.y : point.position.x
            if (!pace.running) hoverArea.follow()
          }
          // Only a real move clears it: the release itself reports the pointer too.
          if (!window.hoverStale || window.dragging) return
          var at = hoverArea.mapToItem(body, point.position.x, point.position.y)
          if (Math.hypot(at.x - window.dropPoint.x, at.y - window.dropPoint.y) > Style.space(4)) window.hoverStale = false
        }
      }

      Item {
        id: slots
        x: -hoverArea.x
        y: -hoverArea.y
        width: window.vertical ? window.slotDepth + window.gap : window.plan.length
        height: window.vertical ? window.plan.length : window.slotDepth + window.gap

        AppsSlot {}

        TrashSlot { visible: !!window.dock && window.dock.trashShown }

        // Between the pinned and the running apps: it steps aside with a side
        // that gains or loses one.
        Divider {
          shown: window.plan.line >= 0
          at: window.wave.line
          shift: window.insertIndex >= 0 ? window.slotSize / 2
            : !window.dragging || window.dropPinned === (window.dragIndex < window.pinnedCount) ? 0
            : window.dropPinned ? window.slotSize : -window.slotSize
        }

        Divider {
          shown: window.plan.trashLine >= 0
          at: window.wave.trashLine
          shift: window.trashShift
        }

        Repeater {
          id: appRepeater
          model: window.dock ? window.dock.itemModel : null

          delegate: AppSlot {}
        }
      }
    }
  }

  component FileArea: DropArea {
    anchors.fill: parent
    keys: ["text/uri-list"]
    onContainsDragChanged: window.filesOver += containsDrag ? 1 : -1
  }

  component Slot: Item {
    id: slot

    // Whether files can be dropped on it.
    property bool takesFiles: false
    signal filesDropped(var files)

    // Only the dragged icon is lifted while a drag is on; none of the others
    // pop as it passes over them.
    property bool hovered: (pointer.containsMouse && !window.hoverStale && !window.dragging) || fileArea.containsDrag
    property bool pressed: pointer.pressed
    onHoveredChanged: hovered ? window.enterSlot(slot) : window.leaveSlot(slot)
    onPressedChanged: if (pressed) window.endHover()
    property string label: ""
    property var windows: []
    property alias mouse: pointer
    // Which slot along the dock it is.
    property int place: 0
    readonly property real along: window.wave.starts[place] || 0
    // How much the pointer has grown it, along the dock, and its icon with it.
    // The icon grows from the edge that faces the screen's.
    readonly property real grown: window.wave.grown[place] || 0
    readonly property real length: window.slotSize + grown
    property bool lifted: false
    readonly property real iconScale: 1 + grown / window.iconSize
    readonly property real iconX: window.vertical ? window.leftInset + window.acrossInset : window.iconInset + grown / 2
    readonly property real iconY: window.vertical ? window.iconInset + grown / 2 : window.topInset + window.acrossInset

    x: window.vertical ? 0 : along
    y: window.vertical ? along : 0
    width: window.vertical ? window.slotDepth + window.gap : length
    height: window.vertical ? length : window.slotDepth + window.gap

    FileArea {
      id: fileArea
      enabled: slot.takesFiles
      onDropped: function(drop) {
        var files = window.droppedFiles(drop)
        // Never a move: the app that let go of them would delete them.
        drop.accept(Qt.CopyAction)
        slot.filesDropped(files)
      }
    }

    MouseArea {
      id: pointer
      anchors.fill: parent
      // Up to the top of a magnified icon.
      readonly property real rise: Math.max(0, slot.grown - window.acrossInset)
      anchors.topMargin: window.position === "bottom" ? -rise : 0
      anchors.bottomMargin: window.position === "top" ? -rise : 0
      anchors.leftMargin: window.position === "right" ? -rise : 0
      anchors.rightMargin: window.position === "left" ? -rise : 0
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    }
  }

  component Divider: Rectangle {
    id: divider

    property bool shown: false
    property real at: 0
    property real shift: 0
    property real displayedShift: shift
    readonly property real along: at - 0.5 + displayedShift
    readonly property real across: (window.vertical ? window.leftInset : window.topInset) + window.acrossInset
    readonly property real inset: Math.round(window.iconSize * 0.12)

    Behavior on displayedShift {
      enabled: window.animateShifts && (window.dragging || window.insertIndex >= 0)
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    visible: shown
    x: window.vertical ? across + inset : along
    y: window.vertical ? along : across + inset
    width: window.vertical ? window.iconSize - inset * 2 : 1
    height: window.vertical ? 1 : window.iconSize - inset * 2
    color: Util.alpha(Commons.Color.bar.text, 0.3)
  }

  component TrashSlot: Slot {
    id: trashSlot

    property real displayedShift: window.trashShift

    place: window.appCount + 1
    label: Commons.I18n.t("dock.trash")
    takesFiles: true
    onFilesDropped: function(files) { window.dock.throwAway(files) }

    mouse.onClicked: function(event) {
      if (event.button === Qt.RightButton) {
        window.openTrashMenu(trashSlot)
        return
      }
      window.closeMenu()
      window.dock.openTrash()
    }

    Behavior on displayedShift {
      enabled: window.animateShifts && (window.dragging || window.insertIndex >= 0)
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    AppIcon {
      x: trashSlot.iconX
      y: trashSlot.iconY
      width: window.iconSize
      height: window.iconSize
      source: window.dock ? window.dock.trashIcon() : ""
      transform: Translate {
        x: window.vertical ? 0 : trashSlot.displayedShift
        y: window.vertical ? trashSlot.displayedShift : 0
      }
      scale: trashSlot.iconScale
      transformOrigin: window.popOrigin
    }
  }

  component AppsSlot: Slot {
    id: appsSlot

    property real displayedShift: window.insertIndex >= 0 ? -window.slotSize / 2 : 0
    property point pressPoint
    property bool dragged: false

    label: Commons.I18n.t("dock.apps")
    mouse.cursorShape: window.movingDock ? Qt.ClosedHandCursor : Qt.PointingHandCursor

    // Where the pointer is on the screen, which the dock's edge is chosen by.
    function screenPoint(event) {
      var at = window.origin()
      var point = appsSlot.mouse.mapToItem(window.contentItem, event.x, event.y)
      return Qt.point(at.x + point.x, at.y + point.y)
    }

    // Only the left button drags; another pressed meanwhile is no part of it.
    // A drag dropped away from the button is followed by no click to clear
    // its mark, so any press outside a drag starts clean.
    mouse.onPressed: function(event) {
      if (!window.movingDock) appsSlot.dragged = false
      if (event.button === Qt.LeftButton) appsSlot.pressPoint = Qt.point(event.x, event.y)
    }

    // Past a short way from where it was pressed, the press is a move of the
    // whole dock rather than a click. From then on the dock dims and an
    // outline shows the edge it would land on.
    mouse.onPositionChanged: function(event) {
      if (!(appsSlot.mouse.pressedButtons & Qt.LeftButton)) return
      if (!window.movingDock) {
        if (Math.hypot(event.x - appsSlot.pressPoint.x, event.y - appsSlot.pressPoint.y) < Style.space(6)) return
        window.closeMenu()
        appsSlot.dragged = true
        window.movingDock = true
      }
      window.trackMove(appsSlot.screenPoint(event))
    }

    mouse.onReleased: function(event) {
      if (!window.movingDock || event.button !== Qt.LeftButton) return
      window.trackMove(appsSlot.screenPoint(event))
      var edge = window.dock ? window.dock.moveEdge : ""
      window.endMove()
      if (edge && edge !== window.position) window.moveTo(edge)
      else if (window.autohide) hideTimer.restart()
    }

    mouse.onCanceled: {
      window.endMove()
      if (window.autohide) hideTimer.restart()
    }

    Behavior on displayedShift {
      enabled: window.animateShifts
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    transform: Translate {
      x: window.vertical ? 0 : appsSlot.displayedShift
      y: window.vertical ? appsSlot.displayedShift : 0
    }

    mouse.onClicked: function(event) {
      // A drag ends in a release over the button, which is not a click on it.
      if (appsSlot.dragged) {
        appsSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openSettingsMenu(appsSlot)
        return
      }
      window.closeMenu()
      if (window.dock) window.dock.openApps()
    }

    // A grid of app squares reads as "all apps" in any icon theme. Drawn
    // rather than taken from a font, so its edges stay crisp on the
    // transparent dock and it fills its slot like the app icons beside it.
    Item {
      x: appsSlot.iconX
      y: appsSlot.iconY
      width: window.iconSize
      height: window.iconSize
      scale: appsSlot.iconScale
      transformOrigin: window.popOrigin

      Grid {
        id: squares

        // Snapped to device pixels, so a scaled display can use its half steps.
        readonly property real square: Math.round(window.iconSize * 0.185 * Screen.devicePixelRatio) / Screen.devicePixelRatio
        // A theme change fades it with the bar's palette.
        property color tint: Commons.Color.bar.text

        Behavior on tint { ColorAnimation { duration: Style.duration(250); easing.type: Easing.OutCubic } }

        anchors.centerIn: parent
        columns: 3
        spacing: Math.round(window.iconSize * 0.09)

        Repeater {
          model: 9

          delegate: Rectangle {
            width: squares.square
            height: squares.square
            radius: Math.max(1, Math.round(squares.square * 0.2))
            color: squares.tint
          }
        }
      }
    }
  }

  component AppSlot: Slot {
    id: appSlot

    required property int index
    required property string key
    place: index + 1
    label: window.dock ? window.dock.nameFor(modelData) : ""
    readonly property var modelData: window.dock ? window.dock.itemFor(key) : null
    windows: modelData ? modelData.windows : []
    readonly property bool launching: !!window.dock && window.dock.isLaunching(key)
    lifted: window.dragIndex === index
    // Backstage has it paused: its icon is dim until it runs again.
    property real asleep: window.dock && window.dock.isPaused(modelData) ? 1 : 0
    Behavior on asleep { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }
    takesFiles: !!window.dock && window.dock.opensFiles(modelData)
    onFilesDropped: function(files) { if (files.length > 0) window.dock.launch(modelData, files) }
    // It follows the pointer off the dock once it is clear of its slot.
    readonly property real pulled: lifted ? Math.max(0, Math.min(window.popupRoom, window.dragOut) - window.slotSize / 2) : 0
    readonly property point offset: window.vertical
      ? Qt.point(window.position === "left" ? pulled : -pulled, displayedShift)
      : Qt.point(displayedShift, window.position === "top" ? pulled : -pulled)
    property point pressPoint
    property bool dragged: false
    property real pulse: 1

    // Slots between where the dragged app was and where it would land step
    // aside to make room; the dragged one follows the pointer.
    readonly property real shift: window.insertIndex >= 0 ? (index >= window.insertIndex ? 1 : -1) * window.slotSize / 2
      : !window.dragging ? 0
      : lifted ? window.dragOffset
      : (window.dragIndex < index && index <= window.dropIndex) ? -window.slotSize
      : (window.dropIndex <= index && index < window.dragIndex) ? window.slotSize
      : 0
    property real displayedShift: shift

    // Only while dragging: once the drop reorders the slots, they are already
    // where they were shown.
    Behavior on displayedShift {
      enabled: window.animateShifts && ((window.dragging && !appSlot.lifted) || window.insertIndex >= 0)
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    z: lifted ? 1 : 0

    // The slot, and the pointer handling in it, stays where it is; only the
    // icon moves. Reading the pointer through a slot that moves with it would
    // feed each move back into the next.
    function bodyPoint(event) {
      return appSlot.mouse.mapToItem(body, event.x, event.y)
    }

    mouse.onPressed: function(event) {
      appSlot.dragged = false
      if (event.button === Qt.LeftButton) appSlot.pressPoint = appSlot.bodyPoint(event)
    }

    mouse.onPositionChanged: function(event) {
      if (!(appSlot.mouse.pressedButtons & Qt.LeftButton)) return
      var point = appSlot.bodyPoint(event)
      var delta = window.vertical ? point.y - appSlot.pressPoint.y : point.x - appSlot.pressPoint.x
      var inward = window.position === "bottom" ? appSlot.pressPoint.y - point.y
        : window.position === "top" ? point.y - appSlot.pressPoint.y
        : window.position === "left" ? point.x - appSlot.pressPoint.x
        : appSlot.pressPoint.x - point.x
      var out = appSlot.modelData && appSlot.modelData.pinned ? Math.max(0, inward) : 0
      // A press that wanders is a drag in the making, not a click.
      if (Math.hypot(point.x - appSlot.pressPoint.x, point.y - appSlot.pressPoint.y) > Style.space(4)) appSlot.dragged = true
      if (!window.dragging) {
        if (Math.max(Math.abs(delta), out) < Style.space(6)) return
        window.closeMenu()
        // The landing slot first: with the dragged slot set and no landing
        // slot yet, every slot before it would count as in between and step
        // aside for a moment.
        window.dropIndex = appSlot.index
        window.dropPinned = appSlot.index < window.pinnedCount
        window.dragIndex = appSlot.index
      }
      if (!appSlot.lifted) return
      window.dragOffset = delta
      window.dragOut = out
      // The rest close up behind it.
      if (window.removing) {
        window.dropIndex = window.appCount
        window.dropPinned = false
        return
      }
      var spot = DockModel.dropSpot(appSlot.index, delta, window.plan, window.slotSize, window.pinnedCount, appSlot.windows.length > 0)
      window.dropIndex = spot.index
      window.dropPinned = spot.pinned
    }

    mouse.onReleased: function(event) {
      if (!appSlot.lifted) return
      window.dropPoint = appSlot.bodyPoint(event)
      var from = window.dragIndex
      var to = window.dropIndex
      var pinned = window.dropPinned
      var removed = window.removing ? appSlot.key : ""
      appSlot.dragged = true
      window.endDrag()
      if (removed) window.dock.setPinned(removed, false)
      else window.dock.moveItem(from, to, pinned)
    }

    mouse.onCanceled: if (appSlot.lifted) window.endDrag()

    mouse.onClicked: function(event) {
      // A drag ends in a release over the app, which is not a click on it.
      if (appSlot.dragged) {
        appSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openMenu(appSlot.modelData, appSlot)
        return
      }
      window.closeMenu()
      if (event.button === Qt.MiddleButton) window.dock.launch(appSlot.modelData)
      else window.dock.activate(appSlot.modelData)
    }

    // Magnify about the same edge as the icon, keeping the highlight
    // centered inside it even at the peak of the wave.
    Item {
      x: appSlot.iconX
      y: appSlot.iconY
      width: window.iconSize
      height: width
      scale: appSlot.iconScale
      transformOrigin: window.popOrigin
      transform: Translate {
        x: window.vertical ? 0 : appSlot.displayedShift
        y: window.vertical ? appSlot.displayedShift : 0
      }

      Rectangle {
        anchors.fill: parent
        anchors.margins: window.usualInset / 4
        radius: Style.cornerRadius
        color: Commons.Color.bar.text
        opacity: appSlot.windows.some(function(open) { return open.toplevel.activated }) ? 0.18 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
      }
    }

    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      property real turned: 0
      onWheel: function(event) {
        turned += event.angleDelta.y || event.angleDelta.x
        if (Math.abs(turned) < 120) return
        window.dock.cycle(appSlot.modelData, turned > 0 ? -1 : 1)
        turned = 0
      }
    }

    // A dot under an app with a window and a dash and a dot under one with
    // several, faint for one whose windows are all minimized.
    Text {
      readonly property var windows: appSlot.windows
      readonly property bool waiting: windows.every(function(open) { return open.minimized })
      readonly property real past: Math.max(0, window.glassPadding / 2 - Math.round(window.usualInset / 3))
      readonly property real across: window.position === "top" ? window.topInset + window.acrossInset - past
        : window.position === "left" ? window.leftInset + window.acrossInset - past
        : window.acrossInset + window.iconSize + past

      visible: windows.length > 0
      x: (window.vertical ? across : appSlot.length / 2) - width / 2
      y: (window.vertical ? appSlot.length / 2 : across) - height / 2
      rotation: window.vertical ? 90 : 0
      textFormat: Text.PlainText
      text: windows.length > 1 ? "\u{F2044}" : "\u{F2043}"
      color: Commons.Color.bar.text
      opacity: waiting ? 0.4 : 1
      font.family: "reynard"
      font.pixelSize: Math.round(window.iconSize * 0.47)
      transform: Translate {
        x: window.vertical ? 0 : appSlot.displayedShift
        y: window.vertical ? appSlot.displayedShift : 0
      }
    }

    // Apps are drawn in full, running or not, and one that is starting pulses.
    AppIcon {
      x: appSlot.iconX
      y: appSlot.iconY
      width: window.iconSize
      height: window.iconSize
      source: window.dock && appSlot.modelData ? window.dock.iconFor(appSlot.modelData) : ""
      matched: !!window.dock && window.dock.iconMatchedFor(appSlot.modelData)
      opacity: (appSlot.launching ? appSlot.pulse : appSlot.lifted && window.removing ? 0.6 : 1) * (1 - 0.55 * appSlot.asleep)
      transform: Translate { x: appSlot.offset.x; y: appSlot.offset.y }
      scale: appSlot.lifted ? 1.15 : appSlot.iconScale
      transformOrigin: window.popOrigin

      // A lifted icon is a little larger than those it passes; the pointer's
      // own magnification needs no smoothing.
      Behavior on scale {
        enabled: window.dragging || window.hoverStale
        NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
      }
    }

    Tag {
      shown: appSlot.lifted && window.removing
      text: Commons.I18n.t("dock.remove")
      x: window.position === "left" ? appSlot.offset.x + appSlot.width + window.gap
        : window.position === "right" ? appSlot.offset.x - width - window.gap
        : appSlot.offset.x + (appSlot.width - width) / 2
      y: window.position === "top" ? appSlot.offset.y + appSlot.height + window.gap
        : window.position === "bottom" ? appSlot.offset.y - height - window.gap
        : appSlot.offset.y + (appSlot.height - height) / 2
    }

    // Backstage's symbol, on the corner the count leaves free. It grows in with the dimming.
    Text {
      visible: appSlot.asleep > 0
      opacity: appSlot.asleep
      scale: 0.6 + 0.4 * appSlot.asleep
      x: appSlot.iconX + window.iconSize - width + appSlot.offset.x + (window.position === "left" ? appSlot.grown : window.position === "right" ? 0 : appSlot.grown / 2)
      y: appSlot.iconY + window.iconSize - height + appSlot.offset.y + (window.position === "top" ? appSlot.grown : window.vertical ? appSlot.grown / 2 : 0)
      textFormat: Text.PlainText
      text: "\u{f205b}"
      color: Commons.Color.bar.text
      font.family: "reynard"
      font.pixelSize: Math.round(window.iconSize * 0.36)
    }

    // Notifications from the app since it was last in use, on the corner of its
    // icon that faces the screen.
    Rectangle {
      id: badge
      readonly property int count: window.dock && window.dock.badgesShown ? window.dock.unseen[appSlot.key] || 0 : 0
      // Kept while it fades out.
      property int shownCount: 0
      onCountChanged: if (count > 0) shownCount = count

      visible: opacity > 0
      opacity: count > 0 ? 1 : 0
      x: appSlot.iconX + window.iconSize - width + Style.spacing.xs + appSlot.offset.x + (window.position === "left" ? appSlot.grown : window.position === "right" ? 0 : appSlot.grown / 2)
      y: appSlot.iconY - Style.spacing.xs + appSlot.offset.y - (window.position === "bottom" ? appSlot.grown : window.vertical ? appSlot.grown / 2 : 0)
      height: badgeText.implicitHeight + Style.spacing.xxs
      width: Math.max(height, badgeText.implicitWidth + Style.spacing.sm * 2)
      radius: Math.min(Style.cornerRadius, height / 2)
      color: Commons.Color.urgent

      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Text {
        id: badgeText
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: badge.shownCount > 99 ? "99+" : badge.shownCount
        color: Commons.Color.background
        font.family: Style.font.family
        font.pixelSize: Math.round(window.iconSize * 0.28)
        font.bold: true
      }
    }

    // With animations off it holds still rather than spinning through
    // zero-length steps.
    SequentialAnimation {
      running: appSlot.launching && !Style.reduceMotion
      loops: Animation.Infinite
      onRunningChanged: if (!running) appSlot.pulse = 1

      NumberAnimation { target: appSlot; property: "pulse"; from: 1; to: window.pulseOpacity; duration: Style.duration(500); easing.type: Easing.InOutSine }
      NumberAnimation { target: appSlot; property: "pulse"; to: 1; duration: Style.duration(500); easing.type: Easing.InOutSine }
    }
  }

  // A word or a name beside an icon.
  component Tag: BorderSurface {
    id: tag

    property bool shown: false
    property string text: ""
    property real presence: shown ? 1 : 0
    Behavior on presence {
      id: tagShowing
      NumberAnimation {
        duration: Style.duration(tagShowing.targetValue > 0 ? Style.openDuration : Style.closeDuration)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    visible: presence > 0
    opacity: presence
    scale: Style.closedScale + (1 - Style.closedScale) * presence
    transformOrigin: window.popOrigin
    width: tagText.implicitWidth + Style.spacing.controlPaddingX * 2
    height: tagText.implicitHeight + Style.spacing.controlPaddingY * 2
    radius: Style.cornerRadius
    color: Commons.Color.tooltip.background
    borderSpec: Border.surfaceSpec("tooltip", "border", Commons.Color.tooltip.border, Style.normalBorderWidth)

    Text {
      id: tagText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: tag.text
      color: Commons.Color.tooltip.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }
  }

  // A theme switch redraws Reynard's app icons. The icon on screen stays until
  // its successor has loaded, rather than blanking while it loads, and the new
  // one fades in over it like the bar's palette.
  component AppIcon: Item {
    id: appIcon

    property string source
    // Drawn in the theme's colors, for an app the icon set has no icon for.
    property bool matched: false
    readonly property var matcher: window.dock && window.dock.appLibrary ? window.dock.appLibrary.iconMatcher : null

    function reveal() {
      if (current.status !== Image.Loading && previous.source !== "") fadeIn.restart()
    }

    onSourceChanged: {
      fadeIn.stop()
      // Set while the current image still holds it, so it comes from the
      // cache. One still loading leaves the icon on screen where it is.
      if (current.status === Image.Ready) {
        previous.matched = current.matched
        previous.source = current.source
      }
      current.opacity = previous.source !== "" ? 0 : 1
      current.source = appIcon.source
      appIcon.reveal()
    }
    Component.onCompleted: current.source = appIcon.source

    MatchedIcon {
      id: previous
      anchors.fill: parent
      matcher: appIcon.matcher
      side: current.side
      mipmap: true
    }

    MatchedIcon {
      id: current
      anchors.fill: parent
      matcher: appIcon.matcher
      matched: appIcon.matched
      // As fine as this screen draws it at the largest it grows to, in steps, so
      // that trying out sizes seldom loads it again.
      side: window.iconSize * Math.max(2, Math.ceil(window.peak * Screen.devicePixelRatio * 2) / 2)
      mipmap: true
      onStatusChanged: appIcon.reveal()
    }

    NumberAnimation {
      id: fadeIn
      target: current
      property: "opacity"
      to: 1
      duration: Style.duration(250)
      easing.type: Easing.OutCubic
      onFinished: previous.source = ""
    }
  }

  // Studies the launcher's icons one by one ahead of its first opening, in the
  // first screen's dock: reading an icon takes a window to do it in.
  Loader {
    id: ahead
    readonly property var library: window.dock ? window.dock.appLibrary : null
    readonly property var icons: library ? library.unstudiedIcons : []
    active: icons.length > 0 && !!window.screen && window.screen.name === Quickshell.screens[0].name
    sourceComponent: IconReader {
      id: reader
      property int next: 0
      matcher: ahead.library.iconMatcher
      source: ahead.icons[Math.min(next, ahead.icons.length - 1)] || ""
      Connections {
        target: reader.matcher
        function onStudied(source) {
          if (source === reader.source) breath.start()
        }
      }
      // Each takes most of a frame, so whatever is moving gets a few frames to
      // itself between two.
      Timer {
        id: breath
        interval: 50
        onTriggered: {
          if (reader.next < ahead.icons.length - 1) reader.next++
          else ahead.library.unstudiedIcons = []
        }
      }
    }
  }

  Tag {
    id: nameTag
    shown: window.hoverReady && window.hoverWindows.length === 0 && window.hoverSlot.label !== ""
    text: window.hoverSlot ? window.hoverSlot.label : ""
    x: window.popupX(window.hoverSlot, nameTag)
    y: window.popupY(window.hoverSlot, nameTag)
  }

  // The windows of the app the pointer is on, each drawn as it is when they come
  // up: a click goes to one, and its cross or a middle click closes it.
  BorderSurface {
    id: previews

    readonly property bool shown: window.hoverReady && window.hoverWindows.length > 0
    // What it showed stays while it fades out.
    property var windows: []
    property AppSlot slot: null
    readonly property var current: shown ? window.hoverWindows : null
    onCurrentChanged: if (current) {
      windows = current
      slot = window.hoverSlot as AppSlot
    }

    // As many as fit along the screen, smaller past that.
    readonly property real room: (window.vertical ? window.height : window.width) - window.gap * 2 - padding * 2
    readonly property real side: Math.min(Style.space(window.vertical ? 116 : 168), room / Math.max(1, windows.length))

    property real presence: shown ? 1 : 0
    Behavior on presence {
      id: previewsShowing
      NumberAnimation {
        duration: Style.duration(previewsShowing.targetValue > 0 ? Style.openDuration : Style.closeDuration)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
    onPresenceChanged: if (presence === 0) windows = []

    visible: presence > 0
    opacity: presence
    scale: Style.closedScale + (1 - Style.closedScale) * presence
    transformOrigin: window.popOrigin
    width: cards.width + padding * 2
    height: cards.height + padding * 2
    x: window.popupX(slot, previews)
    y: window.popupY(slot, previews)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    HoverHandler {
      id: cardHover
      onHoveredChanged: hovered ? leaveTimer.stop() : leaveTimer.restart()
    }

    Grid {
      id: cards
      x: previews.padding
      y: previews.padding
      columns: window.vertical ? 1 : Math.max(1, previews.windows.length)

      Repeater {
        // Keyed, so a window closing or coming forward leaves the others'
        // pictures as they are.
        model: ScriptModel {
          objectProp: "address"
          values: previews.windows
        }

        delegate: DockPreview {
          width: window.vertical ? Style.space(168) : previews.side
          height: window.vertical ? previews.side : Style.space(124)
          icon: window.dock && previews.slot ? window.dock.iconFor(previews.slot.modelData) : ""
          matched: !!window.dock && !!previews.slot && window.dock.iconMatchedFor(previews.slot.modelData)
          matcher: window.dock && window.dock.appLibrary ? window.dock.appLibrary.iconMatcher : null
          onPicked: {
            window.endHover()
            window.dock.bringForward(modelData)
          }
        }
      }
    }
  }

  BorderSurface {
    id: menu

    readonly property var item: window.menuItem
    readonly property bool hasEntry: !!item && !!window.dock && !!window.dock.entryFor(item)
    readonly property bool running: !!item && item.windows.length > 0

    // Grows out of the dock, and takes nothing more once it is closing.
    property real shown: window.menuOpen ? 1 : 0
    Behavior on shown {
      id: menuShowing
      NumberAnimation {
        duration: Style.duration(menuShowing.targetValue > 0 ? Style.openDuration : Style.closeDuration)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
    onShownChanged: if (shown === 0) window.clearMenu()

    visible: window.contentShown && shown > 0
    enabled: window.menuOpen
    opacity: shown
    scale: Style.closedScale + (1 - Style.closedScale) * shown
    transformOrigin: window.position === "top" ? Item.Top
      : window.position === "left" ? Item.Left
      : window.position === "right" ? Item.Right : Item.Bottom
    // The rows fill the menu, so what they need is asked of their labels.
    readonly property real rowsWidth: menuColumn.children.reduce((widest, row) => row.visible && row.contentWidth ? Math.max(widest, row.contentWidth) : widest, 0)
    width: Math.max(Style.space(140), Math.ceil(rowsWidth), emptyQuestion.visible ? emptyQuestion.implicitWidth : 0) + padding * 2
    height: menuColumn.implicitHeight + padding * 2
    x: window.popupX(window.menuSlot, menu)
    y: window.popupY(window.menuSlot, menu)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    Column {
      id: menuColumn
      x: menu.contentLeftInset
      y: menu.contentTopInset
      width: menu.width - menu.contentLeftInset - menu.contentRightInset

      PopupMenuRow {
        id: positionRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.position")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "position"
        onHoveredChanged: if (hovered) window.openSubmenu = "position"
        onTriggered: window.openSubmenu = "position"
      }

      PopupMenuRow {
        id: layoutRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.layout")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "layout"
        onHoveredChanged: if (hovered) window.openSubmenu = "layout"
        onTriggered: window.openSubmenu = "layout"
      }

      PopupMenuRow {
        id: visibilityRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.visibility")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "visibility"
        onHoveredChanged: if (hovered) window.openSubmenu = "visibility"
        onTriggered: window.openSubmenu = "visibility"
      }

      PopupMenuRow {
        id: backgroundRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.background")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "background"
        onHoveredChanged: if (hovered) window.openSubmenu = "background"
        onTriggered: window.openSubmenu = "background"
      }

      PopupMenuRow {
        id: sizeRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.size")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "size"
        onHoveredChanged: if (hovered) window.openSubmenu = "size"
        onTriggered: window.openSubmenu = "size"
      }

      PopupMenuRow {
        id: spacingRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.spacing")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "spacing"
        onHoveredChanged: if (hovered) window.openSubmenu = "spacing"
        onTriggered: window.openSubmenu = "spacing"
      }

      PopupMenuRow {
        id: paddingRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.padding")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "padding"
        onHoveredChanged: if (hovered) window.openSubmenu = "padding"
        onTriggered: window.openSubmenu = "padding"
      }

      PopupMenuRow {
        id: magnificationRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.magnification")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "magnification"
        onHoveredChanged: if (hovered) window.openSubmenu = "magnification"
        onTriggered: window.openSubmenu = "magnification"
      }

      PopupMenuRow {
        id: showRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.show")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "show"
        onHoveredChanged: if (hovered) window.openSubmenu = "show"
        onTriggered: window.openSubmenu = "show"
      }

      PopupMenuRow {
        visible: window.trashMenu && !window.emptying
        text: Commons.I18n.t("dock.open")
        onTriggered: {
          window.dock.openTrash()
          window.closeMenu()
        }
      }

      Text {
        id: emptyQuestion
        visible: window.trashMenu && window.emptying
        height: Style.spacing.popupRowHeight
        leftPadding: Style.spacing.controlPaddingX
        rightPadding: Style.spacing.controlPaddingX
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        text: Commons.I18n.t("dock.emptyTrashConfirm")
        color: Commons.Color.popups.text
        opacity: 0.7
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }

      // Asks first, and only then empties it.
      PopupMenuRow {
        visible: window.trashMenu && !!window.dock && window.dock.trashFull
        text: Commons.I18n.t("dock.emptyTrash")
        onTriggered: {
          if (!window.emptying) {
            window.emptying = true
            return
          }
          window.dock.emptyTrash()
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: window.trashMenu && window.emptying
        text: Commons.I18n.t("common.cancel")
        onTriggered: window.closeMenu()
      }

      PopupMenuRow {
        visible: menu.hasEntry && menu.running
        text: Commons.I18n.t("dock.newWindow")
        onTriggered: {
          window.dock.launch(menu.item)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.hasEntry
        text: menu.item && menu.item.pinned ? Commons.I18n.t("dock.removeFromDock") : Commons.I18n.t("dock.keepInDock")
        onTriggered: {
          window.dock.setPinned(menu.item.key, !menu.item.pinned)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.hasEntry && !!window.dock.appLibrary && window.dock.appLibrary.iconMatchable(window.dock.iconFor(menu.item))
        text: window.dock && window.dock.iconMatchedFor(menu.item) ? Commons.I18n.t("dock.keepOriginalIcon") : Commons.I18n.t("dock.matchIcon")
        onTriggered: {
          window.dock.appLibrary.setIconMatched(menu.item.key, !window.dock.iconMatchedFor(menu.item))
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.running && window.dock.backstageOn
        text: window.dock && window.dock.isPaused(menu.item) ? Commons.I18n.t("dock.bringBack") : Commons.I18n.t("dock.sendBackstage")
        onTriggered: {
          window.dock.backstage.actOn(window.dock.isPaused(menu.item) ? "wake" : "now", window.dock.addressesOf(menu.item))
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.running && window.dock.backstageOn
        text: Commons.I18n.t("dock.fullSpeed")
        checked: visible && window.dock.backstage.alwaysFull(window.dock.addressesOf(menu.item))
        onTriggered: {
          window.dock.backstage.actOn(checked ? "allow" : "full", window.dock.addressesOf(menu.item))
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.running
        text: Commons.I18n.t("dock.quit")
        onTriggered: {
          window.dock.quit(menu.item)
          window.closeMenu()
        }
      }
    }
  }

  BorderSurface {
    id: submenu

    // Wide enough for its longest choice with its tick, which a translation
    // can make longer than any in English: of the choices showing, or of every
    // submenu's.
    function widestOf(showing) {
      var width = 0
      for (let i = 0; i < submenuColumn.children.length; i++) {
        const choice = submenuColumn.children[i]
        if ((choice.visible || !showing) && choice.contentWidth > width) width = choice.contentWidth
      }
      return width
    }
    readonly property Item row: window.openSubmenu === "position" ? positionRow
      : window.openSubmenu === "layout" ? layoutRow
      : window.openSubmenu === "visibility" ? visibilityRow
      : window.openSubmenu === "background" ? backgroundRow
      : window.openSubmenu === "size" ? sizeRow
      : window.openSubmenu === "spacing" ? spacingRow
      : window.openSubmenu === "padding" ? paddingRow
      : window.openSubmenu === "magnification" ? magnificationRow
      : window.openSubmenu === "show" ? showRow
      : null

    property real shown: window.menuOpen && window.settingsMenu && !!row ? 1 : 0
    Behavior on shown {
      id: submenuShowing
      NumberAnimation {
        duration: Style.duration(submenuShowing.targetValue > 0 ? Style.openDuration : Style.closeDuration)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    visible: menu.visible && shown > 0
    enabled: window.menuOpen
    opacity: shown
    scale: Style.closedScale + (1 - Style.closedScale) * shown
    transformOrigin: window.submenuBefore ? Item.Right : Item.Left
    width: Math.max(Style.space(140), Math.ceil(widestOf(true))) + padding * 2
    height: submenuColumn.implicitHeight + padding * 2
    x: window.submenuX(submenu)
    y: window.submenuY(row, submenu)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    Column {
      id: submenuColumn
      x: submenu.contentLeftInset
      y: submenu.contentTopInset
      width: submenu.width - submenu.contentLeftInset - submenu.contentRightInset

      Repeater {
        model: [["top", Commons.I18n.t("dock.positionTop")], ["bottom", Commons.I18n.t("dock.positionBottom")], ["left", Commons.I18n.t("dock.positionLeft")], ["right", Commons.I18n.t("dock.positionRight")]]

        // Each row acts, then closes the menu: the actions read its item.
        delegate: PopupMenuRow {
          required property var modelData

          // The bar's edge is no place for the dock, so it isn't offered.
          visible: window.openSubmenu === "position" && modelData[0] !== window.barEdge
          text: modelData[1]
          checked: window.position === modelData[0]
          onTriggered: {
            if (modelData[0] !== window.position) window.moveTo(modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["dwindle", Commons.I18n.t("dock.layoutTiling")], ["floating", Commons.I18n.t("dock.layoutFloating")], ["scrolling", Commons.I18n.t("dock.layoutScrolling")], ["orbit", Commons.I18n.t("dock.layoutOrbit")], ["grid", Commons.I18n.t("dock.layoutGrid")], ["atlas", Commons.I18n.t("dock.layoutAtlas")], ["canvas", Commons.I18n.t("dock.layoutCanvas")], ["deck", Commons.I18n.t("dock.layoutDeck")], ["duo", Commons.I18n.t("dock.layoutDuo")], ["zones", Commons.I18n.t("dock.layoutZones")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "layout"
          text: modelData[1]
          // The layout of the workspace being looked at, which picking one
          // switches along with the default.
          checked: !!window.dock && (window.dock.modes[window.workspaceId] || "dwindle") === modelData[0]
          onTriggered: {
            window.setLayout(modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["always", Commons.I18n.t("dock.visibilityAlways")], ["floating", Commons.I18n.t("dock.visibilityFloating")], ["smart", Commons.I18n.t("dock.visibilitySmart")], ["first-app", Commons.I18n.t("dock.visibilityFirstApp")], ["hidden", Commons.I18n.t("dock.visibilityHidden")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "visibility"
          text: modelData[1]
          checked: !!window.dock && window.dock.visibility === modelData[0]
          onTriggered: {
            Util.execDetached("reynard-dock visibility " + modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["auto", Commons.I18n.t("dock.backgroundAuto")], ["glassy", Commons.I18n.t("dock.backgroundGlassy")], ["opaque", Commons.I18n.t("dock.backgroundOpaque")], ["none", Commons.I18n.t("dock.backgroundClear")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "background"
          text: modelData[1]
          checked: !!window.dock && window.dock.background === modelData[0]
          onTriggered: {
            Util.execDetached("reynard-dock background " + modelData[0])
            window.closeMenu()
          }
        }
      }

      // Any size between can be set in Settings, and then none is ticked.
      Repeater {
        model: [[75, Commons.I18n.t("dock.sizeSmall")], [100, Commons.I18n.t("dock.sizeMedium")], [125, Commons.I18n.t("dock.sizeLarge")], [150, Commons.I18n.t("dock.sizeExtraLarge")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "size"
          text: modelData[1]
          checked: !!window.dock && window.dock.size === modelData[0]
          onTriggered: {
            Util.execDetached("reynard-dock size " + modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [[50, Commons.I18n.t("dock.spacingTight")], [100, Commons.I18n.t("dock.spacingNormal")], [150, Commons.I18n.t("dock.spacingRoomy")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "spacing"
          text: modelData[1]
          checked: !!window.dock && window.dock.spacing === modelData[0]
          onTriggered: {
            Util.execDetached("reynard-dock spacing " + modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [[50, Commons.I18n.t("dock.paddingTight")], [100, Commons.I18n.t("dock.paddingNormal")], [150, Commons.I18n.t("dock.paddingRoomy")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "padding"
          text: modelData[1]
          checked: !!window.dock && window.dock.padding === modelData[0]
          onTriggered: {
            Util.execDetached("reynard-dock padding " + modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [[100, Commons.I18n.t("dock.magnificationOff")], [115, Commons.I18n.t("dock.magnificationSmall")], [150, Commons.I18n.t("dock.magnificationMedium")], [200, Commons.I18n.t("dock.magnificationLarge")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "magnification"
          text: modelData[1]
          checked: !!window.dock && window.dock.magnification === modelData[0]
          onTriggered: {
            Util.execDetached("reynard-dock magnification " + modelData[0])
            window.closeMenu()
          }
        }
      }

      // Each turns on and off by itself, so the menu stays for the next.
      Repeater {
        model: [["trash", Commons.I18n.t("dock.trash")], ["badges", Commons.I18n.t("dock.badges")], ["previews", Commons.I18n.t("dock.previews")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "show"
          text: modelData[1]
          checked: !!window.dock && window.dock[modelData[0] + "Shown"]
          onTriggered: Util.execDetached("reynard-dock " + modelData[0] + (checked ? " off" : " on"))
        }
      }
    }
  }
}
