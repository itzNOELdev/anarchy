import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Stash 1.0

// A pane's tab strip, tucked directly below its path bar and strictly right of
// the sidebar so the sidebar keeps its full width. Hidden when there is only
// one unpinned tab and always suppressed in portal file choosers.
Rectangle {
    id: strip

    property var tabModel: null
    property bool isRight: false
    readonly property var host: ApplicationWindow.window
    readonly property bool shown: !chooser && !!tabModel && tabModel.showStrip
    readonly property int barHeight: Math.round(34 * theme.textScale)
    readonly property int animDuration: theme.reduceMotion || theme.openDuration <= 0
        ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2))
    property real reveal: shown ? 1 : 0
    Behavior on reveal { NumberAnimation { duration: strip.animDuration; easing.type: Easing.OutCubic } }

    visible: shown || reveal > 0.01
    enabled: shown
    implicitHeight: Math.round(barHeight * reveal)
    height: implicitHeight
    color: theme.background
    clip: true

    // While dragging files over a tab, temporarily peek into that tab after a
    // short hover; leaving the strip or cancelling restores the previous tab.
    property var peekOriginId: 0
    property var peekTargetId: 0
    Timer {
        id: peekTimer
        interval: 550
        onTriggered: {
            if (!strip.tabModel || !strip.peekTargetId)
                return
            if (!strip.peekOriginId)
                strip.peekOriginId = strip.tabModel.activePageId
            strip.tabModel.activate(strip.peekTargetId)
        }
    }
    function cancelPeek(restore) {
        peekTimer.stop()
        if (restore && peekOriginId && strip.tabModel && strip.tabModel.activePageId !== peekOriginId)
            strip.tabModel.activate(peekOriginId)
        peekOriginId = 0
        peekTargetId = 0
    }

    // Ensures the active tab stays scrolled into view.
    function ensureActiveVisible() {
        if (!tabModel || tabModel.activeIndex < 0)
            return
        const item = tabRepeater.itemAt(tabModel.activeIndex)
        if (!item)
            return
        if (item.x < tabFlick.contentX)
            tabFlick.contentX = Math.max(0, item.x)
        else if (item.x + item.width > tabFlick.contentX + tabFlick.width)
            tabFlick.contentX = Math.max(0, item.x + item.width - tabFlick.width)
    }
    Connections {
        target: strip.tabModel
        function onActiveChanged() { Qt.callLater(strip.ensureActiveVisible) }
    }

    // Dropping a folder onto unused strip space opens a new tab; dropping a
    // file reveals it in its parent without moving anything.
    DropArea {
        id: emptyDrop
        anchors.fill: parent
        keys: ["text/uri-list", "application/x-stash-tab"]
        onExited: strip.cancelPeek(true)
        onDropped: (drop) => {
            strip.cancelPeek(false)
            if (drop.formats.indexOf("application/x-stash-tab") >= 0 && windows.hasActiveTabDrag()) {
                if (windows.dropActiveTabDrag(strip.host, strip.isRight, -1))
                    drop.acceptProposedAction()
                return
            }
            if (drop.hasUrls && windows.dropIntoTabStrip(strip.host, strip.isRight, drop.urls))
                drop.accept(Qt.LinkAction)
        }
    }

    Rectangle {
        visible: emptyDrop.containsDrag
        anchors.fill: parent
        color: Qt.alpha(theme.accent, 0.08)
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: strip.barHeight
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        spacing: 2

        Flickable {
            id: tabFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: tabRow.implicitWidth
            contentHeight: height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            acceptedButtons: Qt.NoButton

            Row {
                id: tabRow
                height: tabFlick.height
                spacing: 2

                Repeater {
                    id: tabRepeater
                    model: strip.tabModel
                    delegate: Rectangle {
                        id: tab
                        required property int index
                        required property var pageId
                        required property string displayTitle
                        required property string displayPath
                        required property string icon
                        required property bool pinned
                        required property bool active
                        required property bool loading
                        required property bool missing

                        objectName: "tabItem"
                        readonly property bool hovered: tabHover.hovered && InputMode.pointer
                        readonly property int maxTabWidth: Math.round(220 * theme.textScale)
                        readonly property int minTabWidth: pinned ? Math.round(42 * theme.textScale) : Math.round(108 * theme.textScale)
                        height: tabRow.height - 4
                        y: 2
                        width: pinned
                            ? Math.max(minTabWidth, tabLabel.visible ? Math.min(maxTabWidth, Math.ceil(contentRow.implicitWidth) + 20) : Math.round(42 * theme.textScale))
                            : Math.min(maxTabWidth, Math.max(minTabWidth, Math.ceil(contentRow.implicitWidth) + 22))
                        radius: Math.min(6, theme.radius)
                        color: active ? Qt.alpha(theme.accent, 0.14)
                             : hovered || tabDrop.containsDrag ? Qt.alpha(theme.foreground, 0.07)
                             : "transparent"
                        Accessible.role: Accessible.PageTab
                        Accessible.name: (pinned ? qsTr("Pinned: ") : "") + displayTitle + " — " + displayPath

                        Behavior on color {
                            ColorAnimation { duration: theme.reduceMotion ? 0 : Math.max(1, theme.openDuration / 2) }
                        }

                        // Subtle accent bottom edge on the active tab.
                        Rectangle {
                            visible: tab.active
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            height: 2
                            color: theme.accent
                        }

                        RowLayout {
                            id: contentRow
                            anchors.fill: parent
                            anchors.leftMargin: tab.pinned ? 10 : 10
                            anchors.rightMargin: tab.pinned ? 10 : 4
                            spacing: 6

                            Glyph {
                                name: tab.pinned ? "pin" : tab.icon
                                size: 14
                                color: tab.missing ? theme.red
                                     : tab.active ? theme.accent
                                     : theme.secondaryForeground
                            }
                            StashText {
                                id: tabLabel
                                visible: !tab.pinned || tab.active
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: tab.displayTitle
                                size: 12
                                font.weight: tab.active ? Font.DemiBold : Font.Normal
                                color: tab.missing ? theme.red
                                     : tab.active ? theme.brightForeground
                                     : theme.foreground
                                elide: Text.ElideMiddle
                                horizontalAlignment: Text.AlignLeft
                            }
                            Spinner {
                                visible: tab.loading
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                            }
                            IconButton {
                                objectName: "tabCloseButton"
                                visible: !tab.pinned && (tab.active || tab.hovered)
                                glyph: "close"
                                glyphSize: 12
                                implicitWidth: Math.round(22 * theme.textScale)
                                implicitHeight: Math.round(22 * theme.textScale)
                                text: qsTr("Close tab %1").arg(tab.displayTitle)
                                onClicked: windows.closeTab(strip.host, strip.isRight, tab.pageId, false)
                            }
                        }

                        // Hover tooltip shows full safe location.
                        StashToolTip {
                            visible: tab.hovered && !tabDrag.active
                            text: tab.missing ? qsTr("%1 (unavailable)").arg(tab.displayPath) : tab.displayPath
                        }

                        HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }

                        // Left click activates; middle click closes (or prompts if pinned); right click opens menu.
                        TapHandler {
                            acceptedButtons: Qt.LeftButton
                            onTapped: {
                                strip.cancelPeek(false)
                                windows.activateTab(strip.host, strip.isRight, tab.pageId)
                            }
                        }
                        TapHandler {
                            acceptedButtons: Qt.MiddleButton
                            onTapped: windows.closeTab(strip.host, strip.isRight, tab.pageId, false)
                        }
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: (point) => {
                                tabMenuLoader.active = true
                                tabMenuLoader.item.show(tab.pageId, tab.pinned, tab.displayTitle, null, point.scenePosition)
                            }
                        }

                        // Drag a tab to reorder within its pane or move to another pane/window.
                        Item {
                            id: dragProxy
                            Drag.dragType: Drag.Automatic
                            Drag.supportedActions: Qt.MoveAction
                            Drag.mimeData: ({ "application/x-stash-tab": String(tab.pageId) })
                            Drag.onActiveChanged: {
                                if (!Drag.active)
                                    windows.endTabDrag()
                            }
                        }
                        DragHandler {
                            id: tabDrag
                            target: null
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onActiveChanged: {
                                if (active) {
                                    windows.beginTabDrag(strip.host, strip.isRight, tab.pageId)
                                    dragProxy.Drag.active = true
                                } else {
                                    dragProxy.Drag.active = false
                                    windows.endTabDrag()
                                }
                            }
                        }

                        DropArea {
                            id: tabDrop
                            anchors.fill: parent
                            keys: ["application/x-stash-tab", "text/uri-list"]
                            onEntered: (drag) => {
                                if (drag.formats.indexOf("text/uri-list") >= 0) {
                                    strip.peekTargetId = tab.pageId
                                    peekTimer.restart()
                                }
                            }
                            onExited: {
                                if (strip.peekTargetId === tab.pageId)
                                    peekTimer.stop()
                            }
                            onDropped: (drop) => {
                                strip.cancelPeek(false)
                                if (drop.formats.indexOf("application/x-stash-tab") >= 0 && windows.hasActiveTabDrag()) {
                                    if (windows.dropActiveTabDrag(strip.host, strip.isRight, tab.index))
                                        drop.acceptProposedAction()
                                    return
                                }
                                // Dragging files over a tab peeks without mutating anything.
                                drop.accepted = false
                            }
                        }
                    }
                }
            }
        }

        // New tab button.
        IconButton {
            objectName: "newTabButton"
            glyph: "add"
            glyphSize: 14
            implicitWidth: Math.round(28 * theme.textScale)
            implicitHeight: Math.round(28 * theme.textScale)
            text: qsTr("New Tab (Ctrl+T)")
            onClicked: windows.newTab(strip.host, strip.isRight, "", true)
        }

        // Overflow list when tabs exceed visible width.
        IconButton {
            id: overflowButton
            objectName: "tabOverflowButton"
            visible: tabFlick.contentWidth > tabFlick.width + 1
            glyph: "forward"
            rotation: 90
            glyphSize: 12
            implicitWidth: Math.round(24 * theme.textScale)
            implicitHeight: Math.round(28 * theme.textScale)
            text: qsTr("All tabs")
            onClicked: {
                overflowMenu.openAt(overflowButton, null)
            }
        }
    }

    StashMenu {
        id: overflowMenu
        Instantiator {
            model: strip.tabModel
            delegate: StashMenuItem {
                required property var pageId
                required property string displayTitle
                required property bool active
                required property bool pinned
                text: (pinned ? "★ " : "") + displayTitle
                checked: active
                onTriggered: windows.activateTab(strip.host, strip.isRight, pageId)
            }
            onObjectAdded: (index, object) => overflowMenu.insertItem(index, object)
            onObjectRemoved: (index, object) => overflowMenu.removeItem(object)
        }
    }

    Loader {
        id: tabMenuLoader
        active: false
        visible: false
        source: "TabMenu.qml"
        onLoaded: {
            item.isRight = Qt.binding(() => strip.isRight)
            item.tabModel = Qt.binding(() => strip.tabModel)
            item.host = Qt.binding(() => strip.host)
        }
    }

    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: Qt.alpha(theme.foreground, 0.12)
    }
}
