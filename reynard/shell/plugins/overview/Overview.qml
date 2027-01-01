pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "OverviewModel.js" as OverviewModel

// Every workspace of a monitor at once. The desktop moves back until they are
// all in view, and into the one that is chosen. Hyprland has the keys and the
// choice (default/hypr/overview.lua) and says here what to show, so this never
// takes the keyboard.
Item {
  id: root

  property var shell: null
  property var manifest: null

  // The dock knows which app a window is of, and its icon.
  readonly property var dock: shell ? shell.firstPartyServiceFor("reynard.dock") : null
  readonly property var background: shell ? shell.firstPartyServiceFor("reynard.background") : null

  property bool shown: false
  // Each { id, slot, label, mode, windows }, in order.
  property var spaces: []
  // What is being told, until all of it is.
  property var coming: []
  property int chosenId: -1
  property int currentId: -1
  // The one the zoom comes out of and goes into.
  property int focusId: -1
  // Out of the desktop, or on the way back into it.
  property bool out: false
  property var area: ({ x: 0, y: 0, w: 1, h: 1 })
  property int borderSize: 0
  property color activeBorder: "transparent"
  property color inactiveBorder: "transparent"
  // No pictures are taken while windows come, go or change their size: those
  // fail, and one of a window that is just closing can end the shell.
  readonly property alias settling: settle.running

  readonly property int chosen: indexOf(chosenId)

  // How far fingers have the pages from the one they are on.
  property bool held: false
  property real pulled: 0
  function letGo() {
    held = false
    pulled = 0
  }
  // Looking into the chosen one, with the others in a row beside it, and how far
  // fingers have that back to all of them.
  property bool peeking: false
  property bool peekHeld: false
  property real peekedOut: 0
  function peek(on) {
    peekHeld = false
    peeking = on
    peekedOut = 0
  }
  // How far out of the desktop fingers have the zoom, which is all of the way
  // when they don't.
  property bool zoomHeld: false
  property real zoomAt: 1
  // Let go by fingers, it goes on at their pace rather than starting over.
  property bool flung: false
  function letZoomGo() {
    flung = zoomHeld && overlay.ready
    zoomHeld = false
  }

  // The cards move over the whole screen, and the bar and the dock lie above them.
  // Under a window that fills the screen Hyprland hides those two, so they fade as
  // the zoom goes out of one or into it.
  function filled(id) {
    var space = spaces[indexOf(id)]
    return !!space && space.windows.some(function(window) { return window.full })
  }
  readonly property bool focusFilled: filled(focusId)
  readonly property string raisedOn: overlay.contentRevealed && overlay.screen && spaces.length > 0 ? overlay.screen.name : ""
  readonly property real raisedOpacity: focusFilled ? overlay.zoom : 1
  onRaisedOnChanged: if (raisedOn !== "") Qt.callLater(function() { root.dispatch("wake()") })

  // What is typed, the windows that have it, and which of those is meant.
  readonly property string typed: field.text.trim()
  readonly property bool finding: typed !== ""
  readonly property var matches: finding ? OverviewModel.found(spaces, typed, textOf) : []
  property int match: 0
  readonly property var meant: matches[Math.min(match, matches.length - 1)] || null
  onTypedChanged: match = 0
  readonly property string told: finding ? "true" + (meant ? ", \"0x" + meant.address + "\"" : "") : "false"
  onToldChanged: {
    if (!shown) return
    dispatch("finding(" + told + ")")
    if (meant && meant.space !== chosenId) dispatch("pick(" + meant.space + ", false)")
  }
  function textOf(address) {
    var handle = handleOf(address)
    if (!handle) return ""
    var entry = dock ? dock.entryForAppId(handle.appId) : null
    return [handle.title, handle.appId, entry ? entry.name : ""].join(" ")
  }

  function indexOf(id) {
    for (let i = 0; i < spaces.length; i++) if (spaces[i].id === id) return i
    return -1
  }

  // A still of each video wallpaper, made once and kept by the lock screen's own
  // script.
  property var stills: ({})
  readonly property var videos: {
    var own = background ? background.workspaceWallpapers || {} : {}
    var all = Object.keys(own).map(function(slot) { return own[slot] }).concat(background ? [background.currentBackground || ""] : [])
    return all.filter(function(path, i) { return Util.isVideoPath(path) && all.indexOf(path) === i })
  }
  onVideosChanged: nextStill()
  function nextStill() {
    var next = videos.find(function(path) { return stills[path] === undefined })
    if (!next || stillProc.running) return
    stillProc.path = next
    stillProc.running = true
  }
  Process {
    id: stillProc
    property string path: ""
    command: ["bash", Quickshell.env("REYNARD_PATH") + "/shell/plugins/lock/poster.sh", path]
    stdout: StdioCollector { id: stillOutput; waitForEnd: true }
    onExited: function(exitCode) {
      var known = Object.assign({}, root.stills)
      known[path] = exitCode === 0 ? String(stillOutput.text || "").trim() : ""
      root.stills = known
      root.nextStill()
    }
  }

  // The pictures that can be seen. Collar says which of their windows have drawn
  // something new, and only those are taken again.
  property var pictures: []
  function watchLater() { Qt.callLater(root.watch) }
  function watch() {
    if (!root.shown) return
    dispatch("watch({ " + pictures.map(function(picture) { return "\"0x" + picture.modelData.address + "\"" }).join(", ") + " }, " + pause + ")")
  }
  function redrawn(addresses) {
    pictures.forEach(function(picture) { if (addresses.includes(picture.modelData.address)) picture.stale = true })
    takeTurn()
  }

  // A changing window gets a new picture 30 times a second, and one of another
  // workspace 15 times. With many changing at once they all take turns, so there
  // is an end to what it costs.
  readonly property int pause: 33
  readonly property int perTurn: 4
  // Screens and timers are never quite on time.
  readonly property int slack: 4
  property real lastTurn: 0
  // Changing it draws the overview once more.
  property bool nudge: false
  Timer {
    id: nextTurn
    onTriggered: root.takeTurn()
  }
  Timer {
    id: late
    interval: root.pause * 3
    onTriggered: if (overlay.still) root.nudge = !root.nudge
  }
  function takeTurn() {
    if (!overlay.still || nextTurn.running) return
    var stale = pictures.filter(function(picture) { return picture.stale })
    if (stale.length === 0) return
    var now = Date.now()
    // Drawing the whole overview again costs more than the pictures do, so the
    // other workspaces' changes wait to share one.
    var hurry = stale.some(function(picture) { return picture.space.isChosen })
    var wait = lastTurn + (hurry ? 1 : 2) * pause - now
    if (wait <= slack) {
      const due = stale.filter(function(picture) { return now - picture.taken >= (picture.space.isChosen ? 1 : 2) * pause - slack })
        .sort(function(a, b) { return a.taken - b.taken })
      let chosen = due.filter(function(picture) { return picture.space.isChosen })
      const others = due.filter(function(picture) { return !picture.space.isChosen })
      chosen = chosen.slice(0, others.length > 0 ? perTurn - 1 : perTurn)
      chosen.concat(others.slice(0, perTurn - chosen.length)).forEach(function(picture) {
        picture.stale = false
        picture.taken = now
        picture.take()
      })
      // Hyprland hands them over as it next draws the screen. The last pictures
      // coming in make it do that while they keep coming, but nothing may after
      // a rest.
      if (due.length > 0) {
        if (now - lastTurn > pause * 3) nudge = !nudge
        else late.restart()
        lastTurn = now
      }
      if (!stale.some(function(picture) { return picture.stale })) return
      wait = due.length > 0 ? pause : slack
    }
    nextTurn.interval = Math.max(1, wait)
    nextTurn.start()
  }

  function dispatch(call) {
    Hyprland.dispatch("function() o.overview." + call + " end")
  }

  function end() {
    root.shown = false
    root.out = false
    root.letGo()
    root.peek(false)
    root.zoomHeld = false
    root.zoomAt = 1
    root.flung = false
    field.text = ""
    carried.drop()
    root.coming = []
    root.spaces = []
  }

  Timer {
    id: settle
    interval: 400
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event) return
      // A reload makes Hyprland forget the choice it was in the middle of, and
      // nothing would ever close this again.
      if (String(event.name) === "configreloaded") root.end()
      if (String(event.name) !== "custom") return
      var fields = String(event.data || "").split(",")
      if (fields[0] === "reynard-redraws" && root.shown) root.redrawn(fields[1].split(":"))
      if (fields[0] !== "reynard-overview") return
      if (fields[1] === "begin") {
        const box = fields[3].split(":").map(Number)
        root.area = { x: box[0], y: box[1], w: box[2], h: box[3] }
        root.borderSize = Number(fields[4]) || 0
        root.activeBorder = fields[5] || "transparent"
        root.inactiveBorder = fields[6] || "transparent"
        root.coming = []
        // The window takes a while to come, so it is asked for before the rest.
        if (!root.shown) root.shown = true
      } else if (fields[1] === "workspace") {
        root.coming.push({ id: Number(fields[2]), slot: Number(fields[3]), label: Number(fields[6]), mode: fields[4], windows: [] })
        if (fields[5] === "1") root.currentId = Number(fields[2])
      } else if (fields[1] === "windows") {
        const list = OverviewModel.windows(fields[3], root.area)
        root.coming.forEach(function(space) { if (space.id === Number(fields[2])) space.windows = space.windows.concat(list) })
        if (root.landing) root.moveTo(Number(fields[2]), list)
      } else if (fields[1] === "shown") {
        if (root.out) settle.restart()
        else root.focusId = root.currentId
        root.landing = false
        root.spaces = root.coming
        root.chosenId = root.coming[Number(fields[2]) - 1].id
        if (root.peeking !== (fields[3] === "1")) root.peek(fields[3] === "1")
        if (overlay.ready) root.out = true
      } else if (fields[1] === "select") {
        if (root.spaces[Number(fields[2]) - 1]) root.chosenId = root.spaces[Number(fields[2]) - 1].id
      } else if (fields[1] === "drag") {
        if (!root.shown || !root.out) return
        root.held = true
        root.pulled = Number(fields[2])
      } else if (fields[1] === "drop") {
        root.held = false
        if (root.spaces[Number(fields[2]) - 1]) root.chosenId = root.spaces[Number(fields[2]) - 1].id
        root.pulled = 0
      } else if (fields[1] === "peek") {
        if (root.shown) root.peek(fields[2] === "1")
      } else if (fields[1] === "peekout") {
        if (!root.shown || !root.peeking) return
        root.peekHeld = true
        root.peekedOut = Number(fields[2])
      } else if (fields[1] === "zoom") {
        if (!root.shown) return
        if (overlay.zoom === 1) root.focusId = root.chosenId
        root.zoomHeld = true
        // Just short of the desktop, so there is still a way to go into it.
        root.zoomAt = Math.max(0.02, Number(fields[2]))
      } else if (fields[1] === "zoomed") {
        root.letZoomGo()
        catchUp.stop()
        overlay.caught = 1
        root.zoomAt = 1
      } else if (fields[1] === "clear") field.text = ""
      else if (fields[1] === "type") field.text += fields[2]
      else if (fields[1] === "step") {
        if (root.matches.length > 0) root.match = (Math.min(root.match, root.matches.length - 1) + Number(fields[2]) + root.matches.length) % root.matches.length
      } else if (fields[1] === "go") root.go(Number(fields[2]))
      else if (fields[1] === "moved") root.landing = true
      else if (fields[1] === "close") root.end()
    }
  }

  // Its windows as they are once it is on the screen.
  property bool landing: false
  function moveTo(id, list) {
    var next = root.spaces.map(function(space) {
      if (space.id !== id) return space
      var known = root.placed === id ? space.windows : []
      return { id: space.id, slot: space.slot, label: space.label, mode: space.mode, windows: known.concat(list) }
    })
    root.placed = id
    root.spaces = next
  }
  property int placed: -1

  function go(id) {
    root.placed = -1
    // A workspace that wasn't there has no card to go into.
    if (!root.shown || !overlay.ready || root.indexOf(id) < 0) return root.end()
    root.letGo()
    root.letZoomGo()
    root.chosenId = id
    root.focusId = id
    root.out = false
    if (overlay.zoom === 0) root.end()
  }

  OverlayWindow {
    id: overlay
    shown: root.shown
    // It is typed into, and lets go as soon as a window is chosen.
    shownKeyboardFocus: WlrKeyboardFocus.OnDemand
    WlrLayershell.namespace: "reynard-overview"
    // The bar beside it stays in use.
    mask: Region { item: world }

    // How far a card's body goes past the picture and the label in it.
    readonly property int edge: Style.space(6)
    readonly property int line: Style.space(22)
    readonly property int label: edge + line
    // Below them are the pages' marks, if there is more than one.
    readonly property int foot: Style.space(38)
    readonly property var plan: OverviewModel.arrange(root.spaces.length, root.area,
      { x: 0, y: 0, w: root.area.w, h: root.area.h }, foot, label, edge, Style.space(16))
    readonly property int page: root.chosen >= 0 && plan.cards[root.chosen] ? plan.cards[root.chosen].page : 0
    onPlanChanged: if (root.shown) root.dispatch("arranged(" + plan.columns + ", " + plan.perPage + ")")

    // Nothing is seen of it until it can stand in for the desktop: the wallpaper,
    // and a picture of each window there.
    property bool ready: false
    // Qt prepares nothing it doesn't draw, and doing that in the middle of the
    // zoom holds it up. This little is drawn, but not seen.
    readonly property real unseen: 0.002
    unrevealedOpacity: unseen
    property int waiting: 0
    readonly property bool covered: contentRevealed && root.spaces.length > 0 && wallpaper.settled && waiting === 0
    // The first frames with everything in them are slow to come, so they pass
    // before anything moves.
    FrameAnimation {
      id: reveal
      running: overlay.covered && !overlay.ready
      property int passed: 0
      onRunningChanged: passed = 0
      onTriggered: if (++passed > 2) overlay.start()
    }
    // One that can't have its picture taken doesn't hold it up.
    Timer {
      interval: 150
      running: overlay.contentRevealed && root.spaces.length > 0 && !overlay.ready
      onTriggered: overlay.start()
    }
    function start() {
      if (!root.shown || ready || root.spaces.length === 0) return
      // Fingers have gone some way already, and it catches up with them.
      if (root.zoomHeld) catchUp.start()
      ready = true
      root.out = true
    }
    onShownChanged: if (!shown) {
      ready = false
      raised = false
      catchUp.stop()
      caught = 1
    }
    property real caught: 1
    NumberAnimation {
      id: catchUp
      target: overlay
      property: "caught"
      from: 0
      to: 1
      duration: Style.duration(160)
      easing.type: Easing.Bezier
      easing.bezierCurve: Style.easeOut
    }

    // From the desktop at 0 to every workspace at 1.
    property real zoom: root.out ? caught * root.zoomAt : 0
    // By then the bar and the dock are above it.
    property bool raised: false
    onZoomChanged: if (zoom >= 0.1) raised = true
    Behavior on zoom {
      enabled: overlay.ready && !root.zoomHeld
      NumberAnimation {
        duration: Style.duration(root.out ? 280 : 220)
        easing.type: Easing.Bezier
        easing.bezierCurve: root.flung ? Style.easeOut : Style.easeInOut
        onRunningChanged: if (!running) {
          root.flung = false
          if (!root.out && overlay.zoom === 0) root.end()
        }
      }
    }
    property real pageShown: page + (root.peeking ? 0 : root.pulled)
    Behavior on pageShown {
      enabled: !root.held && overlay.ready && overlay.zoom > 0.99 && overlay.near < 1
      NumberAnimation {
        duration: Style.duration(240)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    // From all of them at 0 to the row at 1.
    readonly property var row: OverviewModel.row(root.area, foot, label, edge, Style.space(40))
    property real near: root.peeking ? 1 - root.peekedOut : 0
    Behavior on near {
      enabled: overlay.ready && !root.peekHeld
      NumberAnimation {
        duration: Style.duration(260)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
    property real rowShown: Math.max(0, root.chosen) + (root.peeking ? root.pulled : 0)
    Behavior on rowShown {
      enabled: !root.held && overlay.ready && overlay.near > 0
      NumberAnimation {
        duration: Style.duration(240)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    // Taking many pictures at once would hold up the zoom, so each frame takes
    // one, over again for every page.
    property int turn: 0
    onPageChanged: turn = 0
    onReadyChanged: turn = 0
    FrameAnimation {
      running: overlay.ready && root.out && overlay.turn < overlay.windowsOn(overlay.page)
      onTriggered: overlay.turn++
    }
    // The same for the page that fingers are pulling in.
    readonly property int pulledIn: page + (root.peeking ? 0 : Math.sign(root.pulled))
    property int pulledTurn: 0
    onPulledInChanged: pulledTurn = 0
    FrameAnimation {
      running: root.held && overlay.pulledIn !== overlay.page && overlay.pulledTurn < overlay.windowsOn(overlay.pulledIn)
      onTriggered: overlay.pulledTurn++
    }
    // And for the row, where those on either side may be of another page.
    readonly property int rowIn: root.chosen + Math.sign(root.pulled)
    property int rowTurn: 0
    onRowInChanged: rowTurn = 0
    FrameAnimation {
      running: overlay.ready && root.peeking && overlay.rowTurn < 3 * root.spaces.reduce(function(most, space) { return Math.max(most, space.windows.length) }, 0)
      onTriggered: overlay.rowTurn++
    }
    onNearChanged: if (near === 0) rowTurn = 0
    function windowsOn(page, before) {
      return root.spaces.reduce(function(sum, space, i) {
        var card = plan.cards[i]
        return card && card.page === page && (before === undefined || i < before) ? sum + space.windows.length : sum
      }, 0)
    }

    // Nothing moves, so there is time for new pictures.
    readonly property bool still: root.shown && root.out && zoom === 1 && !root.settling && pageShown === page && near === (root.peeking ? 1 : 0) && rowShown === root.chosen
    onStillChanged: root.takeTurn()
    Rectangle {
      width: 1
      height: 1
      color: "transparent"
      border.color: Util.alpha(Commons.Color.background, root.nudge ? 0.01 : 0.02)
    }

    readonly property color paper: Qt.tint(Commons.Color.background, Util.alpha(Commons.Color.foreground, 0.06))
    readonly property color outline: Qt.tint(Commons.Color.background, Util.alpha(Commons.Color.foreground, 0.2))

    function whole(at) { return zoom === 1 ? Math.round(at * devicePixelRatio) / devicePixelRatio : at }

    // Where a card is. At the desktop the one in focus fills the area and the
    // others are around it, as far out as that makes them.
    function cardAt(card) {
      var index = Math.max(0, root.indexOf(root.focusId)), focus = plan.cards[index]
      if (!focus) return { x: 0, y: 0, scale: 1 }
      function mixed(all, one) { return all + (one - all) * near }
      function xOf(card, index) { return mixed(card.x + (card.page - pageShown) * root.area.w, row.x + (index - rowShown) * row.step) }
      var x = xOf(card, card.index), y = mixed(card.y, row.y), scale = mixed(cardScale, row.scale)
      return {
        x: (x - xOf(focus, index)) / scale * (1 - zoom) + x * zoom,
        y: (y - mixed(focus.y, row.y)) / scale * (1 - zoom) + y * zoom,
        scale: 1 + (scale - 1) * zoom
      }
    }

    // Where one is once nothing moves.
    function restOf(index) {
      var card = plan.cards[index]
      return root.peeking ? { x: row.x + (index - root.chosen) * row.step, y: row.y, scale: row.scale }
        : { x: card.x + (card.page - page) * root.area.w, y: card.y, scale: plan.scale }
    }

    // When workspaces come and go the others make room.
    readonly property bool rearranging: ready && zoom === 1 && pageShown === page
    property real cardScale: plan.scale
    Behavior on cardScale { enabled: overlay.rearranging; Rearrange {} }

    Item {
      id: world
      x: root.area.x
      y: root.area.y
      width: root.area.w
      height: root.area.h
      // Until the bar and the dock are above it, their part of the screen is
      // left to them.
      clip: !root.focusFilled && (overlay.zoom === 0 || root.out && !overlay.raised)
      opacity: overlay.ready ? 1 : overlay.unseen

      Rectangle {
        anchors.fill: parent
        visible: !desktop.ready
        color: Commons.Color.background
      }

      // The cards lie on the desktop they came out of.
      Wallpaper {
        id: desktop
        slot: {
          var current = root.spaces[root.indexOf(root.currentId)]
          return current ? current.slot : 0
        }
      }

      // What a clear bar has behind it, which is under all this.
      EdgeMist {
        readonly property var bar: root.shell ? root.shell.bar : null
        readonly property real level: bar && bar.mistLevel || 0
        readonly property real depth: level > 0 && overlay.screen ? bar.mistDepthFor(overlay.screen) : 0
        visible: level > 0
        opacity: level
        tint: bar && level > 0 ? bar.background : "transparent"
        edge: bar && level > 0 ? bar.position : "top"
        x: (edge === "right" ? overlay.width - depth : 0) - root.area.x
        y: (edge === "bottom" ? overlay.height - depth : 0) - root.area.y
        width: vertical ? depth : overlay.width
        height: vertical ? overlay.height : depth
      }

      Repeater {
        model: ScriptModel {
          values: root.spaces
          objectProp: "id"
        }

        Item {
          id: card
          required property var modelData
          required property int index

          readonly property var spot: overlay.plan.cards[index] || { page: 0, x: 0, y: 0 }
          property real restX: spot.x
          property real restY: spot.y
          Behavior on restX { enabled: overlay.rearranging; Rearrange {} }
          Behavior on restY { enabled: overlay.rearranging; Rearrange {} }
          property real restIndex: index
          Behavior on restIndex { enabled: overlay.rearranging; Rearrange {} }
          readonly property var at: overlay.cardAt({ page: leaf, x: restX, y: restY, index: restIndex })
          readonly property bool without: root.finding && !root.matches.some(function(match) { return match.space === modelData.id })
          readonly property bool isNew: modelData.mode === ""
          readonly property bool isChosen: modelData.id === root.chosenId
          readonly property bool isFocus: modelData.id === root.focusId
          readonly property var layout: Commons.WorkspaceLayouts.all[modelData.mode] || null
          readonly property int leaf: overlay.plan.cards[index] ? overlay.plan.cards[index].page : 0
          readonly property bool onPage: isFocus && overlay.zoom < 1 || overlay.near < 1 && Math.abs(leaf - overlay.pageShown) < 1 || inRow
          readonly property bool inRow: overlay.near > 0 && Math.abs(restIndex - overlay.rowShown) < 2
          readonly property int before: overlay.plan.cards[index] ? overlay.windowsOn(overlay.plan.cards[index].page, index) : 0

          // The chosen one grows over the others.
          z: isFocus && overlay.zoom < 1 ? 3 : isChosen ? 2 : 1
          visible: onPage

          // How much it is the chosen one: that fades from card to card.
          property real chosenness: isChosen ? 1 : 0
          Behavior on chosenness {
            enabled: overlay.ready
            NumberAnimation {
              duration: Style.duration(card.isChosen ? 160 : 120)
              easing.type: Easing.Bezier
              easing.bezierCurve: Style.easeOut
            }
          }

          Rectangle {
            id: body
            // There is nothing around the desktop itself.
            readonly property real edge: overlay.edge * overlay.zoom
            x: overlay.whole(card.at.x) - edge
            y: overlay.whole(card.at.y) - edge
            width: overlay.whole(root.area.w * card.at.scale) + edge * 2
            height: overlay.whole(root.area.h * card.at.scale) + overlay.label * overlay.zoom + edge * 2
            radius: Style.cornerRadius
            color: overlay.paper
            border.width: 1
            border.color: overlay.outline

            Rectangle {
              anchors.fill: parent
              radius: parent.radius
              color: Util.alpha(Commons.Color.accent, 0.12)
              border.width: Style.space(3)
              border.color: Commons.Color.accent
              opacity: card.chosenness * overlay.zoom
            }
          }

          Item {
            id: picture
            x: card.at.x
            y: card.at.y
            width: root.area.w
            height: root.area.h
            scale: card.at.scale
            transformOrigin: Item.TopLeft
            clip: !(card.isFocus && overlay.zoom < 1 && root.filled(card.modelData.id))

            Rectangle {
              anchors.fill: parent
              visible: card.isNew || !paper.ready
              color: Commons.Color.background
            }

            Wallpaper {
              id: paper
              slot: card.modelData.slot
              opacity: card.isNew ? 0.35 * overlay.zoom + (1 - overlay.zoom) : 1
            }

            Repeater {
              model: ScriptModel {
                values: card.modelData.windows
                objectProp: "address"
              }

              WindowPicture {
                space: card
              }
            }

            Veil { on: card.without }
          }

          // The number, the layout and the apps, or what the window that was found
          // is called.
          Item {
            // Dozens of small pieces, so while nothing moves they are kept as one
            // picture. It is on whole pixels then, to be as sharp.
            layer.enabled: overlay.still
            x: overlay.whole(card.at.x)
            y: overlay.whole(card.at.y + root.area.h * card.at.scale) + overlay.edge
            width: root.area.w * card.at.scale
            height: overlay.line
            opacity: Math.max(overlay.unseen, overlay.zoom * 2 - 1)

            Rectangle {
              id: number
              width: Math.max(height, digits.implicitWidth + Style.space(10))
              height: overlay.line
              radius: Math.min(Style.space(4), Style.cornerRadius)
              readonly property bool current: card.modelData.id === root.currentId
              color: current ? Commons.Color.accent : Util.alpha(Commons.Color.foreground, 0.12)

              Text {
                id: digits
                anchors.centerIn: parent
                text: card.modelData.label
                textFormat: Text.PlainText
                color: number.current ? Commons.Color.background : Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }
            }

            Text {
              textFormat: Text.PlainText
              id: glyph
              visible: !card.isNew
              anchors.left: number.right
              anchors.leftMargin: Style.space(9)
              anchors.verticalCenter: number.verticalCenter
              text: card.layout ? card.layout.glyph : ""
              color: Commons.Color.foreground
              font.family: "reynard"
              font.pixelSize: Style.space(18)
            }

            Text {
              anchors.left: card.isNew ? number.right : glyph.right
              anchors.leftMargin: Style.space(8)
              anchors.right: apps.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: number.verticalCenter
              readonly property var handle: root.meant && root.meant.space === card.modelData.id ? root.handleOf(root.meant.address) : null
              text: handle && handle.title ? handle.title : card.isNew ? Commons.I18n.t("overview.empty") : card.layout ? card.layout.name : ""
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: Commons.Color.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            Row {
              id: apps
              anchors.right: parent.right
              anchors.verticalCenter: number.verticalCenter
              spacing: Style.space(6)

              Repeater {
                model: card.modelData.windows.slice(0, 7)

                AppIcon {
                  required property var modelData
                  address: modelData.address
                  size: Style.space(20)
                  marked: true
                }
              }

              Text {
                visible: card.modelData.windows.length > 7
                anchors.verticalCenter: parent.verticalCenter
                text: "+" + (card.modelData.windows.length - 7)
                textFormat: Text.PlainText
                color: Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }
            }
          }
        }
      }

      // What is typed, over the cards for as long as there is any.
      Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Style.space(14)
        z: 4
        width: Style.space(340)
        height: Style.space(36)
        radius: Style.cornerRadius
        opacity: overlay.zoom * shownness
        property real shownness: field.text !== "" ? 1 : 0
        Behavior on shownness { Fade {} }
        color: overlay.paper
        border.width: Style.space(2)
        border.color: Commons.Color.accent

        FilterInput {
          id: field
          anchors.left: parent.left
          anchors.leftMargin: Style.space(12)
          anchors.right: count.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          editable: true
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        Text {
          textFormat: Text.PlainText
          id: count
          anchors.right: parent.right
          anchors.rightMargin: Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          text: !root.finding ? "" : root.meant ? (Math.min(root.match, root.matches.length - 1) + 1) + " / " + root.matches.length : Commons.I18n.t("overview.none")
          color: Util.alpha(Commons.Color.foreground, 0.7)
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
      }

      // A window on its way to another workspace, or back to where it was.
      Item {
        id: carried
        z: 5
        property string address: ""
        // The workspace it was let go over.
        property int to: -1
        property point grip: Qt.point(0, 0)
        property var from: null
        property rect place: Qt.rect(0, 0, 0, 0)
        property bool home: false
        readonly property bool held: address !== "" && to < 0
        visible: address !== ""
        x: place.x
        y: place.y
        width: Math.max(1, place.width)
        height: Math.max(1, place.height)

        // Where it is among the cards, on the workspace it is meant to be on.
        readonly property var rest: {
          for (let i = 0; to >= 0 && i < root.spaces.length; i++) {
            const space = root.spaces[i], card = overlay.restOf(i)
            for (let j = 0; j < space.windows.length; j++) {
              if (space.id !== to || space.windows[j].address !== address) continue
              const at = OverviewModel.placed(space.windows[j], root.area, 1)
              return Qt.rect(card.x + at.x * card.scale, card.y + at.y * card.scale, at.w * card.scale, at.h * card.scale)
            }
          }
          return null
        }
        onRestChanged: if (rest) {
          flight.enabled = true
          place = rest
          home = true
        }
        Behavior on place {
          id: flight
          enabled: false
          PropertyAnimation {
            duration: Style.duration(200)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }
        // It stays until there is a picture of the window itself again.
        readonly property bool there: home && root.pictures.some(function(picture) { return picture.modelData.address === carried.address && picture.pictured })
        Timer {
          interval: Style.duration(200) + 30
          running: carried.there
          onTriggered: carried.drop()
        }
        Timer {
          interval: 1500
          running: carried.address !== "" && carried.to >= 0
          onTriggered: carried.drop()
        }

        function take(picture, x, y) {
          var at = picture.at, card = overlay.restOf(root.indexOf(picture.space.modelData.id)), scale = card.scale
          flight.enabled = false
          home = false
          to = -1
          from = picture.space.modelData
          place = Qt.rect(card.x + at.x * scale, card.y + at.y * scale, at.w * scale, at.h * scale)
          grip = Qt.point(x - place.x, y - place.y)
          address = picture.modelData.address
        }
        function carry(x, y) {
          place = Qt.rect(x - grip.x, y - grip.y, place.width, place.height)
        }
        function release(id) {
          if (id < 0 || id === from.id) to = from.id
          else {
            to = id
            root.dispatch("carry(\"0x" + address + "\", " + id + ")")
          }
        }
        function drop() {
          address = ""
          to = -1
          home = false
        }

        Rectangle {
          anchors.fill: parent
          visible: !likeness.hasContent
          color: Commons.Color.menu.background
        }
        Item {
          anchors.fill: parent
          clip: likeness.spills

          Likeness {
            id: likeness
            captureSource: carried.address !== "" ? root.handleOf(carried.address) : null
          }
        }
        Rectangle {
          anchors.fill: parent
          anchors.margins: -Style.space(2)
          radius: Style.cornerRadius > 0 ? Style.space(4) : 0
          color: "transparent"
          border.width: Style.space(2)
          border.color: Commons.Color.accent
        }
      }

      // Held at a side, it turns the page.
      Timer {
        interval: 500
        repeat: true
        readonly property int side: mouse.mouseX < Style.space(28) ? -1 : mouse.mouseX > root.area.w - Style.space(28) ? 1 : 0
        running: carried.held && side !== 0
        onTriggered: root.dispatch("turn_page(" + side + ")")
      }

      // A mark for each page. In the row each comes apart into those of its
      // workspaces.
      Rectangle {
        id: marks
        readonly property int size: Style.space(8)
        readonly property int longer: Style.space(24)
        readonly property int gap: Style.space(10)
        readonly property real near: overlay.near
        function ofPage(page) { return OverviewModel.mark(page, overlay.plan.pages, overlay.pageShown, size, longer, gap) }
        function ofSpace(index) { return OverviewModel.mark(index, root.spaces.length, overlay.rowShown, size, longer, gap) }
        function mixed(page, space) { return page + (space - page) * near }

        // A single page needs none.
        readonly property real shownness: overlay.plan.pages > 1 ? 1 : root.spaces.length > 1 ? near : 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Style.space(8)
        visible: shownness > 0
        width: mixed(ofPage(0).whole, ofSpace(0).whole) + Style.space(32)
        height: overlay.foot - Style.space(8)
        radius: Style.cornerRadius > 0 ? height / 2 : 0
        opacity: overlay.zoom * shownness
        scale: 0.6 + 0.4 * shownness
        color: overlay.paper
        border.width: 1
        border.color: overlay.outline
        z: 4

        Repeater {
          model: root.spaces.length

          Rectangle {
            id: dot
            required property int index
            readonly property int page: overlay.plan.cards[index] ? overlay.plan.cards[index].page : 0
            // The long one is wherever the pages are on their way, so it passes from
            // one to the next with them.
            readonly property var paged: marks.ofPage(page)
            readonly property var alone: marks.ofSpace(index)
            readonly property real lit: marks.mixed(paged.lit, alone.lit)
            readonly property bool wanted: root.spaces.some(function(space, i) {
              return (root.peeking ? i === dot.index : overlay.plan.cards[i] && overlay.plan.cards[i].page === dot.page)
                && space.windows.some(function(window) { return root.urgent(window.address) })
            })
            z: lit
            x: marks.width / 2 + marks.mixed(paged.x, alone.x)
            anchors.verticalCenter: parent.verticalCenter
            width: marks.mixed(paged.width, alone.width)
            height: marks.size
            radius: Style.cornerRadius > 0 ? height / 2 : 0
            scale: 0.75 + 0.25 * lit
            // Those of a page lie on each other, so none is see-through.
            color: wanted ? Commons.Color.urgent : Qt.tint(overlay.paper, Util.alpha(Commons.Color.foreground, 0.45 + 0.55 * lit))

            MouseArea {
              anchors.fill: parent
              anchors.margins: -Style.space(5)
              onClicked: root.dispatch(root.peeking ? "pick(" + root.spaces[dot.index].id + ", false)" : "turn_page(" + (dot.page - overlay.page) + ")")
            }
          }
        }
      }

      // The pointer chooses only once it has moved: it may be lying anywhere as
      // the cards come up under it.
      MouseArea {
        id: mouse
        anchors.fill: parent
        z: 3
        enabled: root.shown && root.out
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        property point start: Qt.point(-1, -1)
        property bool moved: false
        property real turned: 0
        onEnabledChanged: { start = Qt.point(-1, -1); moved = false; turned = 0 }

        function at(x, y) {
          var edge = overlay.edge
          for (let i = 0; i < overlay.plan.cards.length; i++) {
            const card = overlay.restOf(i)
            if (x >= card.x - edge && x < card.x + root.area.w * card.scale + edge
              && y >= card.y - edge && y < card.y + root.area.h * card.scale + overlay.label + edge) return i
          }
          return -1
        }

        // The topmost window there.
        function windowAt(index, x, y) {
          var space = root.spaces[index], card = overlay.restOf(index)
          var px = (x - card.x) / card.scale, py = (y - card.y) / card.scale
          for (let i = space.windows.length - 1; i >= 0; i--) {
            const window = Object.assign({}, space.windows[i], OverviewModel.placed(space.windows[i], root.area, 1), { address: space.windows[i].address })
            if (!window.behind && px >= window.x && px < window.x + window.w && py >= window.y - window.bar && py < window.y + window.h) return window.address
          }
          return ""
        }

        // The window that was pressed on, and whether it has been picked up.
        property string pressedOn: ""
        property bool carrying: false
        onPressed: function(event) {
          var index = at(event.x, event.y)
          carrying = false
          start = Qt.point(event.x, event.y)
          pressedOn = index >= 0 && overlay.zoom === 1 ? windowAt(index, event.x, event.y) : ""
        }
        onReleased: function(event) {
          if (carrying) carried.release(root.spaces[at(event.x, event.y)]?.id ?? -1)
          pressedOn = ""
        }
        onCanceled: {
          if (carrying) carried.release(-1)
          carrying = false
          pressedOn = ""
        }

        onPositionChanged: function(event) {
          if (start.x < 0) start = Qt.point(event.x, event.y)
          if (Math.abs(event.x - start.x) + Math.abs(event.y - start.y) > 6) moved = true
          if (pressedOn !== "" && !carrying && Math.abs(event.x - start.x) + Math.abs(event.y - start.y) > 8) {
            const picture = root.pictures.find(function(picture) { return picture.modelData.address === mouse.pressedOn })
            if (picture) {
              carrying = true
              carried.take(picture, start.x, start.y)
            } else pressedOn = ""
          }
          if (carrying) carried.carry(event.x, event.y)
          // In the row that would move them all from under it.
          var index = moved && overlay.zoom === 1 && !root.peeking ? at(event.x, event.y) : -1
          if (index >= 0 && index !== root.chosen) root.dispatch("pick(" + root.spaces[index].id + ", false)")
        }
        onClicked: function(event) {
          if (carrying) return carrying = false
          var index = at(event.x, event.y)
          if (index < 0) return root.dispatch("cancel()")
          if (root.peeking && index !== root.chosen) return root.dispatch("pick(" + root.spaces[index].id + ", false)")
          var address = windowAt(index, event.x, event.y)
          root.dispatch("pick(" + root.spaces[index].id + ", true" + (address ? ", \"0x" + address + "\"" : "") + ")")
        }
        onWheel: function(event) {
          turned += Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? event.angleDelta.x : event.angleDelta.y
          if (Math.abs(turned) < 120) return
          root.dispatch("turn_page(" + (turned < 0 ? 1 : -1) + ")")
          turned = 0
        }
      }
    }

    // Decoded once for all the cards, and before anything is seen of them.
    Wallpaper {
      id: wallpaper
      slot: 0
      visible: false
    }
  }

  // A picture of a window. One from before the window changed its shape fills it
  // all the same, until there is another.
  component Likeness: ScreencopyView {
    readonly property real cover: sourceSize.width > 0 && sourceSize.height > 0 ? Math.max(parent.width / sourceSize.width, parent.height / sourceSize.height) : 0
    readonly property bool spills: cover > 0 && Math.abs(parent.width / sourceSize.width - parent.height / sourceSize.height) > cover * 0.02
    width: spills ? sourceSize.width * cover : parent.width
    height: spills ? sourceSize.height * cover : parent.height
  }

  // Over what isn't looked for.
  component Veil: Rectangle {
    property bool on: false
    anchors.fill: parent
    color: overlay.paper
    opacity: on ? 0.72 : 0
    visible: opacity > 0
    Behavior on opacity { Fade {} }
  }

  component Fade: NumberAnimation {
    duration: Style.duration(140)
    easing.type: Easing.Bezier
    easing.bezierCurve: Style.easeOut
  }

  component Rearrange: NumberAnimation {
    duration: Style.duration(200)
    easing.type: Easing.Bezier
    easing.bezierCurve: Style.easeOut
  }

  function toplevelOf(address) {
    var all = Hyprland.toplevels.values
    for (let i = 0; i < all.length; i++)
      if (String(all[i].address).replace(/^0x/, "") === address) return all[i]
    return null
  }

  function handleOf(address) {
    var toplevel = toplevelOf(address)
    return toplevel ? toplevel.wayland : null
  }

  function urgent(address) {
    var toplevel = toplevelOf(address)
    return !!toplevel && toplevel.urgent
  }

  component AppIcon: MatchedIcon {
    id: icon
    property string address: ""
    property real size: Style.space(20)
    // With a dot while the app wants something.
    property bool marked: false
    readonly property var handle: root.handleOf(address)
    readonly property var entry: handle && root.dock ? root.dock.entryForAppId(handle.appId) : null
    readonly property var app: handle ? { key: entry ? entry.id : handle.appId } : null
    width: size
    height: size
    side: 48
    source: app && root.dock ? root.dock.iconFor(app) : ""
    matched: !!app && !!root.dock && root.dock.iconMatchedFor(app)
    matcher: root.dock && root.dock.appLibrary ? root.dock.appLibrary.iconMatcher : null

    Rectangle {
      visible: icon.marked && root.urgent(icon.address)
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: -Style.space(2)
      width: Style.space(8)
      height: width
      radius: width / 2
      color: Commons.Color.urgent
    }
  }

  // The desktop's wallpaper as it lies behind the area, or the workspace's own.
  component Wallpaper: BackgroundMedia {
    property int slot: 0
    readonly property var panel: root.background && overlay.screen ? root.background.panelForScreen(overlay.screen) : null
    readonly property var own: root.background ? root.background.workspaceWallpapers : ({})
    readonly property string ownPath: own[slot] || ""
    readonly property string wanted: ownPath || (root.background ? root.background.displayedBackground || root.background.currentBackground || "" : "")
    readonly property bool settled: ready || failed || video || path === ""
    x: -root.area.x
    y: -root.area.y
    width: overlay.width
    height: overlay.height
    // Pelt plays the videos, so here there is a still of one.
    path: !root.shown ? "" : Util.isVideoPath(wanted) ? root.stills[wanted] || "" : wanted
    version: ownPath || !root.background ? 0 : root.background.reloadVersion
    cached: true
    constrainDecode: true
    decodeSize: ownPath ? Qt.size(Math.ceil(overlay.width * overlay.devicePixelRatio), Math.ceil(overlay.height * overlay.devicePixelRatio))
      : panel ? panel.decodeSize(path) : Qt.size(0, 0)
  }

  component WindowPicture: Item {
    id: window
    required property var modelData
    required property int index
    required property var space
    readonly property var handle: root.handleOf(modelData.address)
    // The border keeps its width on the screen as the card gets smaller.
    readonly property real thin: 1 / Math.max(0.01, space.at.scale)
    readonly property int bar: modelData.bar
    // One under another gets a single picture, for what is above may be see-through,
    // and nothing waits for it.
    readonly property bool buried: OverviewModel.buried(space.modelData.windows, index, root.area)
    readonly property bool seen: visible && !buried && space.onPage
    property bool stale: false
    property real taken: 0
    function take() { view.captureFrame() }
    onSeenChanged: {
      root.pictures = seen ? root.pictures.concat([window]) : root.pictures.filter(function(picture) { return picture !== window })
      root.watchLater()
    }
    Component.onDestruction: {
      window.count(false)
      root.pictures = root.pictures.filter(function(picture) { return picture !== window })
    }
    readonly property bool active: space.modelData.id === root.currentId && ToplevelManager.activeToplevel === handle && !!handle

    // Scrolling, Atlas and Canvas have windows beyond the edges, which no picture
    // can be taken of either.
    visible: !modelData.behind && OverviewModel.within(modelData, root.area)
    readonly property var at: OverviewModel.placed(modelData, root.area, space.isFocus ? overlay.zoom : 1)
    readonly property bool pictured: view.hasContent
    onModelDataChanged: if (size !== modelData.w + "x" + modelData.h) {
      stale = size !== ""
      size = modelData.w + "x" + modelData.h
    }
    property string size: ""
    x: at.x
    y: at.y
    width: at.w
    height: at.h
    // What isn't looked for steps back, and one picked up leaves its place.
    readonly property bool isMeant: !!root.meant && root.meant.address === modelData.address
    opacity: carried.address !== modelData.address ? 1 : carried.held ? 0.3 : 0

    // Until its picture is there, or can't be taken.
    Rectangle {
      anchors.fill: parent
      visible: !view.hasContent
      color: Commons.Color.menu.background

      // Icons can be costly to draw, and nearly every window has its picture
      // before this would be seen.
      Loader {
        anchors.centerIn: parent
        active: !view.hasContent && retry.tries > 0
        sourceComponent: AppIcon {
          address: window.modelData.address
          size: Math.min(window.width, window.height) / 3
          side: 128
        }
      }
    }

    Item {
      anchors.fill: parent
      clip: view.spills

      Likeness {
        id: view
        // The desktop's own windows first, then the others.
        readonly property bool due: overlay.backingWindowVisible && (window.space.isFocus && !window.buried || overlay.ready && ((window.space.leaf === overlay.page ? overlay.turn : overlay.pulledTurn) > window.space.before + window.index || window.space.inRow && overlay.rowTurn > window.index * 3 + Math.abs(window.space.index - root.chosen))) && window.space.onPage && window.visible
        captureSource: window.handle && !retry.pausing && (taken || due && !root.settling) ? window.handle : null
        property bool taken: false
        onHasContentChanged: if (hasContent) Qt.callLater(function() { view.taken = true })
      }
    }

    readonly property bool holding: !overlay.ready && space.isFocus && visible && !buried && !!handle && !view.hasContent
    property bool counted: false
    function count(now) {
      if (now === counted) return
      counted = now
      overlay.waiting += now ? 1 : -1
    }
    onHoldingChanged: window.count(holding)
    Component.onCompleted: window.count(holding)

    // One taken of a window still changing its size fails.
    Timer {
      id: retry
      property bool pausing: false
      property int tries: 0
      interval: pausing ? 1 : 200
      repeat: true
      running: root.shown && view.due && !!window.handle && !root.settling && (pausing || !view.hasContent && tries < 5)
      onTriggered: {
        if (!pausing) tries++
        pausing = !pausing
      }
    }

    Loader {
      active: window.bar > 0
      y: -height
      width: parent.width
      height: window.bar
      sourceComponent: titlebar
    }

    Component {
      id: titlebar

      Rectangle {
        id: bar
        readonly property var tabs: OverviewModel.tabs(window.space.modelData.windows, window.modelData)
        color: Qt.tint(Commons.Color.background, Util.alpha(Commons.Color.foreground, 0.08))

        Repeater {
          model: bar.tabs.length > 1 ? bar.tabs : [window.modelData]

          Rectangle {
            id: tab
            required property var modelData
            required property int index
            readonly property bool front: modelData.address === window.modelData.address
            readonly property var handle: root.handleOf(modelData.address)
            readonly property real share: bar.width / Math.max(1, bar.tabs.length)
            x: index * share
            width: share
            height: bar.height
            color: bar.tabs.length > 1 && front ? Util.alpha(Commons.Color.foreground, 0.12) : "transparent"

            AppIcon {
              id: tabIcon
              x: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              address: tab.modelData.address
              size: parent.height * 0.55
            }

            Text {
              anchors.left: tabIcon.right
              anchors.leftMargin: Style.space(8)
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
              text: tab.handle ? tab.handle.title : ""
              textFormat: Text.PlainText
              color: Util.alpha(Commons.Color.foreground, tab.front ? 1 : 0.6)
              font.family: Style.font.family
              font.pixelSize: Style.space(12)
            }
          }
        }
      }
    }

    Rectangle {
      readonly property int line: root.borderSize > 0 ? Math.round(root.borderSize + (Math.max(root.borderSize, 1.3 * window.thin) - root.borderSize) * overlay.zoom) : 0
      x: -line
      y: -line - window.bar
      width: parent.width + line * 2
      height: parent.height + window.bar + line * 2
      radius: Style.cornerRadius > 0 ? Style.cornerRadius + line : 0
      color: "transparent"
      border.width: line
      border.color: window.active ? root.activeBorder : root.inactiveBorder
    }

    Veil {
      anchors.topMargin: -window.bar
      on: root.finding && !window.space.without && !root.matches.some(function(match) { return match.address === window.modelData.address })
    }

    // The one that is meant, of those found.
    Rectangle {
      readonly property real line: Style.space(3) * window.thin
      anchors.fill: parent
      anchors.margins: -line
      anchors.topMargin: -line - window.bar
      radius: Style.cornerRadius > 0 ? Style.cornerRadius + line : 0
      color: "transparent"
      border.width: line
      border.color: Commons.Color.accent
      opacity: window.isMeant ? 1 : 0
      visible: opacity > 0
      Behavior on opacity { Fade {} }
    }
  }
}
