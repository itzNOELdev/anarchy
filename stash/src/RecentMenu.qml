import QtQuick

// Actions for the Recents view in the sidebar.
StashMenu {
    id: recentMenu

    signal clearRequested()

    function show(near, at) {
        openAt(near, at)
        currentIndex = 0
    }

    StashMenuItem {
        text: qsTr("Clear Recents")
        onTriggered: recentMenu.clearRequested()
    }
}
