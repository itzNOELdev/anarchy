import QtQuick

// The menu of a folder in the sidebar's Home or Pinned section: Rename…,
// Hide (taking it out of Home, until Show in Home in its own menu puts it
// back) or Unpin, and Trash, which with Shift held becomes Delete… (for
// good, after asking).
StashMenu {
    id: menu
    trackShift: true

    // The sidebar's row for the folder: {name, path}, and whether it's
    // pinned rather than one of home's own.
    property var place: ({})
    property bool pinned: false
    readonly property var section: pinned ? places.pinned : places.places
    readonly property int pinIndex: section.findIndex(row => row.path === place.path)

    signal renameRequested(string path)
    signal trashRequested(string path)
    signal deleteRequested(string path)
    signal movePinRequested(string path, string destination)
    signal openInTabRequested(string path, bool activate)

    // Opens at the pointer (`at`, in the window), or (from the keyboard)
    // beside the row, with its first entry already highlighted. When opened
    // via Shift+F10, ignore the Shift key that opened the menu until it is
    // released and pressed again.
    function show(row, isPinned, near, at, ignoreInitialShift) {
        place = row
        pinned = isPinned
        syncShift(ignoreInitialShift)
        openAt(near, at)
        currentIndex = 0
    }

    StashMenuItem {
        text: qsTr("Rename…")
        onTriggered: menu.renameRequested(menu.place.path)
    }
    StashMenuItem {
        shown: typeof chooser === "undefined" || !chooser
        text: qsTr("Open in New Tab")
        onTriggered: menu.openInTabRequested(menu.place.path, true)
    }
    StashMenuItem {
        shown: typeof chooser === "undefined" || !chooser
        text: qsTr("Open in Background Tab")
        onTriggered: menu.openInTabRequested(menu.place.path, false)
    }
    StashMenuItem {
        text: menu.pinned ? qsTr("Unpin") : qsTr("Hide")
        onTriggered: menu.pinned ? places.unpin(menu.place.path) : places.hideFromHome(menu.place.path)
    }
    StashMenuItem {
        shown: menu.section.length > 1
        enabled: menu.pinIndex > 0
        text: qsTr("Move Up")
        onTriggered: menu.movePinRequested(menu.place.path, menu.section[menu.pinIndex - 1].path)
    }
    StashMenuItem {
        shown: menu.section.length > 1
        enabled: menu.pinIndex >= 0 && menu.pinIndex < menu.section.length - 1
        text: qsTr("Move Down")
        onTriggered: menu.movePinRequested(menu.place.path, menu.section[menu.pinIndex + 1].path)
    }
    MenuLine { }
    StashMenuItem {
        text: menu.shifted ? qsTr("Delete…") : qsTr("Trash")
        onTriggered: menu.shifted ? menu.deleteRequested(menu.place.path) : menu.trashRequested(menu.place.path)
    }
}
