pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "MenuModel.js" as MenuModel

Item {
  id: root

  // Injected by reynard-shell when this plugin is summoned.
  property string reynardPath: Quickshell.env("REYNARD_PATH")
  property var shell: null
  property var manifest: null

  // Plugin lifecycle hooks. The host calls open(payloadJson) after
  // `reynard-shell shell summon reynard.menu ...` and close() when hidden.
  property string pendingInitialMenu: "root"

  function open(payloadJson) {
    var payload = ({})
    try { payload = JSON.parse(payloadJson || "{}") } catch (e) { payload = ({}) }

    if (payload.fontFamily) root.fontFamily = payload.fontFamily
    // A shell that started mid-update may never have read the shipped menu
    // whole; reading it again here keeps the menu from opening empty.
    if (root.defaultMenuItems.length === 0) defaultMenuFile.reload()

    if (payload.mode === "keybindings") {
      root.openKeybindings()
    } else if (payload.mode === "select" || payload.mode === "input") {
      root.openDmenu(payload)
    } else {
      root.openRoute(payload.initialMenu || payload.menu || "root")
    }
  }

  function close() {
    root.cancel()
  }

  function refresh() {
    defaultMenuFile.reload()
    userMenuFile.reload()
    root.refreshKeybindings()
    return "ok"
  }

  function ping() { return "ok" }

  property string fontFamily: Style.font.menuFamily
  // JSONC menu definitions. The shell parses both at startup and merges
  // the user file on top of the defaults, so the keybind → IPC → visible
  // path doesn't have to shell out to bash + jq on every open.
  property string defaultMenuPath: reynardPath + "/default/reynard/reynard-menu.jsonc"
  property string userMenuPath: Quickshell.env("HOME") + "/.config/reynard/extensions/reynard-menu.jsonc"
  property var defaultMenuItems: []
  property var userMenuItems: []
  // Whether each file has answered once, loaded or (the user's) missing. At
  // startup both arrive separately, and evaluating guards for the first alone
  // would run the whole batch twice; an open before then evaluates anyway.
  property bool defaultMenuSettled: false
  property bool userMenuSettled: false
  property bool opened: false
  property string mode: "menu"
  readonly property bool dmenuActive: mode === "select" || mode === "input" || mode === "keybindings"
  property string dmenuPrompt: ""
  // The line under a text box: what to type, or what was wrong with it.
  property string dmenuNote: ""
  property var dmenuOptions: []
  property string keybindingsRaw: ""
  property var keybindingsEntries: []
  property var keybindingsOptions: []
  property bool keybindingsLoaded: false
  property bool keybindingsRefreshPending: false
  property var displayRows: []
  property bool dmenuMultiple: false
  property var dmenuSelected: []
  // What the last confirmed change applied; a failed change returns the checks here.
  property var dmenuSaved: []
  property string dmenuChangeKey: ""
  property var dmenuOnChange: []
  property string selectionFile: ""
  property string doneFile: ""
  property int dmenuWidth: 300
  property int dmenuMaxHeight: 0
  property bool requestActive: false
  property bool rowsLoaded: false
  property string activeMenu: "root"
  property string filterText: ""
  // Resets of filterText reach the search line; its edits come back through setFilter.
  onFilterTextChanged: if (filterInput.text !== filterText) filterInput.text = filterText
  property int selectedIndex: 0
  property bool cursorActive: false
  // Rows with an `alt:` or `ctrl:` stand-in show and run it while held.
  property int heldModifiers: 0
  property int requestSerial: 0
  property int applySerial: 0
  property var items: ({})
  property var itemOrder: []
  property var navStack: []
  property var providersLoaded: ({})
  property var providerQueue: []
  property int providerRevision: 0

  // Shared application engine (entries, hidden filters, icons, launch,
  // removal), owned by the shell and also used by the standalone launcher.
  readonly property var appLibrary: root.shell ? root.shell.appLibrary : null
  property bool confirmOpen: false
  property var confirmTarget: null
  onOpenedChanged: {
    heldModifiers = 0
    if (!opened) { confirmOpen = false; confirmTarget = null }
  }
  // Bound to the central [menu] section in shell.toml via Commons.Color.qml.
  // Each color already includes its alpha companion (composed in the
  // singleton), so consumers can drop them straight into a Rectangle.
  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color selectedText: Commons.Color.menu.selectedText
  property color selectedBorder: Commons.Color.menu.selectedBorder
  property var selectedBorderSpec: Border.surfaceSpec("menu", "selected-border", selectedBorder, 0)
  readonly property real rowReservedBorderLeft: Border.left(selectedBorderSpec)
  readonly property real rowReservedBorderRight: Border.right(selectedBorderSpec)
  readonly property int cornerRadius: Style.cornerRadius
  property int contentMargin: Style.spacing.panelPadding
  property int headerHeight: Math.max(Style.space(34), Style.font.title + Style.spacing.controlPaddingY * 2)
  property int contentSpacing: Style.spacing.md
  property int baseRowHeight: Math.max(Style.space(50), Style.font.body + Style.spacing.rowPaddingX * 2)
  property int detailRowHeight: Math.max(Style.space(58), Style.font.body + Style.font.caption + Style.spacing.rowPaddingX * 2)
  // How much of the first hidden row stays visible at the fold — enough to
  // read as a cut-off row rather than a bottom border.
  property int rowPeek: Math.round(baseRowHeight * 0.55)
  property int rowSpacing: Style.spacing.xs
  property int dividerHeight: Style.space(17)
  readonly property var menuWidths: ({ "trigger.capture.screenrecord": 520, "appearance.font": 520, "update.kernel": 520, "setup.security.ssh": 360 })
  property int cardWidth: Math.min(Style.space(root.dmenuActive ? root.dmenuWidth : (root.menuWidths[root.activeMenu] || 300)), panel.roomAcross)
  // Home sets the fold even when a shortcut opens a submenu directly.
  // Its unfiltered entries are also the ones we draw when we go back.
  readonly property var homeEntries: root.opened && !root.dmenuActive ? menuEntries("root") : []
  readonly property int homeRowsHeight: rowListHeight(homeEntries, availableRowsHeight())
  readonly property int visibleRowsHeight: {
    if (root.dmenuActive) return dmenuRowListHeight()
    if (root.activeMenu === "root" && !root.filterText.trim()) return homeRowsHeight
    return rowListHeight(root.displayRows, homeRowsHeight)
  }
  readonly property int inputNoteHeight: mode === "input" && dmenuNote ? contentSpacing + inputNote.implicitHeight : 0
  property int cardHeight: root.dmenuActive
    ? Math.min(contentMargin * 2 + headerHeight + (mode === "input" ? inputNoteHeight : contentSpacing + visibleRowsHeight), panel.room)
    : Math.min(contentMargin * 2 + headerHeight + contentSpacing + visibleRowsHeight, panel.room)

  function finishRequest(selection) {
    if (!root.requestActive || !root.doneFile) {
      root.opened = false
      return
    }

    var activeSelectionFile = root.selectionFile
    var activeDoneFile = root.doneFile
    root.requestActive = false
    root.selectionFile = ""
    root.doneFile = ""

    if (selection === null || selection === undefined) {
      resultProc.command = ["bash", "-c", ": > " + Util.shellQuote(activeDoneFile)]
    } else {
      resultProc.command = ["bash", "-c", "printf '%s\\n' " + Util.shellQuote(selection) + " > " + Util.shellQuote(activeSelectionFile) + "; : > " + Util.shellQuote(activeDoneFile)]
    }
    resultProc.running = true
  }

  function runAction(action) {
    var command = String(action || "")
    if (!command) return

    var summon = MenuModel.summonAction(command)
    if (summon) {
      if (summon.id === "reynard.menu") {
        root.open(summon.payload)
        return
      }
      if (root.shell && root.shell.summon(summon.id, summon.payload)) return
    }

    // Hyprland is still fading the menu out, and a capture would catch it.
    if (command.indexOf("reynard-capture-") === 0 && !Style.reduceMotion) {
      captureDelay.command = command
      captureDelay.restart()
      return
    }

    Util.execDetached(command)
  }

  // Outlasts fadeLayersOut in default/hypr/looknfeel.lua.
  Timer {
    id: captureDelay
    property string command: ""
    interval: 160
    onTriggered: Util.execDetached(command)
  }

  function showsDetail(itemId, detail) {
    return !!detail && (root.filterText || root.dmenuActive)
  }

  function rowHeightForDetail(itemId, detail) {
    return root.showsDetail(itemId, detail) ? root.detailRowHeight : root.baseRowHeight
  }

  // Height the card can devote to rows before running off the screen.
  function availableRowsHeight() {
    var room = panel.cardTop >= 0 && !panel.button ? panel.height - Style.gapsOut - panel.cardTop : panel.room
    var available = room - root.contentMargin * 2 - root.headerHeight - root.contentSpacing
    // A card that swallows the whole screen reads as a page, not a menu.
    return Math.max(0, Math.min(available, Math.round(panel.height * 0.7)))
  }

  // When every row fits, the list gets its full height. When they don't,
  // the card must end mid-row: a clipped row is what tells the eye there is
  // more below the fold, so never come out even on a row boundary.
  function foldedListHeight(totals, available) {
    var count = totals.length
    if (count === 0) return root.baseRowHeight
    if (totals[count - 1] <= available) return totals[count - 1]

    var peek = root.rowPeek
    var full = 0
    while (full < count && totals[full] <= available) full++
    while (full > 1 && totals[full - 1] + root.rowSpacing + peek > available) full--
    if (full < 1) return Math.max(available, root.baseRowHeight)

    return totals[full - 1] + root.rowSpacing + peek
  }

  function rowListHeight(rows, available) {
    if (rows.length === 0) {
      const messageHeight = emptyState.implicitHeight + card.borderTop + card.borderBottom
      return Math.min(available, Math.max(root.baseRowHeight, messageHeight))
    }

    var totals = []
    var total = 0
    var previousSection = ""

    for (let i = 0; i < rows.length; i++) {
      const row = rows[i]
      if (i > 0) total += root.rowSpacing
      if (row.section === "drilldown" && previousSection !== "drilldown") total += root.dividerHeight
      total += root.rowHeightForDetail(row.itemId, row.detail)
      previousSection = row.section
      totals.push(total)
    }

    return Math.min(available, foldedListHeight(totals, available))
  }

  function dmenuRowListHeight() {
    if (root.mode === "input") return 0
    var rows = root.displayRows
    if (rows.length === 0) return root.baseRowHeight

    var available = availableRowsHeight()
    if (root.dmenuMaxHeight > 0) available = Math.min(available, Style.space(root.dmenuMaxHeight))

    var totals = []
    var total = 0
    for (let i = 0; i < rows.length; i++) {
      if (i > 0) total += root.rowSpacing
      total += root.rowHeightForDetail(rows[i].itemId, rows[i].detail)
      totals.push(total)
    }

    return foldedListHeight(totals, available)
  }

  function item(id) {
    return root.items[id] || null
  }

  // ------------------------------------------------------------------
  // JSONC → normalized item array. Mirrors the bash bin's jq pipeline so
  // the on-disk authoring format stays untouched.
  // ------------------------------------------------------------------

  function stripJsonc(raw) {
    return MenuModel.stripJsonc(raw)
  }

  function normalizeAliases(value) {
    return MenuModel.normalizeAliases(value)
  }

  function normalizeItem(id, raw) {
    return MenuModel.normalizeItem(id, raw)
  }

  function parseMenuJsonc(raw) {
    return MenuModel.parseMenuJsonc(raw)
  }

  // Merge defaults + user extension. Later entries override earlier ones
  // on a per-key basis (so the user can tweak label/icon/action without
  // re-declaring the whole row).
  function rebuildItemsFromSources() {
    var mergedMenu = MenuModel.mergeMenuSources(root.defaultMenuItems, root.userMenuItems)
    root.providerRevision += 1
    root.providersLoaded = ({})
    root.providerQueue = []
    root.items = mergedMenu.items
    root.itemOrder = mergedMenu.itemOrder
    root.rowsLoaded = true
    if (root.defaultMenuSettled && root.userMenuSettled) root.evaluateGuards()
    if (root.opened) {
      root.rebuildDisplay()
      if (!root.dmenuActive) {
        if (root.filterText.trim()) root.loadProvidersForSearch()
        else root.loadProviderForMenu(root.activeMenu)
      }
    }
  }

  // A login shell sets REYNARD_PATH to the installed Reynard, so a shell run
  // from anywhere else (a checkout) would be asked about in vain.
  readonly property string ownPath: "export REYNARD_PATH=" + Util.shellQuote(Quickshell.env("REYNARD_PATH")) + "\n"

  // Each known provider is a tiny bash one-liner that enumerates a list and
  // emits one tab-delimited row per item: `label\tvalue\tcurrent`. The shell
  // turns those into menu items children of `menuId`. A `volatile` provider
  // re-runs every time its submenu is entered, so a font installed since the
  // shell started shows up without restarting it.
  readonly property var providers: ({
    "fonts": {
      script: "current=$(reynard-font-current 2>/dev/null); reynard-font-list 2>/dev/null | while read -r f; do [[ -z $f ]] && continue; printf '%s\\t%s\\t%s\\n' \"$f\" \"$f\" \"$current\"; done",
      icon: "",
      volatile: true,
      actionFor: function(value) { return "reynard-font-set " + Util.shellQuote(value) }
    },
    "power-profiles": {
      script: "current=$(powerprofilesctl get 2>/dev/null); reynard-powerprofiles-list 2>/dev/null | while read -r p; do [[ -z $p ]] && continue; printf '%s\\t%s\\t%s\\n' \"$p\" \"$p\" \"$current\"; done",
      icon: "\udb81\udc0b",
      // Profile names are powerprofilesctl ids; only the label is translated,
      // and the id stays searchable through searchTerms.
      labelFor: function(value) {
        if (value === "power-saver") return Commons.I18n.t("menu.powerProfilePowerSaver")
        if (value === "balanced") return Commons.I18n.t("menu.powerProfileBalanced")
        if (value === "performance") return Commons.I18n.t("menu.powerProfilePerformance")
        return value
      },
      actionFor: function(value) { return "reynard-powerprofiles-set autodetect " + Util.shellQuote(value) }
    },
    // Each set of areas has a picture of them for its icon.
    "zones": {
      script: "reynard-hyprland-workspace-zones --list",
      volatile: true,
      tickAfter: true,
      actionFor: function(value) { return "reynard-hyprland-workspace-zones --default " + Util.shellQuote(value) }
    },
    "sessions": {
      script: "reynard-session list | sed 's/.*/&\\t&/'",
      icon: "\udb81\uddb2",
      volatile: true,
      actionFor: function(value) { return "reynard-session open " + Util.shellQuote(value) }
    },
    // Closes what is open first.
    "sessions-switch": {
      script: "reynard-session list | sed 's/.*/&\\t&/'",
      icon: "\udb81\uddb2",
      volatile: true,
      actionFor: function(value) { return "reynard-session switch " + Util.shellQuote(value) }
    },
    // Every option in Settings, so typing one opens Settings on it: label,
    // target, words for it, icon, its font, the page it is on, explanation.
    "settings": {
      script: "den data search --json | jq -r '.[] | [.label, .target, \"\", .terms, .icon, .iconFont, .path, .detail] | map(gsub(\"\\\\s+\"; \" \")) | join(\"\\t\")'",
      icon: "\udb81\udc93",
      setting: true,
      actionFor: function(value) { return "den open " + Util.shellQuote(value) }
    }
  })

  function slugify(value) {
    return MenuModel.slugify(value)
  }

  // The apps provider is QML-native: rows come from the shared AppLibrary
  // (DesktopEntries) instead of a bash enumeration, so they carry image
  // icons, launch feedback, and uninstall support like the launcher.
  function mergeAppRows() {
    if (!root.appLibrary) return

    var rows = root.appLibrary.sortedEntries("")
    var appRows = []
    for (let j = 0; j < rows.length; j++) {
      const entry = rows[j].entry
      const appId = String(entry.id || "")
      if (!appId) continue
      const subtext = root.appLibrary.entrySubtext(entry)
      let aliases = subtext ? [subtext] : []
      try {
        if (entry.keywords && typeof entry.keywords.join === "function") aliases = aliases.concat(entry.keywords)
      } catch (e) { }
      appRows.push({
        id: "apps." + appId,
        parent: "apps",
        kind: "app",
        icon: "",
        appIcon: String(entry.icon || ""),
        appId: appId,
        label: root.appLibrary.entryName(entry),
        title: "",
        target: "",
        description: subtext,
        action: "",
        provider: "",
        aliases: aliases,
        searchTerms: [],
        when: "",
        checked: "",
        disabled: "",
        order: 0
      })
    }

    var merged = MenuModel.mergeAppRows(root.items, root.itemOrder, appRows)
    root.items = merged.items
    root.itemOrder = merged.itemOrder
    if (root.opened) root.rebuildDisplay()
  }

  function startProviderForMenu(id) {
    var entry = root.item(id)
    if (!entry || !entry.provider || root.providersLoaded[id]) return
    if (entry.provider === "apps") {
      root.providersLoaded[id] = true
      root.mergeAppRows()
      return
    }
    var spec = root.providers[entry.provider]
    if (!spec) return

    root.providersLoaded[id] = true
    providerProc.menuId = id
    providerProc.providerKey = entry.provider
    providerProc.revision = root.providerRevision
    providerProc.collected = ""
    providerProc.command = ["bash", "-lc", root.ownPath + spec.script]
    providerProc.running = true
  }

  function mergeProviderRows(rows, menuId, providerKey) {
    var spec = root.providers[providerKey]
    if (!spec) return
    var lines = String(rows || "").split("\n")
    var providerRows = []
    var takenIds = ({})
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i]
      if (!line.trim()) continue
      const parts = line.split("\t")
      const rawLabel = parts[0] || ""
      const label = spec.labelFor ? spec.labelFor(rawLabel) : rawLabel
      const value = parts[1] || parts[0] || ""
      const current = parts[2] || ""
      if (!label) continue
      // Distinct values can slugify alike — Fira Code and Fira-Code both give
      // fira-code — and a repeated id is dropped, which would silently lose a
      // row from the list. Nudge it until it is the row's own.
      let rowId = menuId + "." + root.slugify(value)
      while (takenIds[rowId]) rowId += "-"
      takenIds[rowId] = true

      providerRows.push({
        id: rowId,
        parent: menuId,
        kind: "action",
        icon: (value === current && !spec.tickAfter) ? "✓" : (parts[4] || spec.icon || ""),
        iconFont: parts[5] || "",
        label: (value === current && spec.tickAfter) ? label + " ✓" : label,
        title: "",
        target: "",
        description: parts[7] || "",
        setting: spec.setting === true,
        settingPath: parts[6] || "",
        action: spec.actionFor(value),
        provider: "",
        aliases: [],
        searchTerms: (parts[3] ? (spec.setting ? parts[3].split(" ") : [parts[3]]) : [])
          // "capslock" is Caps Lock.
          .concat(spec.setting && /[^\w]/.test(rawLabel) ? [rawLabel.replace(/[^\w]+/g, "")] : []).concat(label !== rawLabel ? [rawLabel] : []),
        when: "",
        checked: "",
        disabled: "",
        order: 0
      })
    }
    var merged = MenuModel.swapProviderRows(root.items, root.itemOrder, menuId, providerRows)
    root.items = merged.items
    root.itemOrder = merged.itemOrder
    if (root.opened) root.rebuildDisplay()
  }

  function startNextProvider() {
    if (providerProc.running) return

    while (root.providerQueue.length > 0) {
      const id = root.providerQueue.shift()
      const entry = root.item(id)
      if (!entry || !entry.provider || root.providersLoaded[id]) continue

      root.startProviderForMenu(id)
      return
    }
  }

  // Entering a submenu is the one moment a volatile list is worth paying for
  // again: it may have been reshaped by the last pick from it. Search doesn't
  // invalidate, or every keystroke would restart the same enumeration.
  function invalidateVolatileProvider(id) {
    var entry = root.item(id)
    var spec = entry && entry.provider ? root.providers[entry.provider] : null
    if (spec && spec.volatile) root.providersLoaded[id] = false
  }

  function loadProviderForMenu(id) {
    var entry = root.item(id)
    if (!entry || !entry.provider || root.providersLoaded[id]) return

    // Native providers don't touch providerProc, so they never need to queue.
    if (entry.provider === "apps") {
      root.startProviderForMenu(id)
      return
    }

    if (providerProc.running) {
      if (root.providerQueue.indexOf(id) < 0) root.providerQueue = root.providerQueue.concat([id])
      return
    }

    root.startProviderForMenu(id)
  }

  function loadProvidersForSearch() {
    var active = root.item(root.activeMenu) ? root.activeMenu : "root"

    for (let i = 0; i < root.itemOrder.length; i++) {
      const entry = root.item(root.itemOrder[i])
      if (!entry || !entry.provider || root.providersLoaded[entry.id]) continue
      if (active !== "root" && entry.id !== active && !root.isDescendantOf(entry.id, active)) continue
      // A submenu its guard hides has no rows to search.
      if (!root.isVisible(entry)) continue

      root.loadProviderForMenu(entry.id)
    }
  }

  function depthFor(id) {
    return MenuModel.depthFor(root.items, id)
  }

  function pathFor(id) {
    return MenuModel.pathFor(root.items, id)
  }

  function parentPathFor(id) {
    return MenuModel.parentPathFor(root.items, id)
  }

  function isDescendantOf(id, ancestorId) {
    return MenuModel.isDescendantOf(root.items, id, ancestorId)
  }

  function childCount(id) {
    return MenuModel.childCount(root.items, root.itemOrder, id)
  }

  // Guarded items are hidden when their `when:` evaluates false. Static
  // submenus are also hidden when none of their descendants are visible;
  // provider-backed menus stay visible because their rows load on demand.
  function isVisible(entry) {
    return MenuModel.isVisible(root.items, root.itemOrder, root.whenResults, entry)
  }

  // Label with the ✓ marker baked in when `checked:` or `disabled:` evaluated
  // truthy.
  function labelFor(entry) {
    return MenuModel.labelFor(entry, root.checkedResults, root.disabledResults)
  }

  function searchableToken(value) {
    return MenuModel.searchableToken(value)
  }

  function leafIdFor(id) {
    return MenuModel.leafIdFor(id)
  }

  function nameSearchText(entry) {
    return MenuModel.nameSearchText(entry)
  }

  function termInSearchWords(term, text) {
    return MenuModel.termInSearchWords(term, text)
  }

  function descriptionTextMatches(query, text) {
    return MenuModel.descriptionTextMatches(query, text)
  }

  // Rows whose `disabled:` evaluated truthy stay listed but dimmed, and the
  // cursor steps over them.
  function isDisabled(entry) {
    return MenuModel.isDisabled(root.disabledResults, entry)
  }

  // A disabled row earns its place in the submenu it belongs to, where the
  // list around it is the point. Search is a list of what you can do, so it
  // leaves them out.
  function matchesQuery(entry, query, activeMenu) {
    return MenuModel.matchesQuery(root.items, entry, query, root.isVisible(entry) && !root.isDisabled(entry), activeMenu)
  }

  function searchScore(entry, query) {
    return MenuModel.searchScore(root.items, entry, query)
  }

  function displayRow(entry, detail, score, section) {
    return MenuModel.displayRow(root.items, root.itemOrder, root.checkedResults, root.disabledResults, entry, detail, score, section, root.switchResults)
  }

  function rowSelectable(index) {
    if (index < 0 || index >= displayModel.count) return false
    return !displayModel.get(index).disabled
  }

  // First selectable row at or past `from`, continuing in the direction of
  // travel and wrapping. -1 when every row is disabled, which leaves the menu
  // with no cursor at all rather than one parked on a row Enter won't run.
  function nextSelectable(from, direction) {
    var count = displayModel.count
    if (count === 0) return -1

    var step = direction < 0 ? -1 : 1
    var index = ((from % count) + count) % count
    for (let i = 0; i < count; i++) {
      if (root.rowSelectable(index)) return index
      index = (index + step + count) % count
    }

    return -1
  }

  // Park the cursor on a selectable row after the rows underneath it changed.
  // A menu with nothing selectable in it -- every app in it already installed
  // -- shows no cursor at all, and grows one the moment a row can take it.
  function settleCursor() {
    var target = root.nextSelectable(root.selectedIndex, 1)
    root.selectedIndex = target >= 0 ? target : 0
    root.cursorActive = target >= 0
  }

  function rebuildDmenuDisplay() {
    displayModel.clear()

    if (root.mode === "input") {
      root.displayRows = []
      return
    }

    var rows = []
    if (root.dmenuMultiple && root.dmenuOnChange.length === 0) {
      rows.push({
        itemId: "dmenu.apply", disabled: false, kind: "dmenu", icon: "", iconFont: "", switchState: "", experimental: false, opensSettings: false,
        appIcon: "", appId: "", label: Commons.I18n.t("common.apply"), target: "",
        detail: Commons.I18n.tn("menu.selectedCount", root.dmenuSelected.length).arg(Commons.I18n.formatNumber(root.dmenuSelected.length)), path: "", childCount: 0,
        action: "", provider: "", score: -1, section: ""
      })
    }
    var query = root.filterText.trim().toLowerCase()
    for (let i = 0; i < root.dmenuOptions.length; i++) {
      // An option is "<label>", "<glyph>\t<label>", or
      // "<glyph>\t<label>\t<subtext>". The glyph never comes back with the
      // selection; the subtext renders under the label, filters alongside it,
      // and returns with the selection as a stable key for same-named rows.
      const parts = String(root.dmenuOptions[i] || "").split("\t")
      const icon = parts.length > 1 ? parts.shift() : ""
      const label = parts.shift() || ""
      const detail = parts.join("\t")
      if (query && label.toLowerCase().indexOf(query) < 0
          && detail.toLowerCase().indexOf(query) < 0) continue
      rows.push({
        itemId: "dmenu." + i,
        disabled: false,
        kind: "dmenu",
        icon: root.dmenuMultiple ? (root.dmenuSelected.indexOf(MenuModel.dmenuValue(root.dmenuOptions[i])) !== -1 ? "✓" : "○") : icon,
        iconFont: "",
        switchState: "",
        experimental: false,
        opensSettings: false,
        appIcon: "",
        appId: "",
        label: label,
        target: "",
        detail: detail,
        path: "",
        childCount: 0,
        action: "",
        provider: "",
        score: i,
        section: ""
      })
    }

    root.displayRows = rows
    if (rows.length > 0) displayModel.append(rows)

    if (displayModel.count === 0) selectedIndex = 0
    else if (selectedIndex >= displayModel.count) selectedIndex = displayModel.count - 1
    else if (selectedIndex < 0) selectedIndex = 0

    Qt.callLater(function() {
      if (displayModel.count > 0) root.revealCursor()
    })
  }

  function updateDmenuChecks() {
    for (let i = 0; i < displayModel.count; i++) {
      const row = displayModel.get(i)
      if (row.itemId === "dmenu.apply") {
        displayModel.setProperty(i, "detail", Commons.I18n.tn("menu.selectedCount", root.dmenuSelected.length).arg(Commons.I18n.formatNumber(root.dmenuSelected.length)))
      } else if (row.kind === "dmenu") {
        const value = MenuModel.dmenuValue(root.dmenuOptions[Number(row.itemId.substring(6))])
        displayModel.setProperty(i, "icon", root.dmenuSelected.indexOf(value) !== -1 ? "✓" : "○")
      }
    }
  }

  function menuEntries(parentId) {
    // A stand-in appears in place of its row, never beside it.
    var altVariants = MenuModel.altVariantIds(root.items, root.itemOrder)
    var children = []
    for (let i = 0; i < root.itemOrder.length; i++) {
      const child = root.item(root.itemOrder[i])
      if (!child || child.parent !== parentId || altVariants[child.id] || child.searchOnly) continue
      if (root.isVisible(child)) children.push(child)
    }
    return children
  }

  function rebuildDisplay() {
    if (root.dmenuActive) {
      root.rebuildDmenuDisplay()
      return
    }

    displayModel.clear()

    if (!root.rowsLoaded) return

    var active = root.item(root.activeMenu) ? root.activeMenu : "root"
    root.activeMenu = active
    var rows = []
    var query = root.filterText.trim()

    if (query) {
      const currentRows = []
      const drilldownRows = []

      for (let i = 0; i < root.itemOrder.length; i++) {
        const entry = root.item(root.itemOrder[i])
        if (!entry || entry.id === "root") continue
        if (!root.isDescendantOf(entry.id, active)) continue
        if (!root.matchesQuery(entry, query, active)) continue

        const detail = root.parentPathFor(entry.id)
        const row = root.displayRow(entry, detail, root.searchScore(entry, query))
        if (entry.parent === active) currentRows.push(row)
        else drilldownRows.push(row)
      }

      const searchSort = function(a, b) {
        if (a.score !== b.score) return a.score - b.score
        return a.path.localeCompare(b.path)
      }

      currentRows.sort(searchSort)
      drilldownRows.sort(searchSort)
      if (currentRows.length > 0 && drilldownRows.length > 0) {
        for (let d = 0; d < drilldownRows.length; d++) drilldownRows[d].section = "drilldown"
      }
      rows = currentRows.concat(drilldownRows)
    } else {
      const children = active === "root" ? root.homeEntries : root.menuEntries(active)
      for (let j = 0; j < children.length; j++) {
        const child = children[j]
        rows.push(root.displayRow(child, child.description, child.order))
      }

      // DesktopEntries can reorder its values when an application starts.
      // Keep the Apps menu alphabetical independently of provider refreshes.
      if (active === "apps") {
        rows.sort(function(a, b) {
          var aLabel = String(a.label || "").toLowerCase()
          var bLabel = String(b.label || "").toLowerCase()
          if (aLabel < bLabel) return -1
          if (aLabel > bLabel) return 1
          var aId = String(a.itemId || "")
          var bId = String(b.itemId || "")
          if (aId < bId) return -1
          if (aId > bId) return 1
          return 0
        })
      }
    }

    root.displayRows = rows
    if (rows.length > 0) displayModel.append(rows)

    root.settleCursor()

    Qt.callLater(function() {
      if (displayModel.count > 0) root.revealCursor()
    })
  }

  // Contain alone parks the cursor row flush with the viewport edge, hiding
  // the neighbor entirely and losing the fold affordance. Keep the next
  // hidden row peeking past the cursor in the direction of travel.
  function revealCursor() {
    if (displayModel.count === 0) return
    resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)

    var item = resultList.itemAtIndex(root.selectedIndex)
    if (!item) return

    var reach = root.rowPeek + root.rowSpacing
    if (root.selectedIndex < displayModel.count - 1) {
      const maxY = Math.max(resultList.originY, resultList.originY + resultList.contentHeight - resultList.height)
      const overhang = item.y + item.height + reach - (resultList.contentY + resultList.height)
      if (overhang > 0) resultList.contentY = Math.min(resultList.contentY + overhang, maxY)
    }
    if (root.selectedIndex > 0) {
      const underhang = resultList.contentY - (item.y - reach)
      if (underhang > 0) resultList.contentY = Math.max(resultList.contentY - underhang, resultList.originY)
    }
  }

  function select(delta) {
    if (displayModel.count === 0) return

    root.disarmPointer()
    var from = cursorActive ? selectedIndex + delta : (delta < 0 ? displayModel.count - 1 : 0)
    var target = root.nextSelectable(from, delta)
    if (target < 0) return

    cursorActive = true
    selectedIndex = target
    revealCursor()
  }

  function setFilter(nextFilter) {
    panel.freezeCardTop()
    root.filterText = nextFilter
    root.selectedIndex = 0
    root.cursorActive = root.mode !== "input"
    root.disarmPointer()
    if (!root.dmenuActive && root.filterText.trim()) root.loadProvidersForSearch()
    root.rebuildDisplay()
  }

  function setActiveMenu(id, pushHistory, fromPointer) {
    panel.freezeCardTop()
    if (!root.item(id)) id = "root"
    if (pushHistory && id !== root.activeMenu) root.navStack = root.navStack.concat([root.activeMenu])
    root.activeMenu = id
    root.filterText = ""
    root.selectedIndex = 0
    root.cursorActive = true
    if (fromPointer) pointerGate.allowInitialSample()
    else root.disarmPointer()
    // Fade only on navigation. Typing and late provider replies update in place.
    resultList.changingPage = true
    root.rebuildDisplay()
    resultList.forceLayout()
    resultList.changingPage = false
    // A pointer that jumps onto a row and clicks in one event gets no hover on
    // the new row under it, so select that row from the click's own point.
    if (fromPointer && fromPointer.x !== undefined) root.selectUnderPointer(fromPointer)
    root.invalidateVolatileProvider(id)
    root.loadProviderForMenu(id)
  }

  function goBack() {
    if (root.activeMenu === "root") return false

    if (root.navStack.length > 0) {
      const previous = root.navStack[root.navStack.length - 1]
      root.navStack = root.navStack.slice(0, root.navStack.length - 1)
      root.setActiveMenu(previous, false)
      return true
    }

    var active = root.item(root.activeMenu)
    root.setActiveMenu((active && active.parent) ? active.parent : "root", false)
    return true
  }

  function activateIndex(index, fromPointer) {
    if (root.confirmOpen) return
    if (root.dmenuActive) {
      if (root.mode === "input") {
        root.applyDmenuSelection(root.filterText)
        return
      }
      if (index < 0 || index >= displayModel.count) return
      const picked = displayModel.get(index)
      if (root.mode === "keybindings") {
        const kbEntry = root.keybindingsEntries[Number(picked.itemId.substring(6))]
        applySerial = requestSerial
        opened = false
        filterText = ""
        if (kbEntry && kbEntry.dispatcher)
          Util.execArgv(["reynard-menu-keybindings", "--dispatch", kbEntry.dispatcher, kbEntry.arg])
        return
      }
      if (root.dmenuMultiple) {
        if (picked.itemId === "dmenu.apply") {
          root.applyDmenuSelection(JSON.stringify(MenuModel.dmenuSelections(root.dmenuOptions, root.dmenuSelected)))
        } else {
          const value = MenuModel.dmenuValue(root.dmenuOptions[Number(picked.itemId.substring(6))])
          const selected = MenuModel.toggleDmenuSelection(selectionProc.requestedSelection(), value)
          if (root.dmenuOnChange.length > 0) {
            selectionProc.enqueue(selected)
          } else {
            root.dmenuSelected = selected
            root.updateDmenuChecks()
          }
        }
      } else {
        root.applyDmenuSelection(picked.detail ? picked.label + "\t" + picked.detail : picked.label)
      }
      return
    }

    if (!root.rowSelectable(index)) return

    var row = displayModel.get(index)
    if (row.kind === "menu" || row.kind === "link") {
      root.setActiveMenu(row.target || row.itemId, true, fromPointer)
    } else if (row.kind === "app") {
      const appId = row.appId
      const label = row.label
      applySerial = requestSerial
      opened = false
      filterText = ""
      if (root.appLibrary) root.appLibrary.launch(appId, label)
    } else {
      const variant = root.heldVariantFor(row.itemId)
      const id = variant ? variant.id : row.itemId
      const action = variant ? variant.action : row.action
      const entry = root.item(id)
      if (entry && entry.confirm) root.requestConfirm(entry)
      else root.applySelected(id, action)
    }
  }

  // The stand-in for a row under the modifier held now: Alt first, then Ctrl.
  function heldVariantFor(id) {
    var entry = root.item(id)
    if (root.heldModifiers & Qt.AltModifier) {
      const alt = MenuModel.altVariant(root.items, root.whenResults, root.disabledResults, entry, "alt")
      if (alt) return alt
    }
    if (root.heldModifiers & Qt.ControlModifier)
      return MenuModel.altVariant(root.items, root.whenResults, root.disabledResults, entry, "ctrl")
    return null
  }

  // Cancel is what Enter picks, so a second press can't run the action.
  function requestConfirm(entry) {
    root.confirmTarget = { id: entry.id, action: entry.action, message: entry.confirm.message, button: entry.confirm.button }
    confirmDialog.selectedIndex = 0
    root.confirmOpen = true
  }

  function requestDeleteSelected() {
    if (!root.cursorActive || root.selectedIndex < 0 || root.selectedIndex >= displayModel.count) return
    var row = displayModel.get(root.selectedIndex)
    if (!row || row.kind !== "app") return
    root.confirmTarget = { appId: row.appId, label: row.label }
    confirmDialog.selectedIndex = 1
    root.confirmOpen = true
  }

  function cancelConfirm() {
    root.confirmOpen = false
    root.confirmTarget = null
    confirmDialog.selectedIndex = 1
    root.disarmPointer()
    Qt.callLater(function() { filterInput.forceActiveFocus() })
  }

  function acceptConfirm() {
    var target = root.confirmTarget
    root.confirmOpen = false
    root.confirmTarget = null
    if (!target) return
    if (target.action) {
      root.applySelected(target.id, target.action)
      return
    }
    // The menu stays open: the app drops out of the list once it is gone, and
    // only an uninstall that needs a terminal closes it.
    confirmDialog.selectedIndex = 1
    root.disarmPointer()
    Qt.callLater(function() { filterInput.forceActiveFocus() })
    if (root.appLibrary) root.appLibrary.remove(target.appId, target.label)
  }

  function applyDmenuSelection(value) {
    applySerial = requestSerial
    opened = false
    filterText = ""
    root.finishRequest(value)
  }

  function applySelected(id, action) {
    if (!id) { cancel(); return }

    applySerial = requestSerial
    opened = false
    filterText = ""
    root.runAction(action)
  }

  function cancel() {
    if (root.dmenuActive) root.finishRequest(null)
    opened = false
    filterText = ""
  }

  function openExistingMenu(initialMenu) {
    requestSerial += 1
    mode = "menu"
    requestActive = false
    selectionFile = ""
    doneFile = ""
    activeMenu = root.item(initialMenu) ? initialMenu : "root"
    navStack = []
    filterText = ""
    selectedIndex = 0
    cursorActive = true
    root.disarmPointer()
    root.evaluateGuards()
    opened = true
    rebuildDisplay()
    invalidateVolatileProvider(activeMenu)
    loadProviderForMenu(activeMenu)
    // The shell may start before first-install packages have finished placing
    // their icons. Refresh here even when the desktop entry list did not change.
    if (root.appLibrary) root.appLibrary.refreshIcons()

    Qt.callLater(function() { filterInput.forceActiveFocus() })
  }

  function openDmenu(payload) {
    requestSerial += 1
    mode = payload.mode === "input" ? "input" : "select"
    dmenuPrompt = String(payload.prompt || (mode === "input" ? Commons.I18n.t("menu.inputPrompt") : Commons.I18n.t("menu.selectPrompt")))
    dmenuNote = mode === "input" ? String(payload.note || "") : ""
    dmenuOptions = Array.isArray(payload.options) ? payload.options : []
    dmenuMultiple = mode === "select" && payload.multiple === true
    dmenuOnChange = dmenuMultiple && Array.isArray(payload.onChange)
      && payload.onChange.every(function(arg) { return typeof arg === "string" }) ? payload.onChange : []
    dmenuChangeKey = String(payload.changeKey || JSON.stringify(dmenuOnChange))
    dmenuSelected = MenuModel.dmenuSelections(dmenuOptions, Array.isArray(payload.selected) ? payload.selected : [], dmenuOnChange.length > 0)
    dmenuSaved = dmenuSelected
    if (dmenuOnChange.length > 0)
      dmenuSelected = MenuModel.dmenuSelections(dmenuOptions, selectionProc.requestedSelection(), true)
    selectionFile = String(payload.selectionFile || "")
    doneFile = String(payload.doneFile || "")
    requestActive = !!doneFile
    dmenuWidth = Math.max(1, Number(payload.width || 300))
    dmenuMaxHeight = Math.max(0, Number(payload.maxHeight || 0))
    activeMenu = "root"
    navStack = []
    filterText = mode === "input" ? String(payload.value || "") : ""
    selectedIndex = 0
    cursorActive = mode !== "input"
    root.disarmPointer()
    opened = true
    rebuildDisplay()

    Qt.callLater(function() { filterInput.forceActiveFocus() })
  }

  function keybindingsTitle() {
    var entry = root.item("learn.keybindings")
    return (entry && entry.label) ? entry.label : "Keybindings"
  }

  function refreshKeybindings() {
    if (keybindingsProc.running) {
      root.keybindingsRefreshPending = true
      return
    }
    root.keybindingsRefreshPending = false
    keybindingsProc.collected = ""
    keybindingsProc.command = ["reynard-menu-keybindings", "--records"]
    keybindingsProc.running = true
  }

  function openKeybindings() {
    requestSerial += 1
    mode = "keybindings"
    dmenuPrompt = root.keybindingsTitle()
    dmenuOptions = root.keybindingsOptions
    dmenuMultiple = false
    dmenuOnChange = []
    dmenuChangeKey = ""
    dmenuSelected = []
    dmenuSaved = []
    selectionFile = ""
    doneFile = ""
    requestActive = false
    dmenuWidth = 800
    dmenuMaxHeight = 500
    activeMenu = "root"
    navStack = []
    filterText = ""
    selectedIndex = 0
    cursorActive = true
    panel.cardTop = -1
    root.disarmPointer()
    opened = true
    rebuildDisplay()
    keybindingsPreloadTimer.stop()
    root.refreshKeybindings()

    Qt.callLater(function() { filterInput.forceActiveFocus() })
  }
  ListModel { id: displayModel }

  // ----------------------------------------------------------- route surface
  //
  // The menu is opened through the standard plugin lifecycle:
  // `reynard-shell shell summon reynard.menu '{"menu":"system"}'`.
  // Callers may pass a real id (`system`, `setup.power`) or an alias declared
  // in JSONC (`power`, `reminder-set`). Unknown strings fall through to the
  // id-as-route behavior so misspellings still attempt to open the literal id.
  function resolveRoute(input) {
    return MenuModel.resolveRoute(root.items, root.itemOrder, input)
  }

  function openRoute(initialMenu) {
    var id = root.resolveRoute(initialMenu)
    var entry = root.items[id]
    // If the resolved id is an action (i.e. the user invoked an alias for
    // a leaf, e.g. `reynard menu summon screenrecord-stop`), run it directly
    // instead of opening an action with no children.
    if (entry && entry.kind === "action" && entry.action) {
      if (entry.confirm) {
        root.openExistingMenu(entry.parent)
        root.requestConfirm(entry)
        return "ok"
      }
      root.cancel()
      root.runAction(entry.action)
      return "ok"
    }
    // If it's a link (a redirect to another menu), follow the link.
    if (entry && entry.kind === "link" && entry.target) id = entry.target
    root.pendingInitialMenu = id
    root.openExistingMenu(id)
    return "ok"
  }

  function disarmPointer() {
    pointerGate.reset()
  }

  function selectUnderPointer(point) {
    var at = resultList.contentItem.mapFromItem(null, point.x, point.y)
    var index = resultList.indexAt(at.x, at.y)
    var item = resultList.itemAtIndex(index)
    if (item) root.selectFromPointer(index, item, item.mapFromItem(null, point.x, point.y))
  }

  function selectFromPointer(index, item, mouse) {
    if (!pointerGate.moved(item, mouse)) return
    if (!root.rowSelectable(index)) return
    root.cursorActive = true
    root.selectedIndex = index
  }

  Process {
    id: providerProc
    property string menuId: ""
    property string providerKey: ""
    property string collected: ""
    property int revision: 0
    stdout: SplitParser {
      onRead: function(data) { providerProc.collected += data + "\n" }
    }
    onExited: {
      if (providerProc.revision === root.providerRevision) {
        root.mergeProviderRows(providerProc.collected, providerProc.menuId, providerProc.providerKey)
        if (root.filterText.trim()) root.loadProvidersForSearch()
      }
      root.startNextProvider()
    }
  }

  Process {
    id: selectionProc
    property int serial: 0
    property string changeKey: ""
    property var selected: []
    property var queue: []
    property string collected: ""

    function requestedSelection() {
      for (let i = queue.length - 1; i >= 0; i--) {
        if (queue[i].key === root.dmenuChangeKey) return queue[i].selected
      }
      if (running && changeKey === root.dmenuChangeKey) return selected
      return root.dmenuSelected
    }

    function enqueue(values) {
      var selected = MenuModel.dmenuSelections(root.dmenuOptions, values, true)
      queue = queue.concat([{
        serial: root.requestSerial, key: root.dmenuChangeKey, selected: selected,
        command: root.dmenuOnChange.concat([JSON.stringify(selected)])
      }])
      if (!running) startNext()
    }

    function startNext() {
      if (queue.length === 0) return
      var change = queue[0]
      queue = queue.slice(1)
      serial = change.serial
      changeKey = change.key
      selected = change.selected
      collected = ""
      command = change.command
      running = true
    }

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: selectionProc.collected = text
    }
    onExited: function(exitCode) {
      if (changeKey === root.dmenuChangeKey && root.dmenuActive && root.dmenuOnChange.length > 0) {
        if (exitCode === 0) {
          let applied = selected
          if (collected.trim()) {
            try { applied = JSON.parse(collected) } catch (error) { applied = root.dmenuSelected }
          }
          if (Array.isArray(applied))
            root.dmenuSelected = MenuModel.dmenuSelections(root.dmenuOptions, applied, true)
          root.dmenuSaved = root.dmenuSelected
        } else {
          root.dmenuSelected = root.dmenuSaved
        }
        root.updateDmenuChecks()
      }
      startNext()
    }
  }

  Process {
    id: resultProc
    onExited: {
      if (root.applySerial === root.requestSerial)
        root.opened = false
    }
  }

  // Keep keybinding records warm in memory so SUPER+K opens on the first frame
  // with no subprocess in the open path. Preloaded once after startup settles
  // and refreshed on Hyprland config/layout changes.
  Process {
    id: keybindingsProc
    property string collected: ""
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: keybindingsProc.collected = text
    }
    onExited: function(exitCode, exitStatus) {
      if (exitCode === 0 && exitStatus === 0 && keybindingsProc.collected.length > 0) {
        const firstLoad = !root.keybindingsLoaded
        if (keybindingsProc.collected !== root.keybindingsRaw) {
          const parsed = MenuModel.parseKeybindingsRecords(keybindingsProc.collected)
          root.keybindingsRaw = keybindingsProc.collected
          root.keybindingsEntries = parsed.entries
          root.keybindingsOptions = parsed.options
          root.keybindingsLoaded = true
          if (root.opened && root.mode === "keybindings") {
            if (firstLoad) panel.cardTop = -1
            root.dmenuOptions = root.keybindingsOptions
            root.rebuildDisplay()
          }
        } else if (firstLoad) {
          root.keybindingsLoaded = true
        }
      }
      if (root.keybindingsRefreshPending) Qt.callLater(function() { root.refreshKeybindings() })
    }
  }

  Timer {
    id: keybindingsPreloadTimer
    interval: 1000
    repeat: false
    running: true
    onTriggered: root.refreshKeybindings()
  }

  Timer {
    id: keybindingsRefreshTimer
    interval: 250
    repeat: false
    onTriggered: root.refreshKeybindings()
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event || !event.name) return
      var name = String(event.name)
      if (name === "configreloaded" || name.indexOf("activelayout") !== -1)
        keybindingsRefreshTimer.restart()
    }
  }

  PointerMoveGate {
    id: pointerGate
    referenceItem: card
  }

  Connections {
    target: root.appLibrary
    function onAppsChanged() {
      if (root.providersLoaded["apps"]) root.mergeAppRows()
    }
  }

  // The JSONC sources are watched so live edits to the default file (or the
  // user extension at ~/.config/reynard/extensions/reynard-menu.jsonc) take
  // effect without restarting the shell.
  FileView {
    id: defaultMenuFile
    path: root.defaultMenuPath
    watchChanges: true
    printErrors: false
    onLoaded: { root.defaultMenuItems = MenuModel.keepMenuRows(root.defaultMenuItems, text(), true); root.defaultMenuSettled = true; root.rebuildItemsFromSources() }
    // A user file that loaded first held its evaluation for this one.
    onLoadFailed: { root.defaultMenuSettled = true; if (root.userMenuSettled) root.evaluateGuards() }
    onFileChanged: reload()
  }

  FileView {
    id: userMenuFile
    path: root.userMenuPath
    watchChanges: true
    printErrors: false
    onLoaded: { root.userMenuItems = MenuModel.keepMenuRows(root.userMenuItems, text(), false); root.userMenuSettled = true; root.rebuildItemsFromSources() }
    onLoadFailed: { root.userMenuItems = []; root.userMenuSettled = true; root.rebuildItemsFromSources() }
    onFileChanged: reload()
  }

  // ---------------------------------------------------------------- guards
  //
  // `when:` (visibility), `checked:` (✓ marker), `disabled:` (dimmed) and
  // `switch:` (the on/off box) are bash expressions the
  // shell wasn't allowed to evaluate before the perf rewrite. Now the shell
  // batches them into one bash subprocess per (re)load so the open path
  // never has to wait on them.

  property var whenResults: ({})       // id → true|false (allow visibility)
  property var checkedResults: ({})    // id → true|false (show ✓)
  property var disabledResults: ({})   // id → true|false (dim, skip cursor)
  property var switchResults: ({})     // id → true|false (the on/off box)
  property bool guardsPending: false

  function evaluateGuards() {
    // Process ignores a command change while it is running, and `collected`
    // belongs to the run in flight, so a second evaluation cannot overwrite
    // the first: it would throw away the lines already read and never start.
    // The surviving tail then lands as the whole answer, and every id lost
    // with it goes back to showing, since a `when:` only hides on an explicit
    // false. Wait for the run in flight and evaluate once it lands instead.
    if (guardProc.running) {
      root.guardsPending = true
      return
    }
    root.guardsPending = false

    var script = MenuModel.guardScript(root.items)
    if (!script) {
      root.whenResults = ({})
      root.checkedResults = ({})
      root.disabledResults = ({})
      root.switchResults = ({})
      return
    }
    guardProc.collected = ""
    guardProc.command = ["bash", "-lc", root.ownPath + script]
    guardProc.running = true
  }

  Process {
    id: guardProc
    property string collected: ""
    stdout: SplitParser {
      onRead: function(data) { guardProc.collected += data + "\n" }
    }
    onExited: function(exitCode, exitStatus) {
      // A batch that was killed rather than finished has only told us about
      // the rows it reached, and a row whose `when:` went unanswered shows.
      // Keep the last complete set rather than let a half-read one through.
      // A signal leaves the exit code at 0, so the status is what tells us.
      if (exitCode !== 0 || exitStatus !== 0) {
        if (root.guardsPending) Qt.callLater(function() { root.evaluateGuards() })
        return
      }

      var nextWhen = ({})
      var nextChecked = ({})
      var nextDisabled = ({})
      var nextSwitch = ({})
      var lines = guardProc.collected.split("\n")
      for (let i = 0; i < lines.length; i++) {
        const line = lines[i].trim()
        if (!line) continue
        const colon = line.lastIndexOf(":")
        if (colon < 0) continue
        const value = line.substring(colon + 1) === "1"
        const rest = line.substring(0, colon)
        const tagAt = rest.lastIndexOf(":")
        if (tagAt < 0) continue
        let id = rest.substring(0, tagAt)
        const tag = rest.substring(tagAt + 1)
        if (tag === "w") nextWhen[id] = value
        else if (tag === "c") nextChecked[id] = value
        else if (tag === "d") nextDisabled[id] = value
        else if (tag === "s") nextSwitch[id] = value
      }
      root.whenResults = nextWhen
      root.checkedResults = nextChecked
      root.disabledResults = nextDisabled
      root.switchResults = nextSwitch
      if (root.opened) root.rebuildDisplay()
      // Run the evaluation that had to stand aside. Deferred by a turn so the
      // process is settled before its command is set again.
      if (root.guardsPending) Qt.callLater(function() { root.evaluateGuards() })
    }
  }
  OverlayWindow {
    id: panel
    shown: root.opened && root.rowsLoaded
    WlrLayershell.namespace: "reynard-menu"

    // The card opens centered, as tall as its rows need. The first search
    // keystroke or submenu move freezes its top edge, so the search line stays
    // where it is while the card glides to the height of what it now holds.
    // Closing or changing screens unfreezes it.
    property int cardTop: -1
    readonly property int centeredTop: Math.max(Style.gapsOut, Math.round((height - root.cardHeight) / 2))
    readonly property int effectiveCardTop: cardTop >= 0 ? cardTop : centeredTop
    function freezeCardTop() {
      if (root.mode === "keybindings" && !root.keybindingsLoaded) return
      card.previousHeight = card.height
      if (shown && cardTop < 0) cardTop = effectiveCardTop
    }
    onShownChanged: if (!shown) cardTop = -1
    onTargetScreenChanged: { cardTop = -1 }

    // The bar's menu button on this output, if its `attached` setting holds the
    // menu against it. The card then keeps to the bar's edge as it changes size.
    readonly property var bar: root.shell && root.shell.bar ? root.shell.bar : null
    readonly property var button: {
      if (!targetScreen || root.dmenuActive || !bar || bar.barHidden || typeof bar.moduleWidgets !== "function") return null
      return bar.moduleWidgets("reynard.menu").find(function(widget) {
        var window = widget.QsWindow.window
        return widget.visible && widget.setting("attached", false) === true
          && window && window.screen && window.screen.name === targetScreen.name
      }) || null
    }
    readonly property int barThickness: button ? bar.barSizeFor(targetScreen.name) : 0
    readonly property int roomAcross: width - Style.gapsOut * 2 - (button && button.vertical ? barThickness : 0)
    readonly property int room: height - Style.gapsOut * 2 - (button && !button.vertical ? barThickness : 0)

    // Lined up with the button's near end, or its far end past the middle.
    function besideButton(start, size, cardSize, screenSize) {
      var at = start + size / 2 > screenSize / 2 ? start + size - cardSize : start
      return Math.round(Util.clamp(at, Style.gapsOut, screenSize - cardSize - Style.gapsOut))
    }
    function besideBar(edge, cardSize, screenSize) {
      var inset = barThickness + Style.gapsOut
      return bar.position === edge ? inset : screenSize - inset - cardSize
    }
    readonly property point cardPosition: {
      if (!button) return Qt.point(Math.round((width - card.width) / 2), effectiveCardTop)
      var at = button.mapToItem(null, 0, 0)
      return button.vertical
        ? Qt.point(besideBar("left", card.width, width), besideButton(at.y, button.height, card.height, height))
        : Qt.point(besideButton(at.x, button.width, card.width, width), besideBar("top", card.height, height))
    }

    Rectangle {
      anchors.fill: parent
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.cancel()
    }

    BorderSurface {
      id: card
      scale: panel.entranceScale
      // Hold the height through a provider's provisional rows. Font, for
      // instance, would shrink to Manage Fonts and immediately grow again.
      property real previousHeight: 0
      readonly property bool loadingPage: panel.cardTop >= 0 && !root.dmenuActive && !root.filterText
        && ((providerProc.running && providerProc.menuId === root.activeMenu) || root.providerQueue.includes(root.activeMenu))
      readonly property real targetHeight: Math.min(loadingPage ? previousHeight : root.cardHeight, panel.button ? panel.room : panel.height - Style.gapsOut - panel.effectiveCardTop)
      // One animation for both edges, retargeted from the size on screen.
      property size drawnSize: Qt.size(root.cardWidth, targetHeight)
      width: drawnSize.width
      height: drawnSize.height
      Behavior on drawnSize {
        enabled: panel.cardTop >= 0
        PropertyAnimation {
          duration: Style.duration(root.dmenuActive ? Style.openDuration : Style.resizeDuration)
          easing.type: root.dmenuActive ? Easing.OutCubic : Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }
      radius: root.cornerRadius
      x: panel.cardPosition.x
      y: panel.cardPosition.y
      color: root.background
      borderSpec: root.borderSpec
      padding: root.contentMargin

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.BackButton
        onClicked: function(mouse) {
          if (!root.confirmOpen && (mouse.button === Qt.RightButton || mouse.button === Qt.BackButton)) {
            root.goBack()
          }
        }
      }

      Item {
        id: keyCatcher
        anchors.fill: parent
        z: confirmDialog.visible ? 20 : 0

        // Focus is on filterInput, which forwards every key here first.
        Keys.onReleased: function(event) {
          root.heldModifiers = event.modifiers
            & ~(event.key === Qt.Key_Alt ? Qt.AltModifier : 0)
            & ~(event.key === Qt.Key_Control ? Qt.ControlModifier : 0)
        }

        Keys.onPressed: function(event) {
          root.heldModifiers = event.modifiers
            | (event.key === Qt.Key_Alt ? Qt.AltModifier : 0)
            | (event.key === Qt.Key_Control ? Qt.ControlModifier : 0)

          if (root.confirmOpen) {
            // Swallow the rest too, or it would type into the search line behind the dialog.
            confirmDialog.handleKey(event)
            event.accepted = true
            return
          }

          // A text box: every other key is the input's own.
          if (root.mode === "input") {
            if (event.key === Qt.Key_Escape) {
              root.cancel()
              event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              root.applyDmenuSelection(root.filterText)
              event.accepted = true
            }
            return
          }

          if (event.key === Qt.Key_Delete) {
            root.requestDeleteSelected()
            event.accepted = true
          } else if (event.key === Qt.Key_Escape) {
            if (root.filterText) root.setFilter("")
            else root.cancel()
            event.accepted = true
          } else if (Util.editsFilter(event, root.filterText)) {
            root.setFilter(Util.editedFilter(event, root.filterText))
            event.accepted = true
          } else if ((event.key === Qt.Key_Backspace || Util.readingKey(event) === Qt.Key_Left) && !root.filterText) {
            root.goBack()
            event.accepted = true
          } else if (event.key === Qt.Key_Up) {
            root.select(-1)
            event.accepted = true
          } else if (event.key === Qt.Key_Down) {
            root.select(1)
            event.accepted = true
          } else if (event.key === Qt.Key_PageUp) {
            root.select(-6)
            event.accepted = true
          } else if (event.key === Qt.Key_PageDown) {
            root.select(6)
            event.accepted = true
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || Util.readingKey(event) === Qt.Key_Right) {
            if (root.dmenuActive) {
              if (displayModel.count > 0) root.activateIndex(root.cursorActive ? root.selectedIndex : 0)
            } else if (root.cursorActive) root.activateIndex(root.selectedIndex)
            else root.settleCursor()
            event.accepted = true
          }
        }

        ConfirmDialog {
          id: confirmDialog

          anchors.fill: parent
          opened: root.confirmOpen
          z: 10
          message: (root.confirmTarget && root.confirmTarget.message)
            || Commons.I18n.t("common.uninstallConfirm").arg((root.confirmTarget && root.confirmTarget.label) || "")
          confirmText: root.confirmTarget && root.confirmTarget.action
            ? (root.confirmTarget.button || Commons.I18n.t("common.confirm")) : Commons.I18n.t("common.uninstall")
          background: root.background
          foreground: root.foreground
          scrim: root.scrim
          selectedBackground: root.selectedBackground
          selectedText: root.selectedText
          fontFamily: root.fontFamily
          cornerRadius: root.cornerRadius
          onCanceled: root.cancelConfirm()
          onConfirmed: root.acceptConfirm()
        }
      }

      Column {
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset
        spacing: root.contentSpacing

        Rectangle {
          width: parent.width
          height: root.headerHeight
          radius: root.cornerRadius
          color: "transparent"

          PanelActionButton {
            id: backButton
            visible: root.activeMenu !== "root"
            enabled: !root.confirmOpen
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            iconText: "←"
            tooltipText: Commons.I18n.t("common.back")
            foreground: Util.alpha(root.foreground, 0.55)
            hoverColor: root.selectedText
            fontFamily: root.fontFamily
            fontSize: Style.font.heading
            onClicked: root.goBack()
          }

          Text {
            id: searchIcon
            readonly property bool atHome: root.activeMenu === "root" && !root.dmenuActive
            textFormat: Text.PlainText
            visible: atHome
            anchors.left: parent.left
            anchors.leftMargin: Style.spacing.sm
            anchors.verticalCenter: parent.verticalCenter
            text: "\u{F0349}"
            color: root.foreground
            opacity: 0.58
            font.family: root.fontFamily
            font.pixelSize: Style.font.heading
          }

          FilterInput {
            id: filterInput
            anchors.left: backButton.visible ? backButton.right : searchIcon.atHome ? searchIcon.right : parent.left
            anchors.leftMargin: backButton.visible || searchIcon.atHome ? Style.spacing.sm : 0
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            keyHandler: keyCatcher
            editable: root.mode === "input"
            // Input-method commits bypass key handling, so the dialog has to refuse them here.
            readOnly: root.confirmOpen
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.heading
            onTextChanged: if (text !== root.filterText) root.setFilter(text)
          }

          Text {
            textFormat: Text.PlainText
            anchors.fill: filterInput
            verticalAlignment: Text.AlignVCenter
            visible: !root.filterText && !filterInput.preeditText
            text: {
              if (root.dmenuActive) return root.dmenuPrompt
              var menu = searchIcon.atHome ? null : root.item(root.activeMenu)
              return menu ? menu.title || menu.label : ""
            }
            color: root.foreground
            opacity: 0.58
            font.family: root.fontFamily
            font.pixelSize: Style.font.heading
            elide: Text.ElideRight
          }

        }

        Text {
          id: inputNote
          textFormat: Text.PlainText
          visible: root.mode === "input" && text !== ""
          width: parent.width
          text: root.dmenuNote
          color: root.foreground
          opacity: 0.58
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.Wrap
        }

        // Lay out the rows once at their destination size. Only the clip
        // follows the moving card, so labels don't reflow as it widens.
        Item {
          width: parent.width
          height: Math.min(root.visibleRowsHeight, card.height - card.contentTopInset - card.contentBottomInset - y)
          clip: true

          ListView {
            id: resultList
            anchors.left: parent.left
            width: root.cardWidth - card.contentLeftInset - card.contentRightInset
            height: root.visibleRowsHeight
            model: displayModel
            clip: true
            spacing: root.rowSpacing
            boundsBehavior: Flickable.StopAtBounds

            property bool changingPage: false
            // A transition with no length ends while Qt is still walking the rows
            // it removes, and it leaves every other one on screen.
            readonly property bool fadesRows: changingPage && Style.duration(Style.resizeDuration) >= 2
            remove: Transition {
              enabled: resultList.fadesRows
              NumberAnimation { property: "reveal"; to: 0; duration: Style.duration(Style.resizeDuration / 2); easing.type: Easing.OutCubic }
            }
            add: Transition {
              enabled: resultList.fadesRows
              NumberAnimation { property: "reveal"; from: 0; to: 1; duration: Style.duration(Style.resizeDuration); easing.type: Easing.OutCubic }
            }

            WheelHandler {
              acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
              target: null
              onWheel: function(event) { Util.wheelScroll(resultList, event, root.rowHeightForDetail("") * 3) }
            }

            section.property: "section"
            section.criteria: ViewSection.FullString
            section.delegate: Item {
              required property string section

              width: ListView.view.width
              height: section === "drilldown" ? root.dividerHeight : 0
              visible: section === "drilldown"

              Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(4)
                anchors.right: parent.right
                anchors.rightMargin: Style.space(4)
                anchors.verticalCenter: parent.verticalCenter
                height: Style.spacing.hairline
                color: Util.alpha(root.foreground, 0.2)
              }
            }

            delegate: BorderSurface {
              id: row
              required property int index
              required property string itemId
              required property string kind
              required property string icon
              required property string iconFont
              required property string appIcon
              required property string appId
              required property string label
              required property string target
              required property string detail
              required property string path
              required property string action
              required property int childCount
              required property bool disabled
              required property string switchState
              required property bool experimental
              required property bool opensSettings

              readonly property bool hasCursor: root.cursorActive && row.index === root.selectedIndex
              readonly property bool isApp: row.kind === "app"
              readonly property bool showsAreas: row.iconFont === "areas"
              readonly property bool hasIcon: row.icon.length > 0 || row.isApp

              width: ListView.view.width
              height: root.rowHeightForDetail(row.itemId, row.detail)
              // Faded: the row is here to say the software is already
              // installed, not to be picked.
              property real reveal: 1
              enabled: index >= 0
              opacity: reveal * (row.disabled ? 0.4 : 1)
              // The entry standing in for this row while Alt or Ctrl is held.
              readonly property var altVariant: (root.heldModifiers & (Qt.AltModifier | Qt.ControlModifier)) && row.kind === "action"
                ? root.heldVariantFor(row.itemId) : null
              radius: root.cornerRadius
              color: row.hasCursor ? root.selectedBackground : "transparent"
              borderSpec: row.hasCursor ? root.selectedBorderSpec : Border.none()

              Rectangle {
                visible: false
                width: Style.space(4)
                height: parent.height - Style.space(18)
                radius: Math.min(root.cornerRadius, Style.space(4))
                color: root.selectedBackground
                anchors.left: parent.left
                anchors.leftMargin: root.rowReservedBorderLeft + Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: iconText
                textFormat: Text.PlainText
                visible: row.hasIcon && !row.isApp && !row.showsAreas
                readonly property string glyphFont: row.altVariant ? row.altVariant.iconFont : row.iconFont
                text: row.altVariant ? row.altVariant.icon : row.icon
                color: row.hasCursor ? root.selectedText : root.foreground
                font.family: glyphFont.length > 0 ? glyphFont : root.fontFamily
                font.pixelSize: Style.font.iconLarge
                width: Style.space(36)
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                anchors.left: parent.left
                anchors.leftMargin: root.rowReservedBorderLeft + Style.space(8)
                y: contentColumn.y + labelText.y + (labelText.height - height) / 2

                // Nerd Font icons overhang their advance to the right, so centre
                // the ink instead, measured large as OpticalGlyph does.
                TextMetrics {
                  id: iconMetrics
                  font.family: iconText.font.family
                  font.pixelSize: iconText.font.pixelSize * 100
                  text: iconText.text
                }
                transform: Translate {
                  x: Math.round((iconMetrics.advanceWidth / 2 - (iconMetrics.tightBoundingRect.x + iconMetrics.tightBoundingRect.width / 2)) / 100)
                }
              }

              AreasIcon {
                visible: row.showsAreas
                areas: row.showsAreas ? row.icon : ""
                color: iconText.color
                width: Style.space(20)
                height: Style.space(15)
                anchors.left: parent.left
                anchors.leftMargin: root.rowReservedBorderLeft + Style.space(8) + (Style.space(36) - width) / 2
                y: contentColumn.y + labelText.y + (labelText.height - height) / 2
              }

              MatchedIcon {
                id: appIconImage
                visible: row.isApp
                width: Style.font.iconLarge
                height: Style.font.iconLarge
                // Decode at physical pixels — a logical-size decode leaves
                // PNG icons upscaled and blurry on HiDPI displays.
                side: Math.ceil(width * Screen.devicePixelRatio)
                source: row.isApp && root.appLibrary ? root.appLibrary.iconSource(row.appIcon) : ""
                // A menu of the user's own gets a library without these.
                matcher: row.isApp && root.appLibrary && root.appLibrary.iconMatcher ? root.appLibrary.iconMatcher : null
                matched: !!matcher && root.appLibrary.iconMatched(source, row.appId)
                anchors.left: parent.left
                anchors.leftMargin: root.rowReservedBorderLeft + Style.space(8) + (Style.space(36) - width) / 2
                y: contentColumn.y + labelText.y + (labelText.height - height) / 2
              }

              HoverHandler { id: rowHover }

              Column {
                id: contentColumn
                anchors.left: row.hasIcon ? iconText.right : parent.left
                anchors.leftMargin: row.hasIcon ? Style.space(6) : root.rowReservedBorderLeft + Style.space(18)
                anchors.right: row.isApp ? uninstallButton.left : trail.left
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(3)

                Text {
                  id: labelText
                  textFormat: Text.PlainText
                  width: parent.width
                  text: row.altVariant ? root.labelFor(row.altVariant) : row.label
                  color: row.hasCursor ? root.selectedText : root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.heading
                  font.weight: Font.Medium
                  elide: Text.ElideRight
                }

                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  // A parent path's separator points along the reading direction.
                  text: row.detail
                  visible: root.showsDetail(row.itemId, row.detail)
                  color: root.foreground
                  opacity: 0.52
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  // The end of a path says which Off or Install this is, so
                  // a long one loses its start.
                  elide: row.kind === "dmenu" ? Text.ElideRight : Text.ElideLeft
                }
              }

              Row {
                id: trail
                width: switchBox.visible ? switchBox.width + (switchFlask.visible ? switchFlask.width + spacing : 0) : Style.space(14)
                anchors.right: parent.right
                anchors.rightMargin: root.rowReservedBorderRight + Style.space(switchBox.visible ? 12 : 8)
                y: contentColumn.y + labelText.y + (labelText.height - height) / 2
                spacing: switchFlask.visible ? Style.space(8) : 0

                Text {
                  textFormat: Text.PlainText
                  visible: false
                  text: row.childCount
                  color: root.foreground
                  opacity: 0.45
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  anchors.verticalCenter: parent.verticalCenter
                }

                // The flask an experimental row has, beside its switch.
                Text {
                  id: switchFlask
                  visible: row.experimental && switchBox.visible
                  textFormat: Text.PlainText
                  text: "󰂓"
                  color: row.hasCursor ? root.selectedText : root.foreground
                  opacity: 0.6
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  anchors.verticalCenter: parent.verticalCenter
                }

                // The state a switch is in now, boxed so it doesn't read as
                // part of the name.
                Rectangle {
                  id: switchBox
                  readonly property bool on: row.switchState === "on"
                  readonly property color ink: row.hasCursor ? root.selectedText : root.foreground
                  visible: row.switchState !== ""
                  width: Math.max(Style.space(34), switchText.implicitWidth + Style.space(12))
                  height: switchText.implicitHeight + Style.space(4)
                  radius: Math.min(root.cornerRadius, height / 2)
                  color: on ? Util.alpha(ink, 0.18) : "transparent"
                  border.width: Style.spacing.hairline
                  border.color: Util.alpha(ink, on ? 0.5 : 0.25)
                  anchors.verticalCenter: parent.verticalCenter

                  Text {
                    id: switchText
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: switchBox.on ? Commons.I18n.t("menu.on") : Commons.I18n.t("menu.off")
                    color: switchBox.ink
                    opacity: switchBox.on ? 1 : 0.6
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                  }
                }

                Text {
                  visible: !switchBox.visible
                  textFormat: Text.PlainText
                  // A flask on what is new and may not work well yet, an arrow
                  // leaving a box on what opens Settings, and a terminal while
                  // Ctrl is held on a row that would open one.
                  readonly property bool terminal: !!row.altVariant && row.altVariant.terminal === true
                  readonly property bool mark: terminal || row.experimental || row.opensSettings
                  text: terminal ? "󰆍" : row.experimental ? "󰂓" : row.opensSettings ? "󰏌" : (row.kind === "menu" || row.kind === "link" ? "›" : "")
                  color: row.hasCursor ? root.selectedText : root.foreground
                  opacity: mark ? 0.6 : (row.kind === "menu" || row.kind === "link" ? 0.36 : 0)
                  font.family: root.fontFamily
                  font.pixelSize: mark ? Style.font.body : Style.font.heading
                  font.weight: Font.Normal
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              MouseArea {
                id: mouseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: row.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
                onEntered: root.selectFromPointer(row.index, row, {
                  x: mouseArea.mouseX,
                  y: mouseArea.mouseY
                })
                onPositionChanged: function(mouse) {
                  root.selectFromPointer(row.index, row, mouse)
                }
                onClicked: function(mouse) {
                  if (row.disabled) return
                  root.heldModifiers = mouse.modifiers
                  root.cursorActive = true
                  root.selectedIndex = row.index
                  root.activateIndex(row.index, mouseArea.mapToItem(null, mouse.x, mouse.y))
                }
              }

              PanelActionButton {
                id: uninstallButton
                visible: row.isApp && !row.disabled && row.hasCursor && rowHover.hovered && !root.confirmOpen
                anchors.right: parent.right
                anchors.rightMargin: root.rowReservedBorderRight + Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                iconText: "󰆴"
                tooltipText: Commons.I18n.t("common.uninstall")
                foreground: Util.alpha(root.selectedText, 0.55)
                hoverColor: Commons.Color.urgent
                fontFamily: root.fontFamily
                onClicked: root.requestDeleteSelected()
              }
            }
          }

          // Scroll scrims. The clipped row already marks the fold at rest;
          // these keep both edges honest once the list has been scrolled,
          // when content hides above the card top as well as below. Strength
          // tracks the distance still hidden past each edge rather than
          // animating on a clock, so a programmatic jump — wrapping from the
          // last row back to the first — lands with the fade already applied.
          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: Math.min(Style.space(28), parent.height / 2)
            visible: opacity > 0
            opacity: resultList.contentHeight > resultList.height
              ? Math.max(0, Math.min(1, (resultList.contentY - resultList.originY) / height))
              : 0
            gradient: Gradient {
              GradientStop { position: 0; color: root.background }
              GradientStop { position: 1; color: Util.alpha(root.background, 0) }
            }
          }

          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Math.min(Style.space(28), parent.height / 2)
            visible: opacity > 0
            opacity: resultList.contentHeight > resultList.height
              ? Math.max(0, Math.min(1, (resultList.originY + resultList.contentHeight - resultList.height - resultList.contentY) / height))
              : 0
            gradient: Gradient {
              GradientStop { position: 0; color: Util.alpha(root.background, 0) }
              GradientStop { position: 1; color: root.background }
            }
          }

          Column {
            id: emptyState
            anchors.centerIn: parent
            width: parent.width
            spacing: Style.space(8)
            visible: displayModel.count === 0 && root.mode !== "input" && !(root.mode === "keybindings" && keybindingsProc.running && !root.keybindingsLoaded)

            Text {
              text: "󰈉"
              color: root.selectedText
              opacity: 0.8
              font.family: root.fontFamily
              font.pixelSize: Style.font.displayLarge
              horizontalAlignment: Text.AlignHCenter
              width: parent.width
            }

            Text {
              textFormat: Text.PlainText
              text: root.filterText ? Commons.I18n.t("common.noMatchesFor").arg(root.filterText) : Commons.I18n.t("menu.nothingHere")
              color: root.foreground
              opacity: 0.7
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
              horizontalAlignment: Text.AlignHCenter
              width: parent.width
              elide: Text.ElideMiddle
            }
          }
        }

        Item {
          width: parent.width
          height: 0
        }
      }
    }
  }
}
