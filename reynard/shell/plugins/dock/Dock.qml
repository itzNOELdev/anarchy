pragma ComponentBehavior: Bound
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "DockModel.js" as DockModel

// An app dock: pinned apps, running apps, and a grid of every app. A floating
// workspace has no tiles to hand the apps out, so the dock is a place to find
// them there. Tiled workspaces get it too, unless turned off. It stays out
// on an empty workspace and hides once there is a window, and it is where
// minimized windows wait.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property var appLibrary: shell ? shell.appLibrary : null
  readonly property var dockConfig: shell && shell.shellConfig && shell.shellConfig.dock ? shell.shellConfig.dock : ({})
  readonly property var defaultDockConfig: shell && shell.defaultsConfig && shell.defaultsConfig.dock ? shell.defaultsConfig.dock : ({})
  readonly property string position: DockModel.normalizePosition(dockConfig.position)
  readonly property bool vertical: DockModel.isVertical(position)
  readonly property string visibility: DockModel.normalizeVisibility(dockConfig.visibility, dockConfig.autohide)
  // Auto unless set to glassy, opaque or none, or turned on or off as the
  // backdrop it used to be.
  readonly property string background: dockConfig.background || (dockConfig.backdrop === false ? "none" : dockConfig.backdrop === true ? "glassy" : "auto")
  // Hyprland blurs behind the dock only while its toggle follows a dock that is
  // turned on and may show a glassy shelf, so whatever wrote shell.json, the shell
  // brings it along, from its first start onwards.
  readonly property bool blurred: (background === "auto" || background === "glassy") && visibility !== "off"
  onBlurredChanged: Util.execDetached("reynard-dock sync-glass")

  // The bin at the end of the dock. It watches the trash folder, which is made
  // if nothing was ever thrown away, as there is no watching it before.
  readonly property bool trashShown: dockConfig.trash !== false
  readonly property string trashPath: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/Trash/files"
  readonly property bool trashFull: trashFolder.count > 0
  property bool trashReady: false
  onTrashShownChanged: root.readyTrash()

  function readyTrash() {
    if (root.trashShown && !root.trashReady) trashMaker.running = true
  }

  Process {
    id: trashMaker
    command: ["mkdir", "-p", "-m", "700", root.trashPath]
    onExited: root.trashReady = true
  }

  FolderListModel {
    id: trashFolder
    folder: root.trashShown && root.trashReady ? Util.fileUrl(root.trashPath) : ""
    showHidden: true
    showDirs: true
    sortField: FolderListModel.Unsorted
  }

  // The icon set's own bin, or the system's in a set without one.
  function trashIcon() {
    var name = root.trashFull ? "trash-full" : "trash"
    if (!root.appLibrary) return ""
    return root.appLibrary.iconSource((root.appLibrary.iconIndex["reynard-" + name] ? "reynard-" : "user-") + name)
  }

  function openTrash() {
    if (root.appLibrary) root.appLibrary.launch("stash", Commons.I18n.t("dock.trash"), [root.trashPath])
  }

  function emptyTrash() {
    trashJob.createObject(root, { command: ["gio", "trash", "--empty"], running: true })
  }

  function throwAway(files) {
    var paths = files.filter(function(file) { return file.charAt(0) === "/" })
    if (paths.length > 0) trashJob.createObject(root, { command: ["gio", "trash", "--"].concat(paths), running: true })
  }

  Component {
    id: trashJob

    Process {
      id: job
      stderr: StdioCollector { id: complaint }
      onExited: function(code) {
        if (code !== 0) Util.notify(Commons.I18n.t("dock.trashFailed"), complaint.text.trim())
        job.destroy()
      }
    }
  }

  // How Backstage runs an app: null without it.
  readonly property var backstage: root.shell ? root.shell.firstPartyServiceFor("reynard.backstage") : null
  readonly property bool backstageOn: !!backstage && backstage.on
  function addressesOf(item) {
    return item ? item.windows.map(function(open) { return open.address }) : []
  }
  function isPaused(item) {
    return !!root.backstage && root.backstage.levelOf(addressesOf(item)) === "paused"
  }

  // How many notifications each app has sent since it was last in use, by the
  // key of its slot.
  readonly property bool badgesShown: dockConfig.badges !== false
  property var unseen: ({})
  readonly property string activeKey: {
    for (let i = 0; i < root.items.length; i++)
      if (root.items[i].windows.some(function(open) { return open.toplevel.activated })) return root.items[i].key
    return ""
  }
  onActiveKeyChanged: {
    if (!root.unseen[root.activeKey]) return
    var next = Object.assign({}, root.unseen)
    delete next[root.activeKey]
    root.unseen = next
  }

  // The desktop-entry hint names the app; one that sends none, or a path as
  // Chrome does, goes by its name.
  Connections {
    target: root.shell ? root.shell.firstPartyServiceFor("reynard.notifications") : null
    ignoreUnknownSignals: true
    function onArrived(desktopEntry, app) {
      var id = DockModel.normalizeId(desktopEntry)
      var entry = (id && id.indexOf("/") < 0 && root.entryForAppId(id)) || (app && root.entryForAppId(app))
      var key = entry ? root.slotKey(entry, root.pinnedKeys) : ""
      if (!key || key === root.activeKey) return
      var next = Object.assign({}, root.unseen)
      next[key] = (next[key] || 0) + 1
      root.unseen = next
    }
  }

  // A dock being dragged by its apps button: the screen it is on, the edge it
  // would land on, and its size, for the outline that previews the move.
  property var moveScreen: null
  property string moveEdge: ""
  property real moveLength: 0
  property real moveThickness: 0
  // The space the bar and others reserve on that screen, without the dock's.
  property var moveReserved: [0, 0, 0, 0]

  // A dock that dodges the active window leaves the watching to Hyprland
  // (default/hypr/dock-dodge.lua): it is told where the dock stands on each
  // monitor, and answers with an event when that window gets there or leaves.
  readonly property bool dodges: visibility === "smart"
  // By monitor name, whether to make way on the workspace it was asked about.
  property var dodgeReports: ({})
  onDodgesChanged: {
    if (dodges) Hyprland.refreshMonitors()
    else dodgeReports = ({})
    Qt.callLater(root.watchDodge)
  }

  function watchDodge() {
    var areas = []
    var windows = docks.instances
    for (let i = 0; i < windows.length; i++) {
      if (windows[i].dodgeArea) areas.push(windows[i].dodgeArea)
    }
    Hyprland.dispatch("function() o.dodge_dock({ " + areas.join(", ") + " }) end")
  }

  function readDodge(data) {
    var parts = String(data).split(",")
    if (parts[0] !== "reynard-dock-dodge" || parts.length !== 4) return
    var next = Object.assign({}, root.dodgeReports)
    next[parts[1]] = { workspace: Number(parts[2]), dodge: parts[3] === "1" }
    root.dodgeReports = next
  }

  // The dock's order for the session, as desktop ids, set when the user moves
  // an app: a drag moves it, and keeping it in the dock puts it at the end. An
  // app the order does not know yet goes at the end. Pins are saved in this
  // order.
  property var order: []

  // A reorder shows at once rather than when the saved config comes back.
  // Pins saved from outside the dock in another order, such as a reset to the
  // defaults, take over from the session's order.
  property var pendingPins: null
  onDockConfigChanged: {
    if (!pendingPins && !DockModel.orderKeepsPins(order, DockModel.pinnedIds(dockConfig, defaultDockConfig))) order = []
    pendingPins = null
  }

  // Entries that can claim a terminal app's window: those run in a terminal,
  // and those that hand the terminal an app id of their own.
  readonly property var terminalEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (let i = 0; i < values.length; i++) {
      const entry = values[i]
      if (entry.runInTerminal || String(entry.execString || "").indexOf("--app-id=") >= 0)
        out.push({ id: entry.id, execString: entry.execString, command: entry.command, runInTerminal: entry.runInTerminal })
    }
    return out
  }

  // Entries that name a web app's window, which can claim that app's other
  // windows.
  readonly property var webAppEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (let i = 0; i < values.length; i++) {
      const entry = values[i]
      if (String(entry.startupClass || "").indexOf("chrome-") === 0)
        out.push({ id: entry.id, startupClass: entry.startupClass })
    }
    return out
  }

  function entryForAppId(appId) {
    var entry = DesktopEntries.heuristicLookup(appId)
    if (entry) return entry
    var id = DockModel.claimingEntryId(appId, root.terminalEntries) || DockModel.webAppEntryId(appId, root.webAppEntries)
    return id ? DesktopEntries.byId(id) : null
  }

  // The key of the slot an app's windows go to.
  function slotKey(entry, pinned) {
    return DockModel.standInKey(entry.id, entry.categories, pinned)
  }

  // A pinned app that is not installed has nothing to launch, so it is left
  // out until it is. Windows are matched to the desktop entry that claims them.
  readonly property var items: {
    var appsRevision = DesktopEntries.applications.values.length
    var pinned = (root.pendingPins || DockModel.pinnedIds(dockConfig, defaultDockConfig)).filter(function(id) {
      return !!DesktopEntries.byId(id)
    })

    var windows = []
    var toplevels = Hyprland.toplevels.values
    for (let i = 0; i < toplevels.length; i++) {
      const toplevel = toplevels[i].wayland
      if (!toplevel || !toplevel.appId) continue
      const workspace = toplevels[i].workspace
      const minimized = !!workspace && DockModel.isMinimizedWorkspace(workspace.name)
      // A dialog belongs to its parent's window and has no place of its own,
      // unless it is minimized: the dock is then the only way back to it.
      if (toplevel.parent && !minimized) continue
      const entry = root.entryForAppId(toplevel.appId)
      windows.push({
        key: entry ? root.slotKey(entry, pinned) : toplevel.appId,
        hasEntry: !!entry && !entry.noDisplay,
        workspaceId: workspace ? workspace.id : -1,
        minimized: minimized,
        address: toplevels[i].address,
        toplevel: toplevel
      })
    }

    return DockModel.inSections(DockModel.orderItems(DockModel.buildItems(pinned, windows), root.order))
  }
  readonly property int pinnedCount: root.items.filter(function(item) { return item.pinned }).length

  readonly property var itemsByKey: {
    var byKey = {}
    for (let i = 0; i < root.items.length; i++) byKey[root.items[i].key] = root.items[i]
    return byKey
  }

  function itemFor(key) {
    return root.itemsByKey[key] || null
  }

  // The dock's slots follow this model rather than the items list itself, so
  // a slot survives a window opening or closing instead of being rebuilt
  // under the pointer, and a reorder moves slots rather than replacing them.
  property alias itemModel: itemModel

  ListModel { id: itemModel }

  onItemsChanged: syncItemModel()

  function shownKeys() {
    return root.items.map(function(item) { return item.key })
  }

  function syncItemModel() {
    var keys = root.items.map(function(item) { return item.key })
    for (let i = 0; i < keys.length; i++) {
      if (i < itemModel.count && itemModel.get(i).key === keys[i]) continue
      let found = -1
      for (let j = i + 1; j < itemModel.count; j++) {
        if (itemModel.get(j).key === keys[i]) { found = j; break }
      }
      if (found >= 0) itemModel.move(found, i, 1)
      else itemModel.insert(i, { key: keys[i] })
    }
    if (itemModel.count > keys.length) itemModel.remove(keys.length, itemModel.count - keys.length)
    root.settleLaunches()
  }

  // An app launched from the dock pulses its dot until a new window of it
  // shows up, a bar panel opens, or ten seconds pass.
  property var launches: ({})
  readonly property int launchTimeout: 10000

  function isLaunching(key) {
    return root.launches[key] !== undefined
  }

  function settleLaunches() {
    var next = {}
    var changed = false
    var now = Date.now()
    for (let key in root.launches) {
      const launch = root.launches[key]
      const item = root.itemsByKey[key]
      const windows = item ? item.windows.length : 0
      if (windows > launch.windows || now - launch.at > root.launchTimeout) changed = true
      else next[key] = launch
    }
    if (changed) root.launches = next
  }

  Timer {
    interval: 1000
    repeat: true
    running: Object.keys(root.launches).length > 0
    onTriggered: root.settleLaunches()
  }

  Connections {
    target: root.shell ? root.shell.bar : null
    ignoreUnknownSignals: true
    function onActivePopoutChanged() {
      if (root.shell.bar.activePopout && Object.keys(root.launches).length > 0) root.launches = ({})
    }
  }

  function entryFor(item) {
    return item ? DesktopEntries.byId(item.key) : null
  }

  function nameFor(item) {
    var entry = entryFor(item)
    return entry ? (root.appLibrary ? root.appLibrary.entryName(entry) : entry.name) : item ? item.key : ""
  }

  function iconFor(item) {
    var entry = entryFor(item)
    var candidates = DockModel.iconCandidates(entry ? entry.icon : "", item ? item.key : "")
    if (root.appLibrary) return root.appLibrary.iconSource(candidates)
    for (let i = 0; i < candidates.length; i++) {
      const themed = Quickshell.iconPath(candidates[i], true)
      if (themed.length > 0) return themed
    }
    return Quickshell.iconPath("application-x-executable", true)
  }

  function iconMatchedFor(item) {
    var entry = entryFor(item)
    return !!item && !!root.appLibrary && root.appLibrary.iconMatched(iconFor(item), entry ? entry.id : item.key)
  }

  // Whether an app can be handed files to open: its command says where they go.
  function opensFiles(item) {
    var entry = entryFor(item)
    return !!entry && /%[fFuU]/.test(String(entry.execString || ""))
  }

  function launch(item, files) {
    var entry = entryFor(item)
    if (!entry) return
    var next = Object.assign({}, root.launches)
    next[item.key] = { at: Date.now(), windows: item.windows.length }
    root.launches = next
    root.launchEntry(entry, files)
  }

  function launchEntry(entry, files) {
    if (entry && root.appLibrary) root.appLibrary.launch(entry.id, entry.name, files || [])
  }

  function activate(item) {
    if (!item) return
    var monitor = Hyprland.focusedMonitor
    var workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    var mode = root.appLibrary ? root.appLibrary.dockClickMode(item.key) : ""
    var index = DockModel.pickClickWindow(mode, item.windows.map(function(window) {
      return { workspaceId: window.workspaceId, minimized: window.minimized, activated: window.toplevel.activated }
    }), workspaceId)
    if (index < 0) {
      root.launch(item)
      return
    }
    root.bringForward(item.windows[index])
  }

  readonly property int size: DockModel.normalizeSize(dockConfig.size)
  readonly property int spacing: DockModel.normalizeRoom(dockConfig.spacing, 25)
  readonly property int padding: DockModel.normalizeRoom(dockConfig.padding, 50)
  readonly property int magnification: DockModel.normalizeMagnification(dockConfig.magnification)
  readonly property bool previewsShown: dockConfig.previews !== false

  function cycle(item, step) {
    if (!item) return
    var index = DockModel.cycleWindow(item.windows.map(function(open) {
      return { minimized: open.minimized, activated: open.toplevel.activated }
    }), step)
    if (index >= 0 && !item.windows[index].toplevel.activated) root.bringForward(item.windows[index])
  }

  property var pendingNoAnimUnsets: []

  function scheduleNoAnimUnset(address) {
    if (pendingNoAnimUnsets.indexOf(address) < 0)
      pendingNoAnimUnsets = pendingNoAnimUnsets.concat([address])
    noAnimUnsetTimer.restart()
  }

  function flushNoAnimUnsets() {
    noAnimUnsetTimer.stop()
    var addresses = pendingNoAnimUnsets
    pendingNoAnimUnsets = []
    for (let i = 0; i < addresses.length; i++)
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"unset\", window = \"address:" + addresses[i] + "\" })")
  }

  // If the dock is disabled or reloaded within 400ms of restoring a minimized
  // window, flush pending resets immediately so no_anim isn't left stuck on.
  Component.onDestruction: {
    flushNoAnimUnsets()
    if (root.dodges) Hyprland.dispatch("function() o.dodge_dock({}) end")
  }

  Timer {
    id: noAnimUnsetTimer
    interval: 400
    repeat: false
    onTriggered: root.flushNoAnimUnsets()
  }

  // A minimized window first comes back to the workspace in front of the user.
  function bringForward(window) {
    var address = String(window.address || "").trim()
    if (address && address.indexOf("0x") !== 0) address = "0x" + address
    if (!/^0x[0-9a-f]+$/i.test(address)) {
      window.toplevel.activate()
      return
    }
    var target = "window = \"address:" + address + "\""
    if (window.minimized) {
      const monitor = Hyprland.focusedMonitor
      const workspace = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
      if (!(workspace >= 1)) return
      // A restored window is simply there again, without animating in.
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"1\", " + target + " })")
      Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + workspace + "\", " + target + " })")
      scheduleNoAnimUnset(address)
    }
    Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
    // Raising a tiled window also changes the order cycle_next walks.
    Hyprland.dispatch(`function()
      local window = hl.get_window("address:${address}")
      if window and window.floating then
        hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
      end
    end`)
  }

  function quit(item) {
    if (!item) return
    var windows = item.windows.slice()
    for (let i = 0; i < windows.length; i++) windows[i].toplevel.close()
  }

  // An app's windows, or those of every app of its kind for one that stands for
  // the default, such as Browser.
  function windowsOf(entry) {
    var windows = []
    root.items.forEach(function(item) {
      item.windows.forEach(function(open) {
        var owner = root.entryForAppId(open.toplevel.appId)
        if (owner && (owner.id === entry.id || DockModel.standsFor(entry.id, owner.categories))) windows.push(open)
      })
    })
    return windows
  }

  function openApps() {
    if (root.shell) root.shell.hide("reynard.menu")
    appGrid.open()
  }

  function closeApps() {
    if (appGrid.opened) appGrid.close()
  }

  readonly property var pinnedKeys: root.pendingPins || DockModel.pinnedIds(root.dockConfig, root.defaultDockConfig)

  function isPinned(key) {
    return root.pinnedKeys.indexOf(key) >= 0
  }

  // Moves an app to a slot in the dock's order, pinning it there; the pins are
  // saved in the new order. The index counts the slots once the app has left
  // its own.
  function placeAt(key, index) {
    if (!key) return
    root.order = DockModel.orderWithKeyAt(root.shownKeys(), key, index)
    var pinned = {}
    root.pinnedKeys.forEach(function(other) { pinned[other] = true })
    pinned[key] = true
    root.savePins(DockModel.pinsInOrder(root.order, pinned, root.pinnedKeys))
  }

  // A reorder shows at once; the saved config catches up after.
  function savePins(pins) {
    root.pendingPins = pins
    Util.execDetached("reynard-dock pinned " + pins.map(function(id) { return Util.shellQuote(id) }).join(" "))
  }

  // An app dropped among the pinned ones is pinned there, and one dropped past
  // the line that parts them from the running ones is not pinned any more.
  function moveItem(fromIndex, toIndex, pinned) {
    var key = root.shownKeys()[fromIndex]
    if (!key || (fromIndex === toIndex && pinned === root.isPinned(key))) return
    if (pinned) {
      root.placeAt(key, toIndex)
      return
    }
    root.order = DockModel.orderWithKeyAt(root.shownKeys(), key, toIndex)
    if (root.isPinned(key)) root.setPinned(key, false)
  }

  // An app dropped before the slot at index, counted as the slots stand.
  function pinAt(key, index) {
    var from = root.shownKeys().indexOf(key)
    root.placeAt(key, from >= 0 && from < index ? index - 1 : index)
  }

  // Keeping an app in the dock puts it at the end; taking one out leaves it in
  // its slot while it still runs.
  function setPinned(key, pinned) {
    if (!key) return
    if (pinned) {
      root.placeAt(key, root.shownKeys().length)
    } else {
      root.pendingPins = root.pinnedKeys.filter(function(other) { return other !== key })
      Util.execDetached("reynard-dock unpin " + Util.shellQuote(key))
    }
  }

  // Each workspace's layout is read once and cached. It only changes through
  // the layout commands, which ask the dock to refresh, or a config reload.
  // A refresh reads every layout again but keeps the old ones until the new
  // ones arrive: a theme switch reloads the config, and clearing them would
  // hide the dock in the middle of the switch.
  property var modes: ({})
  property var readModes: ({})
  property var pendingModes: []
  property int modeGeneration: 0
  property int modeProcWorkspace: -1
  property int modeProcGeneration: 0

  function isFloating(workspaceId) {
    return root.modes[workspaceId] === "floating" || root.modes[workspaceId] === "canvas"
  }

  function readMode(workspaceId) {
    if (!(workspaceId >= 1) || root.readModes[workspaceId]) return
    root.readModes[workspaceId] = true
    root.pendingModes.push(workspaceId)
    root.readNextMode()
  }

  function readNextMode() {
    if (modeProc.running || root.pendingModes.length === 0) return
    root.modeProcWorkspace = root.pendingModes.shift()
    root.modeProcGeneration = root.modeGeneration
    modeProc.command = ["reynard-hyprland-workspace-layout-current", String(root.modeProcWorkspace)]
    modeProc.running = true
  }

  function refresh() {
    root.readModes = ({})
    root.pendingModes = []
    root.modeGeneration++
    var monitors = Hyprland.monitors.values
    for (let i = 0; i < monitors.length; i++) {
      if (monitors[i].activeWorkspace) root.readMode(monitors[i].activeWorkspace.id)
    }
    // Read the rest ahead of time, so the dock shows or hides the moment the
    // user switches to one.
    var workspaces = Hyprland.workspaces.values
    for (let j = 0; j < workspaces.length; j++) root.readMode(workspaces[j].id)
  }

  Component.onCompleted: {
    readyTrash()
    refresh()
    syncItemModel()
    Util.execDetached("reynard-dock sync-glass")
  }

  Process {
    id: modeProc
    stdout: StdioCollector {
      onStreamFinished: {
        var mode = text.trim()
        // A read that started before a refresh may predate the change.
        if (root.modeProcGeneration !== root.modeGeneration) return
        // A failed read is tried again the next time it is asked for.
        if (!mode) {
          delete root.readModes[root.modeProcWorkspace]
          return
        }
        var next = Object.assign({}, root.modes)
        next[root.modeProcWorkspace] = mode
        root.modes = next
      }
    }
    // Deferred: the process still reports running while it signals exit.
    onExited: Qt.callLater(root.readNextMode)
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") {
        root.refresh()
        if (root.dodges) root.watchDodge()
      }
      else if (name === "custom" && root.dodges) root.readDodge(event.data)
      // Hyprland's window and workspace lists do not follow fullscreen on
      // their own.
      else if (name === "fullscreen") {
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
      }
    }
  }

  Commons.ShellIpc {
    target: "reynard.dock"

    // The layout commands call this after changing a workspace's mode.
    function refresh(): void { root.refresh() }
    function apps(): void { appGrid.opened ? appGrid.close() : root.openApps() }
  }

  // An app dragged out of the app grid: the grid holds the pointer and
  // reports where it is, and the dock on that screen shows where it would land.
  function dockOn(screen) {
    var windows = docks.instances
    for (let i = 0; i < windows.length; i++) {
      if (windows[i].screen === screen) return windows[i]
    }
    return null
  }

  function moveExternalDrag(screen, x, y) {
    var windows = docks.instances
    for (let i = 0; i < windows.length; i++) {
      if (windows[i].screen === screen) windows[i].moveExternalDrag(x, y)
      else windows[i].endExternalDrag()
    }
  }

  function dropExternalDrag(screen, x, y, key) {
    var target = root.dockOn(screen)
    if (target) target.dropExternalDrag(x, y, key)
    root.endExternalDrag()
  }

  function endExternalDrag() {
    var windows = docks.instances
    for (let i = 0; i < windows.length; i++) windows[i].endExternalDrag()
  }

  Variants {
    id: docks
    model: Quickshell.screens

    delegate: Component {
      DockWindow {
        required property var modelData

        screen: modelData
        dock: root
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      DockMovePreview {
        required property var modelData

        screen: modelData
        showOn: modelData
        dock: root
      }
    }
  }

  AppGrid {
    id: appGrid
    appLibrary: root.appLibrary
    dock: root
  }
}
