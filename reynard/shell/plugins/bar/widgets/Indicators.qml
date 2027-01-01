pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "reynard.indicators"

  readonly property var defaultIndicatorEntries: [ "PasswordlessSudo", "ScreenRecording", "RemoteSession", "Reminder", "NightLight", "Dnd", "StayAwake" ]
  readonly property var indicatorEntries: indicatorEntriesFromSettings(settings)
  property var activeIndicatorIds: []
  property var indicatorActiveStates: ({})
  property bool indicatorAreaHovered: false
  property var hoveredIndicatorItems: []
  readonly property bool indicatorItemHovered: hoveredIndicatorItems.length > 0
  // Held a moment after the pointer leaves, so crossing between icons, or a
  // frame where the widget moves under a still pointer, doesn't flicker them.
  property bool hoverRevealHeld: false
  readonly property bool alwaysShowIndicators: setting("alwaysShow", false) === true
  // The tray's drawer already hides them until hovered, and an empty widget
  // there would leave no room to hover for a second reveal.
  readonly property bool revealInactiveIndicators: alwaysShowIndicators || inTraySection || hoverRevealHeld
  // Every indicator is one icon, on or off. Those that are on stand against the
  // widget's fixed edge, and everything that grows the widget (revealed inactive
  // icons, newly active ones) goes on their far side, so the icons already
  // showing keep their click targets. One turned on or off among revealed icons
  // stays where it is, and they fall into order again once hidden. A centered
  // widget grows both ways and keeps the end-fixed arrangement.
  readonly property bool fixedAtStart: fixedEdge === "start"

  signal refreshRequested()

  // In the order they show. Put in order by moves, so none is built again.
  ListModel { id: indicatorModel }
  property string indicatorJson: ""
  property bool building: false
  // The ones taking room, leaving ones among them.
  property var shownIds: ({})

  function entryId(entry) {
    if (typeof entry === "string") return entry
    if (Util.isPlainObject(entry)) {
      const id = entry["id"]
      if (id !== undefined && id !== null && String(id) !== "") return String(id)
    }
    return ""
  }

  function entrySettings(entry) {
    if (!Util.isPlainObject(entry)) return {}
    var copy = {}
    for (let key in entry) {
      if (key === "id") continue
      copy[key] = entry[key]
    }
    return copy
  }

  function indicatorEntriesFromSettings(settings) {
    var source = defaultIndicatorEntries
    if (settings.items && typeof settings.items.length === "number" && settings.items.length > 0) source = settings.items
    else if (settings.indicators && typeof settings.indicators.length === "number" && settings.indicators.length > 0) source = settings.indicators

    var result = []
    for (let i = 0; i < source.length; i++) {
      let item = source[i]
      if (typeof item !== "string" && item !== null && typeof item === "object") {
        try {
          item = JSON.parse(JSON.stringify(item))
        } catch (error) {
        }
      }
      const id = entryId(item)
      if (id !== "") result.push(item)
    }
    return result
  }

  function setIndicatorAreaHovered(hovered) {
    indicatorAreaHovered = hovered
    syncHoverReveal()
  }

  function setIndicatorItemHovered(hovered, item) {
    var items = hoveredIndicatorItems.filter(function(hoveredItem) { return hoveredItem !== item })
    if (hovered) items.push(item)
    hoveredIndicatorItems = items
    syncHoverReveal()
  }

  function syncHoverReveal() {
    if (indicatorAreaHovered || indicatorItemHovered) {
      indicatorHideTimer.stop()
      hoverRevealHeld = true
    } else {
      indicatorHideTimer.restart()
    }
  }

  function hasIndicatorId(id) {
    for (let i = 0; i < indicatorEntries.length; i++) {
      if (entryId(indicatorEntries[i]) === id) return true
    }
    return false
  }

  function copyActiveStates() {
    var states = {}
    for (let id in indicatorActiveStates) {
      if (indicatorActiveStates[id] === true) states[id] = true
    }
    return states
  }

  function orderedActiveIds(states, preferredOrder) {
    var ids = []

    for (let i = 0; i < preferredOrder.length; i++) {
      const id = preferredOrder[i]
      if (ids.indexOf(id) === -1 && hasIndicatorId(id) && states[id] === true) ids.push(id)
    }

    return ids
  }

  function setIndicatorActive(entry, active) {
    var id = entryId(entry)
    if (id === "") return

    var states = copyActiveStates()
    if (active) states[id] = true
    else delete states[id]

    indicatorActiveStates = states

    var ids = orderedActiveIds(states, activeIndicatorIds)
    if (active && ids.indexOf(id) === -1 && hasIndicatorId(id)) {
      if (fixedAtStart) ids.push(id)
      else ids.unshift(id)
    }
    activeIndicatorIds = ids
    syncIndicatorOrder()
  }

  function syncIndicatorOrder() {
    if (!revealInactiveIndicators && !building) placeIndicators()
  }

  // From the fixed edge outward: the ones showing as they are, newly active
  // ones past them, and the hidden ones last, where a hover reveals them.
  function placeIndicators() {
    var showing = [], hidden = []
    for (let i = 0; i < indicatorModel.count; i++) {
      const id = entryId(JSON.parse(indicatorModel.get(i).entryJson))
      if (shownIds[id] === true) showing.push(id)
    }
    if (!fixedAtStart) showing.reverse()
    var active = fixedAtStart ? activeIndicatorIds : activeIndicatorIds.slice().reverse()
    for (let j = 0; j < active.length; j++) if (showing.indexOf(active[j]) === -1) showing.push(active[j])
    for (let k = indicatorEntries.length - 1; k >= 0; k--) {
      const entry = entryId(indicatorEntries[k])
      if (showing.indexOf(entry) === -1) hidden.push(entry)
    }
    var order = showing.concat(hidden)
    if (!fixedAtStart) order.reverse()
    for (let at = 0; at < order.length; at++) {
      for (let from = at; from < indicatorModel.count; from++) {
        if (entryId(JSON.parse(indicatorModel.get(from).entryJson)) !== order[at]) continue
        if (from !== at) indicatorModel.move(from, at, 1)
        break
      }
    }
  }

  function setIndicatorShown(id, shown) {
    if (shown) shownIds[id] = true
    else delete shownIds[id]
    if (!shown) Qt.callLater(root.syncIndicatorOrder)
  }

  function syncIndicatorModel() {
    var json = JSON.stringify(indicatorEntries)
    if (json === indicatorJson) return
    indicatorJson = json
    // The icons report in as they are made; moving one meanwhile loses it.
    building = true
    indicatorModel.clear()
    shownIds = {}
    for (let i = 0; i < indicatorEntries.length; i++)
      indicatorModel.append({ entryJson: JSON.stringify(indicatorEntries[i]) })
    building = false
    activeIndicatorIds = orderedActiveIds(indicatorActiveStates, activeIndicatorIds)
    placeIndicators()
  }

  function mirrorIndicators() {
    for (let i = 1; i < indicatorModel.count; i++) indicatorModel.move(i, 0, 1)
    activeIndicatorIds = activeIndicatorIds.slice().reverse()
  }

  function refresh() { root.refreshRequested() }

  onIndicatorEntriesChanged: syncIndicatorModel()
  onFixedAtStartChanged: mirrorIndicators()
  onRevealInactiveIndicatorsChanged: if (!revealInactiveIndicators) Qt.callLater(root.syncIndicatorOrder)

  // Summed here rather than left to the grid, which measures on its next polish.
  readonly property real shownLength: lengthOf("shownLength", indicatorSlots.count, slotRevision)
  readonly property real hiddenLength: lengthOf("hiddenLength", indicatorSlots.count, slotRevision)
  property int slotRevision: 0

  function lengthOf(name, count, revision) {
    var length = 0
    for (let i = 0; i < count; i++) {
      const slot = indicatorSlots.itemAt(i)
      if (slot) length += slot[name]
    }
    return length
  }

  implicitWidth: vertical ? barSize : shownLength
  implicitHeight: vertical ? shownLength : barSize

  ShellIpc {
    target: "reynard.indicators"

    function refresh(): void {
      root.broadcast("refresh")
    }
  }

  Timer {
    id: indicatorHideTimer
    interval: 120
    onTriggered: if (!root.indicatorAreaHovered && !root.indicatorItemHovered) root.hoverRevealHeld = false
  }

  Component.onCompleted: {
    syncIndicatorModel()
    root.refreshRequested()
  }

  // Where the hidden icons would show: hovering there reveals them, and the
  // rest of the bar leaves them hidden. Hidden, they take no room, so the zone
  // reaches past the widget on the side they grow toward. Revealed, it keeps
  // half that reach: in the centered box the widget slides half its growth
  // back the other way as the box re-centers, and a zone that stopped at the
  // widget's edge would lose the pointer that opened it, closing and
  // reopening in a loop. Below the icons so their mouse areas receive hover;
  // the icons themselves keep the inactive block revealed while hovered.
  Item {
    id: hiddenBlockZone
    objectName: "hiddenBlockZone"
    z: -1

    readonly property real reach: root.hiddenLength * (root.revealInactiveIndicators ? 0.5 : 1)
    readonly property real alongStart: root.fixedAtStart ? 0 : -reach
    readonly property real alongLength: (root.vertical ? root.implicitHeight : root.implicitWidth) + reach

    x: root.vertical ? 0 : alongStart
    y: root.vertical ? alongStart : 0
    width: root.vertical ? root.implicitWidth : alongLength
    height: root.vertical ? alongLength : root.implicitHeight

    // Followed from the bar's own surface: Qt looks for the pointer only within
    // a parent that has a size, so past the widget's edge a handler in here
    // hears nothing once an icon is on.
    function follow() {
      var at = mapFromItem(null, barPointer.point.scenePosition.x, barPointer.point.scenePosition.y)
      var inside = barPointer.hovered && at.x >= 0 && at.y >= 0 && at.x <= width && at.y <= height
      if (inside !== root.indicatorAreaHovered) root.setIndicatorAreaHovered(inside)
    }

    HoverHandler {
      id: barPointer
      parent: root.Window.window ? root.Window.window.contentItem : root
      onHoveredChanged: hiddenBlockZone.follow()
      onPointChanged: hiddenBlockZone.follow()
    }
  }

  Grid {
    columns: root.vertical ? 1 : Math.max(1, indicatorSlots.count)

    Repeater {
      id: indicatorSlots
      model: indicatorModel
      onItemAdded: root.slotRevision++
      onItemRemoved: root.slotRevision++

      IndicatorLoader {
        required property string entryJson
        entry: JSON.parse(entryJson)
      }
    }
  }

  component IndicatorLoader: Item {
    id: indicatorSlot

    required property var entry
    // On or off, as the widget has it.
    readonly property string indicatorBlock: root.indicatorActiveStates[indicatorId] === true ? "active" : "inactive"
    readonly property var item: indicatorSource.item
    readonly property bool revealable: !!item && item.revealWhenInactive
    readonly property real fullLength: !item ? 0 : root.vertical ? item.implicitHeight : item.implicitWidth
    readonly property real shownLength: root.vertical ? arrival.implicitHeight : arrival.implicitWidth
    readonly property real hiddenLength: revealable && indicatorBlock === "inactive" ? fullLength : 0
    readonly property string indicatorId: root.entryId(entry)
    readonly property var indicatorSettings: root.entrySettings(entry)
    readonly property var barRef: root.bar

    implicitWidth: arrival.implicitWidth
    implicitHeight: arrival.implicitHeight
    width: implicitWidth
    height: implicitHeight
    onEntryChanged: {
      injectProps()
      syncActiveState()
    }
    onIndicatorSettingsChanged: injectProps()
    onBarRefChanged: injectProps()

    Loader {
      id: indicatorSource

      anchors.fill: arrival
      visible: arrival.shown
      asynchronous: !!(root.bar && root.bar.shell && root.bar.shell.startupDeferring)
      source: /^[A-Za-z0-9_-]+$/.test(indicatorSlot.indicatorId)
        ? Qt.resolvedUrl("../indicators/" + indicatorSlot.indicatorId + ".qml")
        : ""
      onLoaded: {
        indicatorSlot.injectProps()
        indicatorSlot.syncActiveState()
      }
      onStatusChanged: if (status === Loader.Error) console.warn("Indicator loader error", indicatorSlot.indicatorId, source)
    }

    Arrival {
      id: arrival
      button: indicatorSource.item as Item
      vertical: root.vertical
      edge: root.fixedEdge
      settled: root.settled
      present: false
      onShownChanged: root.setIndicatorShown(indicatorSlot.indicatorId, shown)
    }

    Connections {
      target: root
      function onRevealInactiveIndicatorsChanged() { indicatorSlot.follow(true) }
    }

    Connections {
      target: indicatorSource.item
      ignoreUnknownSignals: true
      function onActiveChanged() { indicatorSlot.syncActiveState() }
    }

    function injectProps() {
      var target = item
      if (!target) return
      if ("bar" in target) target.bar = root.bar
      if ("moduleName" in target) target.moduleName = indicatorId
      if ("settings" in target) target.settings = indicatorSettings
      if ("indicatorHost" in target) target.indicatorHost = root
      if ("arrival" in target) target.arrival = arrival
    }

    function syncActiveState() {
      if (!item) return
      root.setIndicatorActive(entry, item.active === true)
      follow(false)
    }

    function follow(revealing) {
      if (!item) return
      arrival.quiet = revealing && item.active !== true
      arrival.present = item.active === true || (revealable && root.revealInactiveIndicators)
    }
  }
}
