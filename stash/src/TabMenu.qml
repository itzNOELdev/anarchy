import QtQuick

// Context menu for a tab in TabStrip.qml.
StashMenu {
    id: menu

    property var host: null
    property var tabModel: null
    property bool isRight: false
    property var pageId: 0
    property bool pinned: false
    property string tabTitle: ""

    function show(id, isPinned, title, near, at) {
        pageId = id
        pinned = isPinned
        tabTitle = title
        openAt(near, at)
    }

    StashMenuItem {
        text: qsTr("New Tab")
        keys: "Ctrl+T"
        onTriggered: windows.newTab(menu.host, menu.isRight, "", true)
    }
    StashMenuItem {
        text: qsTr("Duplicate Tab")
        onTriggered: windows.duplicateTab(menu.host, menu.isRight, menu.pageId)
    }
    StashMenuItem {
        text: menu.pinned ? qsTr("Unpin Tab") : qsTr("Pin Tab")
        onTriggered: windows.togglePinTab(menu.host, menu.isRight, menu.pageId)
    }
    MenuLine { }
    StashMenuItem {
        shown: !!menu.host
        text: menu.host && menu.host.split ? qsTr("Move to Other Pane") : qsTr("Move to New Split")
        onTriggered: {
            if (!menu.host)
                return
            if (!menu.host.split) {
                const start = menu.host.activePane ? menu.host.activePane.paneBackend.path : ""
                const target = windows.openSplit(menu.host, start)
                if (target)
                    menu.host.attachRightPane(target)
                const dstTabs = windows.tabsFor(menu.host, true)
                const placeholderId = dstTabs ? dstTabs.activePageId : 0
                if (windows.transferTab(menu.host, menu.isRight, menu.pageId, menu.host, true, 0) && placeholderId)
                    windows.closeTab(menu.host, true, placeholderId, true)
                return
            }
            windows.transferTab(menu.host, menu.isRight, menu.pageId, menu.host, !menu.isRight, -1)
        }
    }
    StashMenuItem {
        shown: !!menu.tabModel && (menu.tabModel.count > 1 || (!!menu.host && menu.host.split))
        text: qsTr("Move to New Window")
        onTriggered: windows.detachTab(menu.host, menu.isRight, menu.pageId)
    }
    MenuLine { }
    StashMenuItem {
        enabled: !!menu.host && windows.closedTabCount(menu.host) > 0
        text: qsTr("Reopen Closed Tab")
        keys: "Ctrl+Shift+T"
        onTriggered: windows.reopenTab(menu.host, menu.isRight)
    }
    StashMenuItem {
        text: menu.pinned ? qsTr("Close Tab…") : qsTr("Close Tab")
        keys: "Ctrl+W"
        onTriggered: windows.closeTab(menu.host, menu.isRight, menu.pageId, false)
    }
    StashMenuItem {
        enabled: !!menu.tabModel && menu.tabModel.count > 1
        text: qsTr("Close Other Tabs")
        onTriggered: windows.closeOtherTabs(menu.host, menu.isRight, menu.pageId)
    }
}
