import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Dialogs
import QtQuick.Layouts
import "Format.js" as Format

// The large look at one file (Space in Stash, or `stash preview FILE`):
// pictures at full size, video and audio playing, PDFs to scroll through,
// text to read. Arrows step through the folder, Enter opens the file in its
// app, Space or Escape closes.
ApplicationWindow {
    id: win
    // Never bigger than the screen it opens on: smaller screens keep a margin
    // all around, the bar included.
    width: Math.min(1100, Math.round(Screen.width * 0.85))
    height: Math.min(760, Math.round(Screen.height * 0.85))
    minimumWidth: 480
    minimumHeight: 360
    visible: true
    title: previewer.item.name || qsTr("Files")
    color: theme.darkBackground

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.foreground: theme.foreground
    Material.background: theme.background
    Material.roundedScale: theme.radius

    // A right-to-left layout direction mirrors the window, its menus and
    // tooltips included: they live in the window's overlay, outside its other
    // items.
    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    property bool helpVisible: false
    property bool infoVisible: false
    property bool showSource: false
    property bool showLineNumbers: false
    property bool preserveZoom: false
    property bool findOpen: false
    property string findQuery: ""
    property real savedImageZoom: 1
    property int imageRotation: 0
    property bool rawDataMode: false
    property bool isFullscreen: visibility === Window.FullScreen

    readonly property bool rtl: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property var item: previewer.item
    readonly property bool invalidLink: !!item && !!item.invalidLink
    readonly property string viewer: previewer.viewer
    readonly property string subKind: previewer.textSubKind || "plain"
    readonly property bool external: viewer === "video" || viewer === "audio" || viewer === "pdf"
    // Whatever is showing; zooming, scrolling and playback keys go to it when
    // it knows how.
    readonly property var view: external ? externalView.item : inlineView.item

    function call(name, arg) {
        if (win.view && typeof win.view[name] === "function")
            win.view[name](arg)
    }
    function toggleFullscreen() {
        visibility = (visibility === Window.FullScreen) ? Window.Windowed : Window.FullScreen
    }

    Connections {
        target: previewer
        function onChanged() {
            if (!win.preserveZoom)
                win.imageRotation = 0
        }
    }

    // Opened in its app, the file needs no preview: the window closes, as Quick Look's does.
    Connections {
        target: previewer
        function onOpened() { Qt.quit() }
    }

    Shortcut { sequences: ["Space", "Escape"]; context: Qt.ApplicationShortcut; onActivated: win.findOpen ? (win.findOpen = false) : win.helpVisible ? win.helpVisible = false : Qt.quit() }
    Shortcut { sequence: "?"; context: Qt.ApplicationShortcut; onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequence: "I"; enabled: !win.findOpen; context: Qt.ApplicationShortcut; onActivated: win.infoVisible = !win.infoVisible }
    Shortcut { sequence: "F11"; context: Qt.ApplicationShortcut; onActivated: win.toggleFullscreen() }
    Shortcut { sequence: "R"; enabled: !win.findOpen && (win.viewer === "image" || win.viewer === "animated"); context: Qt.ApplicationShortcut; onActivated: win.imageRotation = (win.imageRotation + 90) % 360 }
    Shortcut { sequence: "L"; enabled: !win.findOpen && win.viewer === "text"; context: Qt.ApplicationShortcut; onActivated: win.showLineNumbers = !win.showLineNumbers }
    Shortcut { sequence: "Ctrl+F"; enabled: win.viewer === "text" || win.viewer === "markdown"; context: Qt.ApplicationShortcut; onActivated: win.findOpen = !win.findOpen }
    // The folder's files run right to left when mirrored, so Left is next.
    Shortcut { sequence: "Left"; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.rtl ? previewer.next() : previewer.previous() }
    Shortcut { sequence: "Right"; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.rtl ? previewer.previous() : previewer.next() }
    Shortcut { objectName: "openShortcut"; sequences: ["Return", "Enter"]; enabled: !win.helpVisible && !win.invalidLink; context: Qt.ApplicationShortcut; onActivated: previewer.open() }
    // ↑ and ↓ scroll what's taller than the window (a long text, a zoomed
    // picture, a PDF); anything that fits moves to the item above or below,
    // as the arrows do in the folder.
    function upDown(direction) {
        // A text still being read looks short; stepping past it then would
        // skip a long one. The next press, once it's in, knows which.
        if (previewer.readingText)
            return
        const v = win.view
        const scrolls = v && typeof v.scroll === "function"
            && (v.scrolls !== undefined ? v.scrolls : v.contentHeight > v.height + 1)
        if (scrolls)
            v.scroll(direction)
        else
            previewer.stepRow(direction)
    }
    Shortcut { sequences: ["Up"]; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.upDown(-1) }
    Shortcut { sequences: ["Down"]; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.upDown(1) }
    Shortcut { sequences: [StandardKey.MoveToPreviousPage]; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.call("page", -1) }
    Shortcut { sequences: [StandardKey.MoveToNextPage]; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.call("page", 1) }
    Shortcut { sequences: [StandardKey.ZoomIn, "Ctrl+="]; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.call("zoomBy", 1.25) }
    Shortcut { sequences: [StandardKey.ZoomOut]; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.call("zoomBy", 0.8) }
    Shortcut { sequence: "Ctrl+0"; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.call("fit") }
    Shortcut { sequence: "K"; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.call("toggle") }
    Shortcut { sequence: "Shift+Left"; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.call("seek", -5) }
    Shortcut { sequence: "Shift+Right"; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.call("seek", 5) }
    Shortcut { sequences: [StandardKey.Copy]; enabled: !win.helpVisible; context: Qt.ApplicationShortcut; onActivated: win.call("copy") }

    Item {
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // What it is, where it sits in the folder, and the way out.
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Math.max(Math.round(60 * theme.textScale), Math.ceil(headerRow.implicitHeight) + 12)
                color: theme.background

                RowLayout {
                    id: headerRow
                    readonly property bool compactHeader: width < Math.round(420 * theme.textScale)
                    anchors.fill: parent
                    anchors.leftMargin: 24
                    anchors.rightMargin: 12
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 2
                        // Aligned explicitly, so that they're mirrored: left
                        // as they are, a Latin name would stay on the left.
                        StashText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                            text: win.item.name || ""
                            color: theme.brightForeground
                            size: 15
                            font.weight: Font.DemiBold
                            elide: Text.ElideMiddle
                        }
                        StashText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                            text: {
                                return Format.summary(win.item, previewer.type)
                            }
                            color: theme.secondaryForeground
                            size: 12
                            elide: Text.ElideRight
                        }
                    }

                    StashText {
                        // Hide the counter in very narrow windows at large text
                        // scales so the title and action buttons never collide.
                        visible: previewer.count > 1
                            && implicitWidth + 4 * openButton.implicitWidth + 5 * headerRow.spacing + 100 <= headerRow.width
                        text: {
                            return qsTr("%1 of %2").arg(Format.integer(previewer.index + 1))
                                                   .arg(Format.integer(previewer.count))
                        }
                        color: theme.secondaryForeground
                        size: 12
                    }
                    // Mirrored, Next sits left of Previous; each points away
                    // from the other, at the key that does the same.
                    PlainButton {
                        visible: !headerRow.compactHeader && (win.viewer === "image" || win.viewer === "animated")
                        primary: win.preserveZoom
                        text: qsTr("Keep Zoom")
                        onClicked: win.preserveZoom = !win.preserveZoom
                    }
                    IconButton {
                        visible: !headerRow.compactHeader && (win.viewer === "image" || win.viewer === "animated")
                        glyph: "swap"
                        text: qsTr("Rotate 90° (R)")
                        onClicked: win.imageRotation = (win.imageRotation + 90) % 360
                    }
                    PlainButton {
                        visible: !headerRow.compactHeader && win.viewer === "animated"
                        text: win.view && win.view.animPaused ? qsTr("Play") : qsTr("Pause")
                        onClicked: if (win.view && win.view.toggleAnim) win.view.toggleAnim()
                    }
                    IconButton {
                        visible: !headerRow.compactHeader && !previewer.detached
                        glyph: "pin"
                        text: qsTr("Detach Preview")
                        onClicked: previewer.detach()
                    }
                    PlainButton {
                        visible: !headerRow.compactHeader && win.viewer === "markdown"
                        text: win.showSource ? qsTr("Rendered") : qsTr("Source")
                        onClicked: win.showSource = !win.showSource
                    }
                    PlainButton {
                        visible: !headerRow.compactHeader && win.viewer === "text" && (win.subKind === "csv" || win.subKind === "json")
                        text: win.rawDataMode ? (win.subKind === "csv" ? qsTr("Table") : qsTr("Tree")) : qsTr("Raw")
                        onClicked: win.rawDataMode = !win.rawDataMode
                    }
                    IconButton {
                        visible: !headerRow.compactHeader
                        glyph: "list"
                        active: win.infoVisible
                        text: qsTr("Metadata (I)")
                        onClicked: win.infoVisible = !win.infoVisible
                    }
                    IconButton {
                        visible: !headerRow.compactHeader
                        glyph: "columns"
                        active: win.isFullscreen
                        text: qsTr("Fullscreen (F11)")
                        onClicked: win.toggleFullscreen()
                    }
                    IconButton {
                        glyph: win.rtl ? "forward" : "back"
                        text: qsTr("Previous (%1)").arg(win.rtl ? "→" : "←")
                        enabled: previewer.index > 0
                        onClicked: previewer.previous()
                    }
                    IconButton {
                        glyph: win.rtl ? "back" : "forward"
                        text: qsTr("Next (%1)").arg(win.rtl ? "←" : "→")
                        enabled: previewer.index + 1 < previewer.count
                        onClicked: previewer.next()
                    }
                    IconButton { id: openButton; objectName: "openButton"; glyph: "open"; text: qsTr("Open (⏎)"); enabled: !win.invalidLink; onClicked: previewer.open() }
                    IconButton { glyph: "close"; text: qsTr("Close"); onClicked: Qt.quit() }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(theme.foreground, 0.12) }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                Loader {
                    id: inlineView
                    anchors.fill: parent
                    active: !win.external
                    sourceComponent: win.viewer === "image" || win.viewer === "animated" ? imageView
                                   : win.viewer === "font" ? fontView
                                   : win.viewer === "mesh" ? meshView
                                   : win.viewer === "archive" ? archiveView
                                   : win.viewer === "text" && win.subKind === "csv" && !win.rawDataMode ? csvView
                                   : win.viewer === "text" && win.subKind === "json" && !win.rawDataMode ? jsonView
                                   : win.viewer === "text" || win.viewer === "markdown" || win.viewer === "office" ? textView
                                   : win.viewer === "folder" ? folderView
                                   : otherView
                }

                // Metadata sidebar drawer (Phase 12.1 / 12.3), GPS hidden by default.
                Rectangle {
                    id: metadataDrawer
                    objectName: "metadataDrawer"
                    readonly property int animDuration: theme.reduceMotion || theme.openDuration <= 0
                        ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2))
                    property real reveal: win.infoVisible ? 1 : 0
                    Behavior on reveal { NumberAnimation { duration: metadataDrawer.animDuration; easing.type: Easing.OutCubic } }
                    visible: win.infoVisible || reveal > 0.01
                    enabled: win.infoVisible
                    z: 25
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: Math.min(parent.width * 0.45, Math.round(280 * theme.textScale))
                    transform: Translate { x: Math.round((1 - metadataDrawer.reveal) * metadataDrawer.width) }
                    color: theme.background
                    border.width: 1
                    border.color: Qt.alpha(theme.foreground, 0.14)
                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 14
                        contentHeight: metaCol.implicitHeight
                        clip: true
                        ColumnLayout {
                            id: metaCol
                            width: parent.width
                            spacing: 8
                            StashText { text: qsTr("Metadata"); font.weight: Font.DemiBold; color: theme.brightForeground; size: 14 }
                            Repeater {
                                model: {
                                    const m = previewer.metadata || ({})
                                    const rows = []
                                    if (m.mime) rows.push([qsTr("Type"), m.mime])
                                    if (m.size !== undefined && !win.item.isDir) rows.push([qsTr("Size"), Format.size(m.size)])
                                    if (m.width > 0 && m.height > 0) rows.push([qsTr("Dimensions"), m.width + " × " + m.height])
                                    if (m.cameraMake || m.cameraModel) rows.push([qsTr("Camera"), [m.cameraMake, m.cameraModel].filter(Boolean).join(" ")])
                                    if (m.exifDate) rows.push([qsTr("Captured"), m.exifDate])
                                    if (m.elfClass) rows.push([qsTr("Executable"), m.elfClass + (m.elfArch ? (" · " + m.elfArch) : "")])
                                    if (m.permissions) rows.push([qsTr("Permissions"), m.permissions])
                                    if (previewer.encodingUsed) rows.push([qsTr("Encoding"), previewer.encodingUsed])
                                    if (m.path) rows.push([qsTr("Location"), Format.homeless(m.path, previewer.home)])
                                    if (m.hasGps) rows.push([qsTr("Location data (GPS)"), previewer.gpsRevealed ? qsTr("Present (hidden coordinate summary)") : qsTr("Present · hidden by default")])
                                    else if (m.gpsHidden) rows.push([qsTr("Location data (GPS)"), qsTr("Hidden by default")])
                                    return rows
                                }
                                ColumnLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 1
                                    StashText { text: modelData[0]; size: 11; color: theme.secondaryForeground }
                                    StashText { Layout.fillWidth: true; text: modelData[1]; size: 12; color: theme.foreground; wrapMode: Text.WrapAnywhere }
                                }
                            }
                        }
                    }
                }

                // Media and PDFs come from optional Qt modules; if one is
                // missing, the window says which package to install.
                Loader {
                    id: externalView
                    anchors.fill: parent
                    active: win.external
                    source: win.viewer === "pdf" ? "qrc:/StashUI/PdfPreview.qml" : win.external ? "qrc:/StashUI/MediaPreview.qml" : ""
                }

                StashText {
                    anchors.centerIn: parent
                    width: parent.width - 96
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    visible: externalView.status === Loader.Error
                    text: win.viewer === "pdf" ? qsTr("Previewing PDFs needs Qt PDF, from the qt6-webengine package.")
                                               : qsTr("Playing video and audio needs Qt Multimedia, from the qt6-multimedia package.")
                    color: theme.foreground
                }
            }
        }

        // The mouse's back and forward thumb buttons step through the folder.
        MouseArea {
            anchors.fill: parent
            enabled: !win.helpVisible
            acceptedButtons: Qt.BackButton | Qt.ForwardButton
            onPressed: mouse => mouse.button === Qt.BackButton ? previewer.previous() : previewer.next()
        }

        Loader {
            id: helpLoader
            anchors.fill: parent
            active: win.helpVisible || opacity > 0
            enabled: win.helpVisible
            opacity: win.helpVisible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: theme.reduceMotion ? 0 : win.helpVisible ? theme.openDuration : theme.closeDuration; easing.type: Easing.Bezier; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] } }
            source: "HelpOverlay.qml"
            onLoaded: {
                item.groups = Qt.binding(() => [{ title: qsTr("Preview"), shortcuts: [
                    [qsTr("Previous / next file"), (win.rtl ? [["→"], ["←"]] : [["←"], ["→"]]).concat([["↑"], ["↓"]])],
                    [qsTr("Open in its app"), [["⏎"]]],
                    [qsTr("Scroll"), [["↑", "↓"], ["Page Up"], ["Page Down"]]],
                    [qsTr("Zoom in / out"), [["Ctrl", "="], ["Ctrl", "-"]]],
                    [qsTr("Fit to the window"), [["Ctrl", "0"]]],
                    [qsTr("Play or pause"), [["K"]]],
                    [qsTr("Back / ahead 5 seconds"), [["Shift", "←"], ["Shift", "→"]]],
                    [qsTr("Close"), [["Space"], ["Escape"]]]
                ]}])
                item.forceActiveFocus()
            }
        }
        Connections {
            target: helpLoader.item
            function onDismissed() { win.helpVisible = false }
        }
    }

    // Pictures fit the window (never enlarged past their own size until
    // asked); Ctrl+scroll or Ctrl+= zooms, double-click flips between fit and
    // actual size, and a zoomed picture drags around.
    Component {
        id: imageView

        Flickable {
            id: flick
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            readonly property bool animated: win.viewer === "animated"
            readonly property bool isSvg: previewer.viewer === "image" && !!previewer.item.mime && previewer.item.mime.startsWith("image/svg")
            readonly property int svgBasePx: Math.min(4096, Math.max(512, Math.ceil(Math.max(flick.width, flick.height) * Screen.devicePixelRatio / 256) * 256))
            onSvgBasePxChanged: if (flick.isSvg && still.source != "") flick.showStill()
            readonly property bool animPaused: moving.paused
            function toggleAnim() { moving.paused = !moving.paused }
            readonly property var source: animated ? moving : still
            readonly property bool canZoom: animated || still.status === Image.Ready
            readonly property size natural: source.status === Image.Ready ? Qt.size(source.implicitWidth, source.implicitHeight)
                                            : quick.visible ? Qt.size(quick.implicitWidth, quick.implicitHeight) : Qt.size(1, 1)
            readonly property real fitScale: Math.min(1, (width - 48) / natural.width, (height - 48) / natural.height)
            property real zoom: win.preserveZoom ? win.savedImageZoom : fitScale

            onFitScaleChanged: if (!zoomed && !win.preserveZoom) zoom = fitScale
            onZoomChanged: if (zoomed) win.savedImageZoom = zoom
            property bool zoomed: win.preserveZoom

            function zoomBy(factor) {
                if (!canZoom)
                    return
                zoomed = true
                zoom = Math.max(0.05, Math.min(16, zoom * factor))
                win.savedImageZoom = zoom
            }
            function fit() { zoomed = false; zoom = fitScale }
            function scroll(direction) { contentY = Math.max(0, Math.min(contentHeight - height, contentY + direction * 80)) }
            function loadStill() {
                headStart.stop()
                still.source = ""
                const item = previewer.item
                quick.source = previewer.viewer === "image" && item.path && !item.mime.startsWith("image/svg")
                               && !/@[2-9]x\.[^.]+$/.test(item.path)
                               ? Format.cachedPreview(item.path, item.modified, win.width, win.height) : ""
                if (quick.status === Image.Loading)
                    headStart.start()
                else
                    showStill()
            }
            function showStill() {
                headStart.stop()
                if (previewer.viewer === "image")
                    still.source = flick.isSvg
                        ? Format.sharp(previewer.item.path, previewer.item.mime, flick.svgBasePx, previewer.item.modified)
                        : previewer.url
            }

            contentWidth: Math.max(width, natural.width * zoom)
            contentHeight: Math.max(height, natural.height * zoom)

            Component.onCompleted: loadStill()
            Connections {
                target: previewer
                function onChanged() {
                    flick.loadStill()
                    if (!win.preserveZoom)
                        flick.fit()
                    else
                        flick.zoom = win.savedImageZoom
                }
            }

            // Qt delivers both images on one reader thread. Give a warm thumb
            // a chance to arrive before the full decode occupies that thread.
            Timer {
                id: headStart
                interval: 50
                onTriggered: flick.showStill()
            }

            Image {
                id: quick
                objectName: "previewThumbnail"
                anchors.fill: still
                asynchronous: true
                cache: false
                fillMode: Image.PreserveAspectFit
                visible: !flick.animated && status === Image.Ready
                         && still.status !== Image.Ready && still.status !== Image.Error
                onStatusChanged: if (headStart.running && (status === Image.Ready || status === Image.Error)) flick.showStill()
            }
            Image {
                id: still
                // Share the in-flight decode across scale reloads. The hidden
                // child uses the same window/DPR and releases its pixels at Ready.
                property Image keeper: Image {
                    parent: still
                    visible: false
                    asynchronous: true
                    autoTransform: true
                    source: still.status === Image.Loading ? still.source : ""
                }
                visible: !flick.animated
                width: flick.natural.width * flick.zoom
                height: flick.natural.height * flick.zoom
                x: (flick.contentWidth - width) / 2
                y: (flick.contentHeight - height) / 2
                asynchronous: true
                autoTransform: true
                smooth: true
                mipmap: true
                onStatusChanged: if (status === Image.Ready || status === Image.Error) quick.source = ""
                rotation: win.imageRotation
            }
            AnimatedImage {
                id: moving
                visible: flick.animated
                width: flick.natural.width * flick.zoom
                height: flick.natural.height * flick.zoom
                x: (flick.contentWidth - width) / 2
                y: (flick.contentHeight - height) / 2
                smooth: true
                rotation: win.imageRotation
                source: flick.animated ? previewer.url : ""
            }

            TapHandler {
                enabled: flick.canZoom
                onDoubleTapped: flick.zoomed && Math.abs(flick.zoom - 1) < 0.01 ? flick.fit() : (flick.zoomed = true, flick.zoom = 1)
            }
            WheelHandler {
                acceptedModifiers: Qt.ControlModifier
                onWheel: event => flick.zoomBy(event.angleDelta.y > 0 ? 1.1 : 1 / 1.1)
            }

            StashText {
                anchors.centerIn: parent
                visible: flick.source.status === Image.Error
                text: qsTr("Couldn't read this picture.")
                color: theme.foreground
            }

            ScrollBar.vertical: StashScrollBar { }
            ScrollBar.horizontal: StashScrollBar { }
        }
    }

    // Text to read, Markdown rendered, an archive's names; selectable, never editable.
    Component {
        id: textView

        Flickable {
            id: flick
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: body.implicitHeight + 72

            function scroll(direction) { contentY = Math.max(0, Math.min(contentHeight - height, contentY + direction * 60)) }
            function page(direction) { contentY = Math.max(0, Math.min(contentHeight - height, contentY + direction * (height - 60))) }
            function copy() { if (body.selectionStart !== body.selectionEnd) body.copy() }

            Connections {
                target: previewer
                function onChanged() { flick.contentY = 0 }
            }

            TextEdit {
                id: body
                objectName: "previewText"
                width: Math.min(flick.width - 96, win.viewer === "markdown" && !win.showSource ? 820 : 1200)
                x: (flick.width - width) / 2
                y: win.findOpen ? 56 : 36
                readOnly: true
                selectByMouse: true
                activeFocusOnPress: false
                wrapMode: TextEdit.Wrap
                // HTML/scripts are always rendered strictly as plain text (Phase 12.2/12.3).
                textFormat: win.viewer === "markdown" && !win.showSource ? TextEdit.MarkdownText : TextEdit.PlainText
                text: {
                    if (!win.showLineNumbers || (win.viewer === "markdown" && !win.showSource))
                        return previewer.text
                    const lines = previewer.text.split("\n")
                    return lines.map((l, i) => String(i + 1).padStart(4, " ") + "  " + l).join("\n")
                }
                color: theme.foreground
                selectionColor: theme.accent
                selectedTextColor: theme.accentForeground
                font.family: theme.fontFamily
                font.pixelSize: Math.round(13 * theme.textScale)
            }
            Rectangle {
                visible: win.findOpen
                z: 10
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 10
                width: Math.min(parent.width - 20, Math.round(300 * theme.textScale))
                height: Math.round(36 * theme.textScale)
                radius: Math.min(6, theme.radius)
                color: theme.background
                border.width: 1
                border.color: theme.accent
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 5
                    spacing: 4
                    PlainField {
                        Layout.fillWidth: true
                        placeholderText: qsTr("Find in text…")
                        text: win.findQuery
                        onTextEdited: win.findQuery = text
                        Keys.onEscapePressed: win.findOpen = false
                    }
                    StashText {
                        size: 11
                        color: theme.secondaryForeground
                        text: {
                            if (!win.findQuery) return ""
                            const re = new RegExp(win.findQuery.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"), "gi")
                            const m = previewer.text.match(re)
                            return m ? String(m.length) : "0"
                        }
                    }
                    IconButton { glyph: "close"; glyphSize: 12; implicitWidth: 22; implicitHeight: 22; onClicked: { win.findOpen = false; win.findQuery = "" } }
                }
            }

            ScrollBar.vertical: StashScrollBar { }
        }
    }

    // Bounded CSV/TSV scrollable table view (Phase 12.3).
    Component {
        id: csvView
        Item {
            readonly property string sep: (previewer.item.extension || "").toLowerCase() === "tsv" ? "\t" : ","
            readonly property var rows: previewer.text.split("\n").filter(l => l.length > 0).slice(0, 500).map(l => l.split(sep))
            ListView {
                anchors.fill: parent
                anchors.margins: 16
                clip: true
                model: parent.rows
                delegate: Row {
                    required property var modelData
                    required property int index
                    spacing: 12
                    height: Math.round(28 * theme.textScale)
                    Repeater {
                        model: modelData
                        StashText {
                            required property string modelData
                            width: Math.round(140 * theme.textScale)
                            elide: Text.ElideRight
                            font.weight: index === 0 ? Font.DemiBold : Font.Normal
                            color: index === 0 ? theme.brightForeground : theme.foreground
                            size: 12
                            text: modelData.replace(/^"|"$/g, "")
                        }
                    }
                }
                ScrollBar.vertical: StashScrollBar { }
            }
        }
    }

    // Interactive drag-to-rotate 3D mesh wireframe preview (Phase 12.3).
    Component {
        id: meshView
        Item {
            property real yaw: 0.6
            property real pitch: 0.4
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 24
                spacing: 8
                StashText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    size: 13
                    color: theme.brightForeground
                    text: (previewer.meshData && previewer.meshData.summary) ? previewer.meshData.summary : qsTr("3D Mesh")
                }
                Canvas {
                    id: meshCanvas
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    property real yAngle: parent.parent.yaw
                    property real pAngle: parent.parent.pitch
                    onYAngleChanged: requestPaint()
                    onPAngleChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        const edges = (previewer.meshData && previewer.meshData.edges) ? previewer.meshData.edges : []
                        if (edges.length === 0) return
                        const cy = Math.cos(yAngle), sy = Math.sin(yAngle)
                        const cp = Math.cos(pAngle), sp = Math.sin(pAngle)
                        const scale = Math.min(width, height) * 0.36
                        const ox = width * 0.5, oy = height * 0.5
                        ctx.strokeStyle = theme.accent
                        ctx.lineWidth = 1.2
                        ctx.beginPath()
                        for (let i = 0; i < edges.length; ++i) {
                            const e = edges[i]
                            const x1 = e[0] * cy - e[2] * sy
                            const z1 = e[0] * sy + e[2] * cy
                            const y1 = e[1] * cp - z1 * sp
                            const x2 = e[3] * cy - e[5] * sy
                            const z2 = e[3] * sy + e[5] * cy
                            const y2 = e[4] * cp - z2 * sp
                            ctx.moveTo(ox + x1 * scale, oy - y1 * scale)
                            ctx.lineTo(ox + x2 * scale, oy - y2 * scale)
                        }
                        ctx.stroke()
                    }
                    MouseArea {
                        anchors.fill: parent
                        property real lastX: 0
                        property real lastY: 0
                        onPressed: (m) => { lastX = m.x; lastY = m.y }
                        onPositionChanged: (m) => {
                            if (!pressed) return
                            meshCanvas.parent.parent.yaw += (m.x - lastX) * 0.01
                            meshCanvas.parent.parent.pitch += (m.y - lastY) * 0.01
                            lastX = m.x; lastY = m.y
                        }
                    }
                }
            }
        }
    }

    // Bounded collapsible JSON tree view (Phase 12.3).
    Component {
        id: jsonView
        Item {
            id: jRoot
            property var expanded: ({ "": true })
            readonly property var parsed: {
                try { return { ok: true, value: JSON.parse(previewer.text) } }
                catch (e) { return { ok: false, error: String(e) } }
            }
            readonly property var flatRows: {
                if (!parsed.ok) return []
                const out = []
                function walk(key, val, depth, path) {
                    if (out.length >= 400) return
                    const isObj = val !== null && typeof val === "object"
                    if (isObj) {
                        const isArr = Array.isArray(val)
                        const keys = isArr ? val.map((_, i) => String(i)) : Object.keys(val)
                        const open = !!jRoot.expanded[path]
                        out.push({ path: path, depth: depth, label: key, summary: isArr ? ("[" + keys.length + "]") : ("{" + keys.length + "}"), expandable: true, open: open })
                        if (open)
                            for (const k of keys)
                                walk(k, val[k], depth + 1, path + "/" + k)
                    } else {
                        out.push({ path: path, depth: depth, label: key, summary: JSON.stringify(val), expandable: false, open: false })
                    }
                }
                walk("root", parsed.value, 0, "")
                return out
            }
            ListView {
                anchors.fill: parent
                anchors.margins: 16
                clip: true
                visible: jRoot.parsed.ok
                model: jRoot.flatRows
                delegate: Row {
                    required property var modelData
                    height: Math.round(24 * theme.textScale)
                    x: modelData.depth * 18
                    spacing: 6
                    StashText {
                        width: 14
                        size: 11
                        color: theme.secondaryForeground
                        text: modelData.expandable ? (modelData.open ? "▾" : "▸") : " "
                    }
                    StashText { size: 12; color: theme.accent; text: modelData.label + ":" }
                    StashText { size: 12; color: modelData.expandable ? theme.secondaryForeground : theme.foreground; text: modelData.summary }
                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Backspace) { previewer.upArchiveFolder(); event.accepted = true }
                    }
                    DragHandler {
                        enabled: mRow.modelData.safe && !mRow.modelData.isDir
                        target: null
                        onActiveChanged: {
                            if (active) {
                                const staged = previewer.stageArchiveMemberForDrag(mRow.modelData.path)
                                if (staged) {
                                    mRow.Drag.mimeData = { "text/uri-list": "file://" + staged }
                                    mRow.Drag.active = true
                                }
                            } else {
                                mRow.Drag.active = false
                            }
                        }
                    }
                    TapHandler {
                        enabled: modelData.expandable
                        onTapped: {
                            const next = Object.assign({}, jRoot.expanded)
                            next[modelData.path] = !next[modelData.path]
                            jRoot.expanded = next
                        }
                    }
                }
                ScrollBar.vertical: StashScrollBar { }
            }
            StashText {
                anchors.centerIn: parent
                visible: !jRoot.parsed.ok
                color: theme.secondaryForeground
                text: qsTr("Invalid JSON — switch to Raw to inspect.")
            }
        }
    }

    // Live local font specimen view (Phase 12.3).
    Component {
        id: fontView
        ColumnLayout {
            spacing: 16
            FontLoader { id: specimen; source: previewer.url }
            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 20
                spacing: 12
                PlainField {
                    id: sampleInput
                    Layout.fillWidth: true
                    text: qsTr("The quick brown fox jumps over the lazy dog 0123456789")
                }
                Slider {
                    id: sizeSlider
                    Layout.preferredWidth: Math.round(160 * theme.textScale)
                    from: 12; to: 96; value: 36
                }
                StashText { size: 12; color: theme.secondaryForeground; text: Math.round(sizeSlider.value) + " px" }
            }
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: sampleText.implicitHeight + 48
                clip: true
                Text {
                    id: sampleText
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 24
                    wrapMode: Text.Wrap
                    font.family: specimen.status === FontLoader.Ready ? specimen.name : theme.fontFamily
                    font.pixelSize: Math.round(sizeSlider.value)
                    color: theme.brightForeground
                    text: sampleInput.text
                }
            }
        }
    }

    // Read-only boundary-hardened archive browser (Phase 12.4–12.5).
    Component {
        id: archiveView
        ColumnLayout {
            id: archRoot
            property var selectedPaths: []
            property string previewSnippet: ""
            spacing: 8
            FolderDialog {
                id: extractDest
                title: qsTr("Extract Selected Items To…")
                onAccepted: previewer.extractArchiveSelection(archRoot.selectedPaths, selectedFolder.toString())
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.topMargin: 12
                spacing: 8
                IconButton {
                    glyph: "back"
                    enabled: previewer.archiveFolder.length > 0
                    text: qsTr("Up")
                    onClicked: previewer.upArchiveFolder()
                }
                StashText {
                    Layout.fillWidth: true
                    elide: Text.ElideMiddle
                    color: theme.brightForeground
                    size: 13
                    text: previewer.archiveFolder ? ("/" + previewer.archiveFolder) : "/"
                }
                PlainField {
                    Layout.preferredWidth: Math.round(180 * theme.textScale)
                    placeholderText: qsTr("Filter members…")
                    text: previewer.archiveFilter
                    onTextEdited: previewer.archiveFilter = text
                }
                PlainButton {
                    text: qsTr("Extract Selected…")
                    enabled: selectedPaths.length > 0 && !previewer.archiveEncrypted
                    onClicked: extractDest.open()
                }
            }
            // In-memory password prompt for encrypted archives (never persisted, Phase 12.4).
            RowLayout {
                visible: previewer.archiveEncrypted
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                spacing: 8
                PlainField {
                    id: arcPass
                    Layout.fillWidth: true
                    echoMode: TextInput.Password
                    placeholderText: qsTr("Enter archive password (never saved)…")
                    onAccepted: {
                        const p = text
                        text = ""
                        previewer.unlockArchive(p)
                    }
                }
                PlainButton {
                    text: qsTr("Unlock")
                    primary: true
                    enabled: arcPass.text.length > 0
                    onClicked: {
                        const p = arcPass.text
                        arcPass.text = ""
                        previewer.unlockArchive(p)
                    }
                }
            }
            StashText {
                visible: previewer.archiveError.length > 0 || previewer.archiveStatus.length > 0 || previewer.archiveTruncated
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                size: 12
                color: previewer.archiveError.length > 0 ? theme.red : theme.accent
                text: previewer.archiveError || previewer.archiveStatus || qsTr("Showing first 2,000 archive entries.")
            }
            ListView {
                id: memberList
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                clip: true
                model: previewer.archiveEntries
                delegate: Rectangle {
                    id: mRow
                    required property var modelData
                    readonly property bool picked: selectedPaths.indexOf(modelData.path) >= 0
                    width: memberList.width
                    height: Math.round(30 * theme.textScale)
                    radius: Math.min(4, theme.radius)
                    color: picked ? Qt.alpha(theme.accent, 0.18) : "transparent"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8
                        Glyph {
                            name: modelData.isDir ? "folder" : modelData.safe ? "file" : "warning"
                            size: 15
                            color: modelData.safe ? (modelData.isDir ? theme.accent : theme.secondaryForeground) : theme.red
                        }
                        StashText {
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                            color: modelData.safe ? theme.foreground : theme.red
                            text: modelData.name + (modelData.safe ? "" : (" — " + modelData.unsafeReason))
                        }
                        StashText {
                            size: 11
                            color: theme.secondaryForeground
                            text: modelData.isDir ? "" : Format.size(modelData.size)
                        }
                    }
                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Backspace) { previewer.upArchiveFolder(); event.accepted = true }
                    }
                    DragHandler {
                        enabled: mRow.modelData.safe && !mRow.modelData.isDir
                        target: null
                        onActiveChanged: {
                            if (active) {
                                const staged = previewer.stageArchiveMemberForDrag(mRow.modelData.path)
                                if (staged) {
                                    mRow.Drag.mimeData = { "text/uri-list": "file://" + staged }
                                    mRow.Drag.active = true
                                }
                            } else {
                                mRow.Drag.active = false
                            }
                        }
                    }
                    TapHandler {
                        enabled: mRow.modelData.safe
                        onTapped: {
                            const next = selectedPaths.slice()
                            const idx = next.indexOf(mRow.modelData.path)
                            if (idx >= 0) next.splice(idx, 1)
                            else next.push(mRow.modelData.path)
                            selectedPaths = next
                        }
                        onDoubleTapped: {
                            if (mRow.modelData.isDir) {
                                selectedPaths = []
                                previewSnippet = ""
                                previewer.enterArchiveFolder(mRow.modelData.path)
                            } else {
                                previewSnippet = previewer.previewArchiveMemberText(mRow.modelData.path)
                            }
                        }
                    }
                }
                ScrollBar.vertical: StashScrollBar { }
            }
            Rectangle {
                visible: previewSnippet.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(140 * theme.textScale)
                Layout.margins: 16
                color: theme.background
                border.width: 1
                border.color: Qt.alpha(theme.foreground, 0.14)
                Flickable {
                    anchors.fill: parent
                    anchors.margins: 8
                    contentHeight: snipText.implicitHeight
                    clip: true
                    StashText { id: snipText; width: parent.width; size: 11; wrapMode: Text.WrapAnywhere; text: previewSnippet }
                }
            }
        }
    }

    // A folder: what's inside, at a glance.
    Component {
        id: folderView

        ColumnLayout {
            spacing: 18
            Item { Layout.fillHeight: true }
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 16
                visible: (win.item.peek || []).length > 0
                Repeater {
                    model: win.item.peek || []
                    Image {
                        required property string modelData
                        width: 220
                        height: 165
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        source: Format.thumb(modelData, "image/*", 256)
                    }
                }
            }
            Glyph {
                Layout.alignment: Qt.AlignHCenter
                visible: (win.item.peek || []).length === 0
                name: theme.folderGlyph(win.item.path || "")
                folder: true
                size: 120
                scaled: false
                stroke: 1.1
                color: theme.accent
            }
            StashText {
                Layout.alignment: Qt.AlignHCenter
                text: {
                    return Format.count(win.item.itemCount)
                }
                color: theme.secondaryForeground
            }
            // Cancellable subfolder storage breakdown (Phase 12.3).
            Column {
                visible: previewer.folderBreakdown.length > 0
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Math.min(460, Math.max(240, win.width * 0.5))
                spacing: 6
                Repeater {
                    model: previewer.folderBreakdown
                    RowLayout {
                        required property var modelData
                        width: parent.width
                        spacing: 8
                        StashText { Layout.preferredWidth: 140; elide: Text.ElideRight; size: 11; color: theme.foreground; text: modelData.name }
                        Rectangle {
                            Layout.fillWidth: true
                            height: 6
                            radius: 3
                            color: Qt.alpha(theme.foreground, 0.1)
                            Rectangle {
                                width: Math.max(3, parent.width * modelData.ratio)
                                height: parent.height
                                radius: 3
                                color: modelData.isDir ? theme.accent : theme.blue
                            }
                        }
                        StashText { Layout.preferredWidth: 70; horizontalAlignment: Text.AlignRight; size: 11; color: theme.secondaryForeground; text: Format.size(modelData.bytes) }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }
    }

    // Anything without a viewer of its own: the largest thumbnail the
    // installed thumbnailers can make (HEIC, office files, fonts…), or the
    // file's type and a pointer to its app.
    Component {
        id: otherView

        Item {
            id: otherRoot
            Image {
                id: thumb
                anchors.fill: parent
                anchors.margins: 32
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                source: win.item.path && !win.invalidLink ? Format.thumb(win.item.path, win.item.mime, 1024, win.item.modified) : ""
                visible: status === Image.Ready
            }
            ColumnLayout {
                anchors.centerIn: parent
                visible: !thumb.visible
                spacing: 14
                Glyph {
                    Layout.alignment: Qt.AlignHCenter
                    name: Format.itemGlyph(win.item)
                    kind: win.item.kind || ""
                    mime: win.item.mime || ""
                    size: Math.min(120, Math.max(48, Math.floor(otherRoot.height * 0.25)))
                    scaled: false
                    stroke: 1.1
                    color: theme.secondaryForeground
                }
                StashText {
                    Layout.alignment: Qt.AlignHCenter
                    text: {
                        return win.invalidLink ? Format.summary(win.item, previewer.type) : (win.item.extension || "")
                    }
                    visible: text.length > 0
                    color: theme.accent
                    font.weight: Font.DemiBold
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: Math.max(0, Math.min(otherRoot.width - 96, 640))
                    visible: win.invalidLink && (win.item.linkTarget || "").length > 0
                    spacing: 8
                    //: Where a symbolic link points.
                    StashText {
                        text: qsTr("Target")
                        color: theme.secondaryForeground
                    }
                    StashText {
                        Layout.fillWidth: true
                        text: Format.homeless(win.item.linkTarget, previewer.home)
                        elide: Text.ElideMiddle
                        color: theme.foreground
                    }
                }
                StashText {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: Math.max(0, otherRoot.width - 48)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: !win.invalidLink
                    text: thumb.status === Image.Loading ? qsTr("Making a preview…") : qsTr("No preview for this type. Press ⏎ to open it.")
                    color: theme.secondaryForeground
                }
            }
        }
    }
}
