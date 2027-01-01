import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "qml"
import Den 1.0

ApplicationWindow {
    id: win
    width: 1000
    height: 720
    minimumWidth: 760
    minimumHeight: 520
    visible: true
    title: qsTr("Settings")
    color: ui.bg
    font.family: ui.font
    font.pixelSize: ui.body

    Material.theme: theme.dark ? Material.Dark : Material.Light
    Material.accent: theme.accent
    Material.background: ui.bg
    Material.foreground: ui.fg
    Material.roundedScale: theme.radius

    // Colors, type, and spacing, taken from the Reynard shell's own design
    // tokens (shell/Commons/Style.qml) and the current theme, so the window
    // looks like the shell's Wi-Fi and Bluetooth panels.
    QtObject {
        id: ui
        readonly property var c: theme.colors
        readonly property color fg: c.foreground || (theme.dark ? "#cacccc" : "#2e3440")
        readonly property color bg: c.background || (theme.dark ? "#101315" : "#eff1f5")
        readonly property color accent: theme.accent
        readonly property color urgent: c.red || "#a55555"
        readonly property color muted: Qt.darker(fg, theme.dark ? 1.4 : 0.7)
        readonly property color muted2: Qt.darker(fg, theme.dark ? 1.5 : 0.65)
        readonly property color normalFill: alpha(fg, 0.04)
        readonly property color hoverFill: alpha(fg, 0.08)
        readonly property color selectedFill: alpha(fg, 0.18)
        readonly property color pressedFill: alpha(fg, 0.22)
        readonly property color normalBorder: alpha(fg, 0.4)
        readonly property color separator: alpha(fg, 0.12)
        function alpha(color, a) { return Qt.rgba(color.r, color.g, color.b, a) }

        readonly property string font: theme.fontFamily
        readonly property string iconFont: "JetBrainsMono Nerd Font"
        // The shell's type scale, anchored at its 12px base and following
        // the text size picked in Reynard.
        readonly property real scale: theme.textSize / 12
        function s(px) { return Math.round(px * scale) }
        // Every animation runs for this long, so none do with animations off.
        function duration(ms) { return theme.reduceMotion ? 0 : ms }
        // A time as the bar's clock writes it. Qt has no ISO week, so "ww" is
        // filled in first: the week is the one its Thursday falls in.
        function clock(date, format) {
            const day = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()))
            day.setUTCDate(day.getUTCDate() + 4 - (day.getUTCDay() || 7))
            const week = Math.ceil(((day - Date.UTC(day.getUTCFullYear(), 0, 1)) / 86400000 + 1) / 7)
            return Qt.locale().toString(date, format.replace(/ww/g, String(week).padStart(2, "0")))
        }
        // How long dialogs and menus take to open and close, and the size they
        // grow from, the same as in the shell and every Reynard app.
        readonly property int openDuration: theme.openDuration
        readonly property int closeDuration: theme.closeDuration
        readonly property real closedScale: theme.closedScale
        readonly property int caption: Math.round(theme.textSize * 0.833)
        readonly property int small: Math.round(theme.textSize * 0.917)
        readonly property int body: theme.textSize
        readonly property int title: Math.round(theme.textSize * 1.167)
        readonly property int heading: Math.round(theme.textSize * 1.333)
        readonly property int display: theme.textSize * 2
        readonly property int icon: title
        readonly property int controlHeight: s(28)
        readonly property int rowHeight: s(36)
    }

    readonly property var caps: backend.lists.capabilities || ({})

    // The sidebar, by purpose: network, system, the assistant and
    // agents, personalization, desktop, devices, then privacy & security. A hairline separates each group.
    readonly property var panes: [
        { id: "wifi", group: 0, title: qsTr("Wi-Fi"), glyph: "\u{F05A9}", show: caps.wifi !== false,
          keywords: qsTr("network internet wireless password") },
        { id: "ethernet", group: 0, title: qsTr("Ethernet"), glyph: "\u{F0200}", show: caps.ethernet === true,
          keywords: qsTr("network wired ethernet cable lan dhcp static ip dns speed test") },
        { id: "bluetooth", group: 0, title: qsTr("Bluetooth"), glyph: "\u{F00AF}", show: caps.bluetooth !== false,
          keywords: qsTr("headphones speaker mouse pair devices") },
        { id: "vpn", group: 0, title: qsTr("VPN"), glyph: "\u{F0582}", show: true,
          keywords: qsTr("vpn tailscale wireguard openvpn private network tunnel") },
        { id: "firewall", group: 0, title: qsTr("Firewall"), glyph: "\u{F0498}", show: true,
          keywords: qsTr("firewall firewalld ports block allow incoming security") },
        { id: "general", group: 1, title: qsTr("General"), glyph: "\u{F0493}", show: true,
          keywords: qsTr("about update region formats edition date time zone clock default apps browser terminal editor name web apps file types backup export import") },
        { id: "notifications", group: 1, title: qsTr("Notifications"), glyph: "\u{F009A}", show: true,
          keywords: qsTr("do not disturb focus alerts") },
        { id: "power", group: 1, title: caps.battery ? qsTr("Battery") : qsTr("Power"), glyph: caps.battery ? "\u{F0079}" : "\u{F0241}",
          show: true, keywords: qsTr("battery charge limit health power profile performance energy suspend") },
        { id: "storage", group: 1, title: qsTr("Storage"), glyph: "\u{F02CA}", show: true,
          keywords: qsTr("storage disk space free full folders") },
        { id: "software", group: 1, title: qsTr("Apps"), glyph: "\u{F003B}", show: true,
          keywords: qsTr("apps install remove uninstall software packages cli browser editor terminal gaming steam development ai coding agents appimage appimages") },
        { id: "defaults", group: 1, title: qsTr("Default Apps"), glyph: "\u{F0A49}", show: true,
          keywords: qsTr("default browser terminal shell zsh bash fish nushell editor coding agent file manager types open with quake console") },
        { id: "startup", group: 1, title: qsTr("Startup"), glyph: "\u{F0459}", show: true,
          keywords: qsTr("startup autostart login items session restore reopen last apps commands windows continue") },
        { id: "backstage", group: 1, title: qsTr("Backstage"), glyph: "\u{F205B}", glyphFamily: "reynard", show: true,
          keywords: qsTr("backstage background apps hidden pause freeze suspend slow down app nap efficiency battery processor cpu cores memory ram limit priority park") },
        { id: "plugins", group: 1, title: qsTr("Plugins"), glyph: "\u{F0431}", show: true,
          keywords: qsTr("plugins extensions widgets enable disable update install") },
        { id: "jill", group: 2, title: qsTr("Jill"), glyph: "\u{F2045}", glyphFamily: "reynard", show: true,
          keywords: qsTr("jill assistant ai copilot voice screen supertonic hazel ivy juniper willow olive experimental") },
        { id: "dictation", group: 2, title: qsTr("Dictation"), glyph: "\u{F036C}", show: true,
          keywords: qsTr("dictation voice speech to text voxtype microphone talk type model language parakeet cohere whisper music pause names words spelling vocabulary") },
        { id: "agents", group: 2, title: qsTr("Agents"), glyph: "\u{F06A9}", show: true,
          keywords: qsTr("agents claude codex grok gemini antigravity subscriptions accounts usage instructions ai") },
        { id: "appearance", group: 3, title: qsTr("Appearance"), glyph: "\u{F03D8}", show: true,
          keywords: qsTr("theme icons icon sets motion and dark light color font text size corners transparency opacity blur animations speed motion") },
        { id: "wallpaper", group: 3, title: qsTr("Wallpaper"), glyph: "\u{F02E9}", show: true,
          keywords: qsTr("background backgrounds wallpapers install add manage desktop picture image video loop loops intro intros") },
        { id: "fonts", group: 3, title: qsTr("Fonts"), glyph: "\u{F06D6}", show: true,
          keywords: qsTr("font fonts monospace text size install cjk chinese japanese korean") },
        { id: "dock", group: 4, title: qsTr("Dock & Launcher"), glyph: "\u{F10A9}", show: true,
          keywords: qsTr("dock app launcher pinned apps recent categories visibility background magnification badges trash") },
        { id: "bar", group: 4, title: qsTr("Bar"), glyph: "\u{F1513}", show: true,
          keywords: qsTr("bar menu top panel widgets arrange order clock tray position height opacity weather indicators") },
        { id: "menu", group: 4, title: qsTr("Reynard Menu"), glyph: "\u{F035C}", show: true,
          keywords: qsTr("reynard menu hide items sections launcher entries") },
        { id: "desktop", group: 4, title: qsTr("Windows"), glyph: "\u{F05B2}", show: true,
          keywords: qsTr("windows workspaces gaps borders layout tiling floating focus pointer full screen resize columns desktop") },
        { id: "displays", group: 5, title: qsTr("Displays"), glyph: "\u{F0379}", show: true,
          keywords: qsTr("monitor resolution refresh rate scale night shift brightness rotation") },
        { id: "sound", group: 5, title: qsTr("Sound"), glyph: "\u{F057E}", show: true,
          keywords: qsTr("volume output input microphone speakers headphones mute tuning mv7 shure") },
        { id: "camera", group: 5, title: qsTr("Camera"), glyph: "\u{F0100}", show: caps.camera === true,
          keywords: qsTr("camera webcam video privacy tuning brightness contrast saturation warmth") },
        { id: "keyboard", group: 5, title: qsTr("Keyboard"), glyph: "\u{F030C}", show: true,
          keywords: qsTr("layout input sources repeat caps lock compose top row function media keys shortcuts keybindings") },
        { id: "pointer", group: 5, title: caps.touchpad ? qsTr("Mouse & Trackpad") : qsTr("Mouse"), glyph: "\u{F037D}",
          show: true, keywords: qsTr("mouse trackpad touchpad scroll speed tap click gestures") },
        { id: "printers", group: 5, title: qsTr("Printers"), glyph: "\u{F042A}", show: true,
          keywords: qsTr("printer print cups test page scanner") },
        { id: "users", group: 6, title: qsTr("Users"), glyph: "\u{F000E}", show: true,
          keywords: qsTr("users accounts people family add delete administrator admin switch user password name") },
        { id: "lock", group: 6, title: qsTr("Lock Screen"), glyph: "\u{F033E}", show: true,
          keywords: qsTr("idle screensaver screensavers choose install remove branding art lock sleep awake") },
        { id: "security", group: 6, title: qsTr("Login & Security"), glyph: "\u{F0237}", show: true,
          keywords: qsTr("password passwordless automatic login autologin drive unlock pin secure boot tpm fingerprint security key ssh github encryption") },
    ]

    function paneById(id) { return panes.find(p => p.id === id) }

    // The pages inside panes, so searching finds them too: "agent" lists
    // General › Default Apps under General, and opens it.
    readonly property var subPages: [
        { pane: "general", page: "GeneralAbout", title: qsTr("About"), glyph: "\u{F02FC}",
          keywords: qsTr("computer name hostname model processor memory graphics disk version") },
        { pane: "general", page: "GeneralUpdate", title: qsTr("Software Update"), glyph: "\u{F06B0}",
          keywords: qsTr("update upgrade channel firmware themes icons games clock sync") },
        { pane: "general", page: "GeneralRegion", title: qsTr("Region"), glyph: "\u{F05CA}",
          keywords: qsTr("region formats units language edition china global keyboard input methods") },
        { pane: "general", page: "GeneralDateTime", title: qsTr("Date & Time"), glyph: "\u{F0954}",
          keywords: qsTr("date time zone timezone clock 24-hour format automatic") },
        { pane: "software", page: "SoftwareWebApps", title: qsTr("Web Apps"), glyph: "\u{F059F}",
          keywords: qsTr("web apps websites sites") },
        { pane: "general", page: "GeneralHooks", title: qsTr("Hooks"), glyph: "\u{F0BA3}",
          keywords: qsTr("hooks scripts run after update theme font boot battery") },
        { pane: "general", page: "GeneralTroubleshooting", title: qsTr("Troubleshooting"), glyph: "\u{F0BC6}",
          keywords: qsTr("restart reset refresh configs dock browser hardware check rollcall bios uefi") },
        { pane: "general", page: "GeneralSync", title: qsTr("Sync"), glyph: "\u{F04E6}",
          keywords: qsTr("sync github repository backup another computer dotfiles packages apps restore") },
        { pane: "general", page: "GeneralSettingsApp", title: qsTr("Changes & Backup"), glyph: "\u{F006F}",
          keywords: qsTr("changes backup export import reset settings shortcut") },
        { pane: "appearance", page: "AppearanceThemes", title: qsTr("Themes"), glyph: "\u{F03D8}",
          keywords: qsTr("themes install update remove manage git gallery") },
        { pane: "appearance", page: "AppearanceIcons", title: qsTr("Icon Sets"), glyph: "\u{F0831}",
          keywords: qsTr("icons icon sets install update remove manage papercraft arcade original match recolor recolour theme experimental") },
        { pane: "appearance", page: "AppearanceCursors", title: qsTr("Mouse Cursors"), glyph: "\u{F01C0}",
          keywords: qsTr("mouse cursor cursors pointer kite adwaita shake find big enlarge tilt rotate stretch") },
        { pane: "users", page: "UsersStandard", title: qsTr("Standard Accounts"), glyph: "\u{F0849}",
          keywords: qsTr("permissions rights parental control allow restrict normal users") },
        { pane: "security", page: "SecurityFace", title: qsTr("Face"), glyph: "\u{F205D}", glyphFamily: "reynard",
          keywords: qsTr("face unlock recognition camera webcam infrared poker face windows hello look") },
        { pane: "desktop", page: "DesktopRules", title: qsTr("Window Rules"), glyph: "\u{F05B2}",
          keywords: qsTr("window rules floating workspace size app") },
        { pane: "desktop", page: "DesktopWorkspaces", title: qsTr("Workspaces"), glyph: "\u{F0A07}",
          keywords: qsTr("workspaces number count layout wallpaper background") },
        { pane: "keyboard", page: "KeyboardShortcuts", title: qsTr("Keyboard Shortcuts"), glyph: "\u{F030C}",
          keywords: qsTr("shortcuts keybindings bindings hotkeys keys") },
    ]

    property string query: ""
    readonly property string needle: query.trim().toLowerCase()
    function found(text) { return text.toLowerCase().indexOf(needle) >= 0 }
    // What the Apps pane offers, once someone searches, so "steam" finds it.
    onNeedleChanged: {
        if (needle.length < 2) return
        if (!backend.lists.software) backend.load("software")
        if (!backend.lists.appimages) backend.load("appimages")
    }
    readonly property var apps: (backend.lists.software || []).filter(i => i.category !== "tools")
    readonly property var appImages: (backend.lists.appimages || []).filter(a => a.location !== "downloads")

    // "pane/page#label" as its place and its label.
    function splitTarget(target) {
        const at = target.indexOf("#")
        return at < 0 ? [target, ""] : [target.slice(0, at), target.slice(at + 1)]
    }
    // The sidebar: every pane, or while searching, whatever matches in all of
    // Settings, best first, then the apps of that name.
    readonly property bool searching: needle.length > 0
    readonly property var visiblePanes: {
        if (!searching) return panes.filter(p => p.show)
        const hits = backend.search(needle).map(e => {
            const [place, anchor] = splitTarget(e.target)
            const sp = subPages.find(s => s.pane + "/" + pageSlug(s) === place)
            return { id: e.pane, title: e.label, glyph: e.icon, glyphFamily: e.iconFont, detail: e.path,
                     page: sp ? sp.page : "", pageTitle: sp ? sp.title : "", anchor: anchor || "" }
        })
        if (needle.length < 2) return hits
        const appsPane = (paneById("software") || {}).title || ""
        return hits
            .concat(apps.filter(a => found(a.label + " " + a.key + " " + (a.package || ""))).slice(0, 8)
                .map(a => ({ id: "software", title: a.label, glyph: a.icon, glyphFamily: a.iconFont, detail: appsPane, page: "", anchor: "" })))
            .concat(appImages.filter(a => found(a.name)).slice(0, 8)
                .map(a => ({ id: "software", title: a.name, glyph: a.icon ? "" : "\u{F03D7}", detail: appsPane,
                             iconSource: a.icon ? "file://" + a.icon : "", page: "", anchor: "" })))
    }
    // The result Enter opens, moved with Up and Down.
    property int hit: 0
    onVisiblePanesChanged: hit = 0
    // Opens a pane, or a search result, from the sidebar.
    function open(entry) {
        if (!entry) return
        if (entry.page) { subParams = {}; go(entry.id, entry.page, entry.pageTitle) }
        else go(entry.id)
        show(entry.anchor || "")
    }
    // The label to point out on the page that is open: its row, or section, is
    // outlined and scrolled to, for a moment.
    property string anchor: ""
    function show(label) {
        anchor = ""
        anchor = label
        anchorEnds.stop()
    }
    Timer { id: anchorEnds; interval: 4000; onTriggered: win.anchor = "" }

    // Where we are: a pane, and optionally a page inside it (General > About).
    property string pane: "wifi"
    property string sub: ""
    property string subTitle: ""
    // What a sub-page was opened for (Settings > Choose Keys opens Shortcuts
    // ready to add one for Settings).
    property var subParams: ({})
    property var backStack: []
    property var forwardStack: []

    // Where the page was scrolled, so going back returns there.
    function here() {
        const y = pageLoader.item && pageLoader.item.flick ? pageLoader.item.flick.contentY : 0
        return { pane: pane, sub: sub, subTitle: subTitle, y: y, params: subParams }
    }
    property real pendingY: 0
    function go(paneId, subPage, subPageTitle, record, y) {
        if (paneId === pane && (subPage || "") === sub)
            return
        if (record !== false) {
            backStack = backStack.concat([here()])
            forwardStack = []
        }
        pendingY = y || 0
        anchor = ""
        pane = paneId
        sub = subPage || ""
        subTitle = subPageTitle || ""
    }
    function revealRow(row) {
        if (anchorEnds.running || anchor.length === 0 || !row.visible || !pageLoader.item || !pageLoader.item.reveal)
            return
        anchorEnds.restart()
        pageLoader.item.reveal(row)
    }

    function openSub(page, pageTitle, params) {
        subParams = params || {}
        // The same page for something else (another widget's options).
        if (page === sub) { subTitle = pageTitle; return }
        go(pane, page, pageTitle)
    }
    function back() {
        if (backStack.length === 0) return
        const to = backStack[backStack.length - 1]
        forwardStack = forwardStack.concat([here()])
        backStack = backStack.slice(0, -1)
        subParams = to.params || {}
        go(to.pane, to.sub, to.subTitle, false, to.y)
    }
    function forward() {
        if (forwardStack.length === 0) return
        const to = forwardStack[forwardStack.length - 1]
        backStack = backStack.concat([here()])
        forwardStack = forwardStack.slice(0, -1)
        subParams = to.params || {}
        go(to.pane, to.sub, to.subTitle, false, to.y)
    }

    // A page's short name in links: its component name without the pane's
    // (GeneralDateTime is general/datetime, KeyboardShortcuts is keyboard/shortcuts).
    function pageSlug(sp) {
        const prefix = sp.pane.toLowerCase()
        const name = sp.page.toLowerCase()
        return name.indexOf(prefix) === 0 && name.length > prefix.length ? name.slice(prefix.length) : name
    }
    // Opens what `den open <pane>[/<page>][#<label>]` names, from the command
    // line or from another launch while this window is open. Anything it
    // doesn't know opens the pane, or leaves the window where it is.
    function openTarget(target, record) {
        const [place, label] = splitTarget(String(target || "").trim())
        const parts = place.toLowerCase().split("/")
        const paneId = parts[0]
        if (!paneId || !paneById(paneId))
            return
        const sp = parts[1] ? subPages.find(s => s.pane === paneId
                                                && (pageSlug(s) === parts[1] || s.page.toLowerCase() === parts[1])) : null
        // A fresh look, not the search that was typed in the window before.
        if (search.text.length > 0) search.text = ""
        if (sp) { subParams = {}; go(paneId, sp.page, sp.title, record) }
        else go(paneId, "", "", record)
        show(label || "")
    }

    Connections {
        target: backend
        function onOpenRequested(target) { win.openTarget(target) }
    }

    Component.onCompleted: {
        backend.load("capabilities")
        // Where the window opens isn't somewhere to go back to.
        openTarget(initialPane, false)
    }

    property bool helpVisible: false

    function typing() {
        const item = win.activeFocusItem
        return item && (item instanceof TextInput || item instanceof TextEdit) && !item.readOnly
    }

    Shortcut { sequence: "?"; context: Qt.ApplicationShortcut; onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequences: ["Q", StandardKey.Quit]; context: Qt.ApplicationShortcut; onActivated: Qt.quit() }
    Shortcut { sequences: [StandardKey.Find, "/"]; context: Qt.ApplicationShortcut; onActivated: { search.forceActiveFocus(); search.selectAll() } }
    Shortcut { sequences: [StandardKey.Undo]; context: Qt.ApplicationShortcut; enabled: !win.typing(); onActivated: backend.undo() }
    Shortcut { sequences: [StandardKey.Redo, "Ctrl+Shift+Z"]; context: Qt.ApplicationShortcut; enabled: !win.typing(); onActivated: backend.redo() }
    Shortcut { sequences: ["Alt+Left", "Ctrl+["]; context: Qt.ApplicationShortcut; onActivated: win.back() }
    Shortcut { sequences: ["Alt+Right", "Ctrl+]"]; context: Qt.ApplicationShortcut; onActivated: win.forward() }
    Shortcut { sequence: "Ctrl+E"; context: Qt.ApplicationShortcut; onActivated: if (pageLoader.item && pageLoader.item.openConfig) pageLoader.item.openConfig() }
    Shortcut { sequences: ["Ctrl+R", "F5"]; context: Qt.ApplicationShortcut; onActivated: { if (pageLoader.item) pageLoader.item.reload(); backend.load("capabilities") } }
    // Off while the keyboard is in a dialog or menu, which Escape closes: an
    // application shortcut would take the key first.
    readonly property bool popupFocused: {
        for (let p = win.activeFocusItem; p; p = p.parent) if (p === win.Overlay.overlay) return true
        return false
    }
    Shortcut {
        sequence: "Escape"
        enabled: !win.popupFocused
        context: Qt.ApplicationShortcut
        onActivated: {
            if (win.helpVisible) win.helpVisible = false
            else if (win.query.length > 0) { search.text = ""; sidebar.forceActiveFocus() }
            else if (win.sub.length > 0) win.back()
        }
    }
    Shortcut { sequence: "Ctrl+Down"; context: Qt.ApplicationShortcut; onActivated: sidebar.step(1) }
    Shortcut { sequence: "Ctrl+Up"; context: Qt.ApplicationShortcut; onActivated: sidebar.step(-1) }

    Item {
        anchors.fill: parent

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ---- Sidebar ------------------------------------------------------
            Rectangle {
                Layout.fillHeight: true
                // Narrower in a narrow window, so the page keeps its room.
                Layout.preferredWidth: Math.round(Math.min(ui.s(220), Math.max(ui.s(150), win.width * 0.28)))
                color: ui.bg

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: ui.s(12)
                    anchors.topMargin: ui.s(14)
                    spacing: ui.s(10)

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: search.implicitHeight
                        DenField {
                            id: search
                            anchors.left: parent.left
                            anchors.right: parent.right
                            // The sidebar's search stands a little taller
                            // than the fields in a page.
                            implicitHeight: ui.controlHeight + ui.s(4)
                            // Room for the search glyph on both sides, so it
                            // clears the text in either reading direction.
                            leftPadding: ui.s(18) + searchGlyph.width
                            rightPadding: ui.s(18) + searchGlyph.width
                            placeholderText: qsTr("Search")
                            onTextChanged: win.query = text
                            Keys.onDownPressed: if (win.searching) sidebar.step(1); else sidebar.forceActiveFocus()
                            Keys.onUpPressed: if (win.searching) sidebar.step(-1)
                            Keys.onReturnPressed: if (win.searching) win.open(win.visiblePanes[win.hit])
                            Keys.onEnterPressed: if (win.searching) win.open(win.visiblePanes[win.hit])
                            Accessible.name: qsTr("Search settings")
                        }
                        PaneIcon {
                            id: searchGlyph
                            glyph: "\u{F0349}"
                            tint: ui.muted
                            size: ui.body
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: ui.s(10)
                        }
                    }

                    ListView {
                        id: sidebar
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        focus: true
                        model: win.visiblePanes
                        currentIndex: win.searching ? win.hit : win.visiblePanes.findIndex(p => p.id === win.pane)
                        reuseItems: true
                        keyNavigationEnabled: false
                        boundsBehavior: Flickable.StopAtBounds
                        // Every row is made up front: with only those in sight, the
                        // list guesses its length and the scroll bar hops about.
                        cacheBuffer: ui.s(4000)
                        Scroller { id: sideScroller; target: sidebar; duration: ui.duration(140) }
                        // 23 panes are more than a window's height shows, so
                        // the list says it scrolls, and keeps the pane in view.
                        ScrollBar.vertical: DenScrollBar {}
                        onCurrentIndexChanged: Qt.callLater(keepInView)
                        // The window opens with the pane in view; from then on the list glides.
                        property bool placed: false
                        function keepInView() {
                            if (currentIndex < 0) return
                            if (!placed || !currentItem) {
                                positionViewAtIndex(currentIndex, ListView.Contain)
                                placed = true
                            }
                            if (!currentItem) return
                            // Clear of the fade over the last rows.
                            const under = currentItem.y + currentItem.height + ui.s(28) - height
                            if (under > contentY) sideScroller.to(under)
                            else if (currentItem.y < contentY) sideScroller.to(currentItem.y)
                        }
                        Text {
                            visible: win.visiblePanes.length === 0
                            y: ui.s(8)
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: qsTr("No results for “%1”").arg(win.query)
                            color: ui.muted
                            font.family: ui.font
                            font.pixelSize: ui.small
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                        }
                        Keys.onPressed: event => {
                            const page = Math.max(1, Math.floor(height / ui.s(30)) - 1)
                            if (event.key === Qt.Key_Home) win.open(win.visiblePanes[0])
                            else if (event.key === Qt.Key_End) win.open(win.visiblePanes[win.visiblePanes.length - 1])
                            else if (event.key === Qt.Key_PageDown) step(page)
                            else if (event.key === Qt.Key_PageUp) step(-page)
                            else return
                            event.accepted = true
                        }

                        function step(delta) {
                            const n = win.visiblePanes.length
                            if (n === 0) return
                            const i = Math.max(0, Math.min(n - 1, (currentIndex < 0 ? 0 : currentIndex + delta)))
                            // A result waits for Enter; a pane opens as you reach it.
                            if (win.searching) win.hit = i
                            else win.open(win.visiblePanes[i])
                        }
                        Keys.onDownPressed: step(1)
                        Keys.onUpPressed: step(-1)
                        Keys.onReturnPressed: if (win.searching) win.open(win.visiblePanes[win.hit])
                        Keys.onRightPressed: if (pageLoader.item) pageLoader.item.nextItemInFocusChain(true).forceActiveFocus()

                        delegate: Item {
                            id: item
                            required property var modelData
                            required property int index
                            readonly property bool selected: index === sidebar.currentIndex
                            // Where a search result is, on a line under its name.
                            readonly property string detail: modelData.detail || ""
                            readonly property int rowHeight: detail.length > 0 ? ui.s(42) : ui.s(30)
                            // A hairline between groups, as in the shell's menus.
                            readonly property bool gap: !win.searching && index > 0 && index < win.visiblePanes.length
                                && win.visiblePanes[index - 1].group !== modelData.group
                            // Clear of the scroll bar when the list has one.
                            width: ListView.view.width - (sidebar.contentHeight > sidebar.height ? ui.s(12) : 0)
                            height: rowHeight + (gap ? ui.s(9) : 0)

                            Rectangle {
                                visible: item.gap
                                anchors.left: parent.left
                                anchors.right: parent.right
                                y: ui.s(4)
                                height: 1
                                color: ui.separator
                            }
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: item.rowHeight
                                radius: theme.radius
                                color: item.selected ? ui.hoverFill : hover.hovered ? ui.normalFill : "transparent"
                                border.width: item.selected && (sidebar.activeFocus || win.searching) ? 1 : 0
                                border.color: ui.alpha(ui.fg, 0.25)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: ui.s(10)
                                    anchors.rightMargin: ui.s(10)
                                    spacing: ui.s(10)
                                    PaneIcon {
                                        visible: !item.modelData.iconSource
                                        glyph: item.modelData.glyph || ""
                                        family: item.modelData.glyphFamily || ""
                                        size: ui.icon
                                        tint: item.selected ? ui.accent : ui.fg
                                        Layout.preferredWidth: ui.s(18)
                                    }
                                    // An AppImage's own icon.
                                    Image {
                                        visible: !!item.modelData.iconSource
                                        source: item.modelData.iconSource || ""
                                        Layout.preferredWidth: ui.s(18)
                                        Layout.preferredHeight: ui.s(18)
                                        sourceSize.width: ui.s(36)
                                        sourceSize.height: ui.s(36)
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        Text {
                                            Layout.fillWidth: true
                                            text: item.modelData.title
                                            horizontalAlignment: Text.AlignLeft
                                            color: item.selected ? ui.accent : ui.fg
                                            font.family: ui.font
                                            font.pixelSize: ui.body
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                        }
                                        Text {
                                            visible: item.detail.length > 0
                                            Layout.fillWidth: true
                                            text: item.detail
                                            horizontalAlignment: Text.AlignLeft
                                            color: ui.muted
                                            font.family: ui.font
                                            font.pixelSize: ui.caption
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                        }
                                    }
                                }
                                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: {
                                        if (win.searching) win.hit = item.index
                                        else sidebar.forceActiveFocus()
                                        win.open(item.modelData)
                                    }
                                }
                            }
                        }
                    }

                    // A fade over the last rows while there are more below.
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.topMargin: -ui.s(10) - height
                        height: ui.s(28)
                        visible: !sidebar.atYEnd
                        gradient: Gradient {
                            GradientStop { position: 0; color: ui.alpha(ui.bg, 0) }
                            GradientStop { position: 1; color: ui.bg }
                        }
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    width: 1
                    height: parent.height
                    color: ui.separator
                }
            }

            // ---- Detail -------------------------------------------------------
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Back, forward, and where you are.
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: ui.s(48)
                    Layout.leftMargin: ui.s(12)
                    Layout.rightMargin: ui.s(12)
                    spacing: ui.s(4)

                    DenButton {
                        glyph: "\u{F0141}"
                        bordered: false
                        enabled: win.backStack.length > 0
                        onClicked: win.back()
                        tooltip: qsTr("Back")
                    }
                    DenButton {
                        glyph: "\u{F0142}"
                        bordered: false
                        enabled: win.forwardStack.length > 0
                        onClicked: win.forward()
                        tooltip: qsTr("Forward")
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: ui.s(6)
                        text: win.sub.length > 0 ? win.subTitle : (win.paneById(win.pane) || {}).title || ""
                        horizontalAlignment: Text.AlignLeft
                        color: ui.fg
                        font.family: ui.font
                        font.pixelSize: ui.body
                        font.bold: true
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    DenButton {
                        glyph: "\u{F054C}"
                        bordered: false
                        visible: backend.canUndo
                        onClicked: backend.undo()
                        tooltip: qsTr("Undo the last change (Ctrl+Z)")
                    }
                    DenButton {
                        text: "?"
                        bordered: false
                        onClicked: win.helpVisible = true
                        tooltip: qsTr("Keyboard shortcuts (?)")
                    }
                    // Closes the app with the mouse, the same as Q.
                    DenButton {
                        glyph: "\u{F0156}"
                        bordered: false
                        onClicked: Qt.quit()
                        tooltip: qsTr("Quit")
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: ui.separator }

                Loader {
                    id: pageLoader
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    source: {
                        const page = win.sub.length > 0 ? win.sub
                                   : "Pane" + win.pane.charAt(0).toUpperCase() + win.pane.slice(1)
                        return "qrc:/qml/" + page + ".qml"
                    }
                    onLoaded: if (item && item.restoreY !== undefined && win.pendingY > 0) item.restoreY = win.pendingY
                }

                // Errors are said in the window, never swallowed.
                Rectangle {
                    id: banner
                    Layout.fillWidth: true
                    Layout.margins: ui.s(12)
                    visible: backend.message.length > 0
                    implicitHeight: bannerRow.implicitHeight + ui.s(16)
                    radius: theme.radius
                    color: ui.alpha(ui.urgent, 0.12)
                    border.color: ui.urgent
                    border.width: 1

                    RowLayout {
                        id: bannerRow
                        anchors.fill: parent
                        anchors.margins: ui.s(8)
                        anchors.leftMargin: ui.s(12)
                        spacing: ui.s(10)
                        PaneIcon { glyph: "\u{F0026}"; tint: ui.urgent }
                        Text {
                            Layout.fillWidth: true
                            text: backend.message
                            horizontalAlignment: Text.AlignLeft
                            color: ui.fg
                            font.family: ui.font
                            font.pixelSize: ui.body
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                        }
                        DenButton {
                            glyph: "\u{F0156}"
                            bordered: false
                            onClicked: backend.dismissMessage()
                            tooltip: qsTr("Dismiss")
                        }
                    }
                }
            }
        }

        HelpOverlay {
            anchors.fill: parent
            visible: win.helpVisible
        }
    }
}
