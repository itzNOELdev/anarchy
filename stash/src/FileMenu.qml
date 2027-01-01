import QtQuick
import QtQuick.Dialogs

// The right-click menu. On an item: Open, Run (for programs), Open With
// (each app that can, and any other that takes a file or a folder), Preview,
// Rename, Duplicate, Copy, Cut, Paste Into, Copy Path, Compress, Extract
// (for archives), Make Executable (for one's own files), Burn (for disk
// images), plugins' own actions for it, Share (whatever plugins offer for
// it), Pin, Terminal, Trash. On empty space: Undo, Paste, New Folder, Copy
// Path, Terminal, hidden files. In the trash: Restore, Empty Trash and
// Delete…, without the entries that change files or plugins' actions. On a
// plugin's item: Open, and nothing for files. Entries show their keys, so
// the menu also teaches the shortcuts.
StashMenu {
    id: fileMenu
    trackShift: true

    // What was clicked ({path, name, isDir}), or null for empty space.
    property var target: null
    // The folder the click happened in.
    property string folder

    signal renameRequested(var target)
    signal newDocumentRequested(string folder, string source)
    signal newFolderRequested(string folder)
    signal deleteRequested(var paths)
    signal nearbyRequested(var paths)
    signal emptyTrashRequested()
    signal pinRequested(string path)
    // A file, and its type (empty when the menu didn't read one), to open
    // in an app other than those that say they can.
    signal openWithRequested(string path, string mime)
    signal newTabRequested(string path, bool activate)
    signal openInOtherPaneRequested(string path)
    signal copyToOtherPaneRequested(var paths)
    signal moveToOtherPaneRequested(var paths)
    signal compareRequested()
    signal swapPanesRequested()
    signal manageTagsRequested()
    signal revealOriginalRequested(string path)
    property bool isRightPane: false
    property var hostWindow: null
    readonly property string otherDest: !!hostWindow && hostWindow.split ? windows.otherPanePath(hostWindow, isRightPane) : ""
    function menuShown(actionId) {
        if (typeof actionRegistry === "undefined" || !actionRegistry)
            return true
        void actionRegistry.menuRevision
        return actionRegistry.isMenuItemVisible(actionId)
    }
    function actionKey(actionId, fallback) {
        if (typeof actionRegistry === "undefined" || !actionRegistry)
            return fallback
        void actionRegistry.keymapRevision
        return actionRegistry.primaryShortcut(actionId) || fallback
    }
    function applyMenuOrder() {
        if (typeof actionRegistry === "undefined" || !actionRegistry)
            return
        const layout = actionRegistry.menuLayout()
        const order = {}
        for (let i = 0; i < layout.length; ++i)
            order[layout[i].id] = i
        // Collect items that carry an actionId and reorder them relative to each other.
        const slots = []
        const keyed = []
        for (let i = 0; i < count; ++i) {
            const it = itemAt(i)
            if (it && it.actionId && order[it.actionId] !== undefined) {
                slots.push(i)
                keyed.push({ item: it, rank: order[it.actionId] })
            }
        }
        if (keyed.length <= 1)
            return
        keyed.sort((a, b) => a.rank - b.rank)
        for (let k = 0; k < keyed.length; ++k) {
            const cur = itemAt(slots[k])
            if (cur !== keyed[k].item) {
                for (let j = slots[k] + 1; j < count; ++j) {
                    if (itemAt(j) === keyed[k].item) {
                        moveItem(j, slots[k])
                        break
                    }
                }
            }
        }
    }
    // A program, and whether to run it in a terminal.
    signal runRequested(string path, bool inTerminal)
    // A disk image, and the drive (from fileOps.burnTargets) to burn it to.
    signal burnRequested(string path, var drive)
    // In the trash the menu is about getting things back, or letting go.
    readonly property bool trashView: fileOps.inTrash(folder)
    // Plugins' views list items, which only open.
    readonly property bool forFiles: !folder.startsWith("plugin:")

    // Named for…, not on…: QML treats on… names as signal handlers, and an
    // onFolder beside the folder property never updated.
    readonly property bool forItem: !!target && target.path !== undefined
    readonly property bool forFolder: forItem && target.isDir === true
    // The item's type and its apps, resolved as the menu opens rather than on
    // a live binding to backend.details (so a closed menu never re-runs when
    // later selections change backend.details, and never falls back to
    // synchronous content sniffing on the UI thread).
    property string targetMime: ""
    property var apps: []
    // Opening an archive extracts it (as Backend::open does), so Open says
    // Extract; a file chooser picks it instead, and a plugin opens its own.
    readonly property bool extractsOnOpen: forItem && forFiles && !forFolder && (typeof chooser === "undefined" || !chooser) && fileOps.canExtract([target.path])
                                           && !fileOps.inTrash(target.path)
    // A file or a folder opens in any app that takes one: a folder too, so
    // a project opens in an editor from here, and the dialog is there even
    // when no app claims the type.
    readonly property bool canOpenWith: forItem && forFiles && targetMime !== "inode/symlink"
    // A selected item in the folder being shown stands for the whole
    // selection, so Copy, Compress or Delete act on all of it. Computed as
    // the menu opens rather than on a binding to a stale item snapshot.
    property bool forSelection: false
    property var paths: []
    // One disk image, and the drives it could be burned to, asked of udisks
    // as the menu opens rather than on every binding.
    property bool canBurn: false
    property var burnTargets: []
    // Whether these are one's own files that can be made to run or not, and
    // whether they all run now, asked as the menu opens.
    property bool canRun: false
    property bool runs: false
    // What the item is as a program, asked as the menu opens: its first entry
    // runs it the way that suits it, an app on its own and anything else in a
    // terminal, where what it prints shows. Open With has the other way.
    property var program: ({})
    readonly property bool isProgram: program.kind !== undefined
    readonly property bool runsAlone: program.kind === "app"

    // Opens at the pointer (`at`, in the window), or (from the keyboard,
    // Alt+Return) beside the item it's about. When opened via Shift+F10,
    // ignore the Shift key that opened the menu until it is released and
    // pressed again.
    function show(clicked, where, near, at, ignoreInitialShift) {
        target = clicked
        folder = where
        targetMime = !forItem ? ""
                   : (backend.details.path === target.path && backend.details.mime)
                     || target.mime || (forFolder ? "inode/directory" : "application/octet-stream")
        apps = canOpenWith ? fileOps.appsFor(target.path, targetMime) : []
        forSelection = forItem && folder === backend.path && backend.folder.selectedCount > 1
                       && backend.folder.isSelected(backend.folder.indexOfPath(target.path))
        paths = !forItem ? [] : forSelection ? backend.folder.selectedPaths() : [target.path]
        syncShift(ignoreInitialShift)
        // Not in the trash, where the menu is about getting things back.
        actions = forItem && forFiles && !trashView ? plugins.actionsFor(paths) : []
        // Empty space among a plugin's items has nothing to offer.
        if (!forItem && !forFiles)
            return
        canBurn = forItem && forFiles && !trashView && !forSelection && fileOps.canBurn(target.path)
        burnTargets = canBurn ? fileOps.burnTargets(target.path) : []
        canRun = forItem && forFiles && !trashView && fileOps.canSetExecutable(paths)
        runs = canRun && fileOps.executable(paths)
        program = forItem && forFiles && !forFolder && !forSelection && !trashView ? fileOps.program(target.path) : ({})
        // Submenus (Open With, Share, Burn) show only when they apply.
        // Menu makes their entries itself, so they're set here rather than
        // bound where they're declared. A plugin's own submenus are made
        // only when they apply, so they always show.
        for (let i = 0; i < count; ++i) {
            const entry = itemAt(i)
            if (entry && entry.subMenu)
                entry.shown = entry.subMenu === shareMenu ? canShare
                            : entry.subMenu === burnMenu ? canBurn
                            : entry.subMenu === copyAsMenu ? (forFiles && !trashView)
                            : entry.subMenu === tagsMenu ? (forItem && forFiles && !trashView && typeof tagStore !== "undefined" && !!tagStore)
                            : entry.subMenu === folderColorMenu ? (forFolder && forFiles && !trashView && typeof sidebarConfig !== "undefined" && !!sidebarConfig)
                            : entry.subMenu === sidebarSectionMenu ? (forItem && forFiles && !trashView && typeof sidebarConfig !== "undefined" && !!sidebarConfig && sidebarConfig.customSections.length > 0)
                            : entry.subMenu === linksMenu ? (forItem && forFiles && !trashView && typeof opsCenter !== "undefined" && !!opsCenter)
                            : entry.subMenu === recentDestMenu ? (forItem && forFiles && !trashView && typeof opsCenter !== "undefined" && !!opsCenter && opsCenter.recentDestinations.length > 0)
                            : entry.subMenu === recentMoveMenu ? (forItem && forFiles && !trashView && typeof opsCenter !== "undefined" && !!opsCenter && opsCenter.recentDestinations.length > 0)
                            : entry.subMenu === documentMenu ? !forItem && !trashView && folder.startsWith("/")
                            : entry.subMenu === openWithMenu ? canOpenWith : true
        }
        applyMenuOrder()
        openAt(near, at)
    }

    // Names the change it undoes ("Undo Rename"), whichever window made it.
    StashMenuItem {
        shown: !fileMenu.forItem && fileOps.undoName.length > 0
        text: fileOps.undoName
        keys: "Ctrl+Z"
        onTriggered: fileOps.undo()
    }
    MenuLine { shown: !fileMenu.forItem && fileOps.undoName.length > 0 }
    StashMenuItem {
        shown: fileMenu.forItem && fileMenu.trashView
        text: fileMenu.forSelection ? qsTr("Restore %Ln Items", "", fileMenu.paths.length) : qsTr("Restore")
        onTriggered: fileOps.restore(fileMenu.paths)
    }
    // On an item too: the keyboard's menu is always on one, while there's
    // one in the trash.
    StashMenuItem {
        shown: fileMenu.trashView
        text: qsTr("Empty Trash…")
        onTriggered: fileMenu.emptyTrashRequested()
    }
    StashMenuItem {
        // Return runs a program nothing opens, and Run below says so.
        readonly property bool runs: fileMenu.isProgram && !app
        shown: fileMenu.forItem && fileMenu.targetMime !== "inode/symlink" && !runs
        // Names the app it opens in: "Open with Plain".
        readonly property string app: fileMenu.forItem && !fileMenu.forFolder ? fileOps.defaultAppName(fileMenu.targetMime) : ""
        //: %1 is the name of the app the file opens in, like "Plain".
        text: fileMenu.forFolder ? qsTr("Open Folder") : fileMenu.extractsOnOpen ? qsTr("Extract")
              : app ? qsTr("Open With %1").arg(app) : qsTr("Open")
        keys: "⏎"
        onTriggered: backend.open(fileMenu.target.path)
    }
    StashMenuItem {
        shown: fileMenu.forFolder && (typeof chooser === "undefined" || !chooser)
        text: qsTr("Open in New Tab")
        onTriggered: fileMenu.newTabRequested(fileMenu.target.path, true)
    }
    StashMenuItem {
        shown: fileMenu.forFolder && (typeof chooser === "undefined" || !chooser)
        text: qsTr("Open in Background Tab")
        onTriggered: fileMenu.newTabRequested(fileMenu.target.path, false)
    }
    StashMenuItem {
        shown: !fileMenu.forItem && (typeof chooser === "undefined" || !chooser)
        text: qsTr("New Tab")
        keys: "Ctrl+T"
        onTriggered: fileMenu.newTabRequested(fileMenu.folder, true)
    }
    StashMenuItem {
        shown: (typeof chooser === "undefined" || !chooser) && (fileMenu.forFolder || !fileMenu.forItem)
        text: fileMenu.forFolder ? qsTr("Open in Other Pane") : qsTr("Show This Location in Other Pane")
        onTriggered: fileMenu.openInOtherPaneRequested(fileMenu.forFolder ? fileMenu.target.path : fileMenu.folder)
    }
    StashMenuItem {
        shown: (typeof chooser === "undefined" || !chooser) && fileMenu.forItem && fileMenu.forFiles && !fileMenu.trashView && !!fileMenu.hostWindow && fileMenu.hostWindow.split
        enabled: fileMenu.otherDest.length > 0
        text: qsTr("Copy to Other Pane")
        onTriggered: fileMenu.copyToOtherPaneRequested(fileMenu.paths)
    }
    StashMenuItem {
        shown: (typeof chooser === "undefined" || !chooser) && fileMenu.forItem && fileMenu.forFiles && !fileMenu.trashView && !!fileMenu.hostWindow && fileMenu.hostWindow.split
        enabled: fileMenu.otherDest.length > 0
        text: qsTr("Move to Other Pane")
        onTriggered: fileMenu.moveToOtherPaneRequested(fileMenu.paths)
    }
    StashMenuItem {
        shown: (typeof chooser === "undefined" || !chooser) && !fileMenu.forItem && !!fileMenu.hostWindow && fileMenu.hostWindow.split
        text: qsTr("Compare Folders…")
        onTriggered: fileMenu.compareRequested()
    }
    StashMenuItem {
        shown: (typeof chooser === "undefined" || !chooser) && !fileMenu.forItem && !!fileMenu.hostWindow && fileMenu.hostWindow.split
        text: qsTr("Swap Panes")
        onTriggered: fileMenu.swapPanesRequested()
    }
    StashMenuItem {
        shown: fileMenu.isProgram
        text: fileMenu.runsAlone ? qsTr("Run") : qsTr("Run in Terminal")
        keys: fileMenu.isProgram && !fileOps.defaultAppName(fileMenu.targetMime) ? "⏎" : ""
        onTriggered: fileMenu.runRequested(fileMenu.target.path, !fileMenu.runsAlone)
    }
    // Every app that says it can open this type, the default first.
    StashMenu {
        id: openWithMenu
        title: qsTr("Open With")
        Instantiator {
            model: fileMenu.apps
            delegate: StashMenuItem {
                required property var modelData
                text: modelData.isDefault ? qsTr("%1 (default)").arg(modelData.name) : modelData.name
                onTriggered: fileOps.openWith(fileMenu.target.path, modelData.id)
            }
            onObjectAdded: (index, object) => openWithMenu.insertItem(index, object)
            onObjectRemoved: (index, object) => openWithMenu.removeItem(object)
        }
        // The other way to run a program, then the rest of what's installed,
        // for a type an app doesn't claim but can still read, or one no app
        // claims at all.
        MenuLine { shown: fileMenu.apps.length > 0 }
        StashMenuItem {
            shown: fileMenu.isProgram
            text: fileMenu.runsAlone ? qsTr("Run in Terminal") : qsTr("Run Without a Terminal")
            onTriggered: fileMenu.runRequested(fileMenu.target.path, fileMenu.runsAlone)
        }
        StashMenuItem {
            text: qsTr("Other Application…")
            onTriggered: fileMenu.openWithRequested(fileMenu.target.path, fileMenu.targetMime)
        }
    }
    StashMenuItem {
        property string actionId: "file.preview"
        shown: fileMenu.forItem && fileMenu.forFiles && fileMenu.menuShown("file.preview")
        text: qsTr("Preview")
        keys: fileMenu.actionKey("file.preview", "Space")
        onTriggered: backend.togglePreview(fileMenu.target.path)
    }
    StashMenuItem {
        shown: fileMenu.forItem && fileMenu.forFiles && backend.folder.query.length > 0
        text: qsTr("Reveal Original")
        onTriggered: fileMenu.revealOriginalRequested(fileMenu.target.path)
    }
    StashMenuItem {
        property string actionId: "file.pinFolder"
        shown: fileMenu.forFolder && fileMenu.menuShown("file.pinFolder")
        text: fileMenu.forFolder && places.isPinned(fileMenu.target.path) ? qsTr("Unpin") : qsTr("Pin")
        keys: fileMenu.actionKey("file.pinFolder", "Ctrl+P")
        onTriggered: fileMenu.pinRequested(fileMenu.target.path)
    }
    StashMenu {
        id: folderColorMenu
        title: qsTr("Folder Color & Icon")
        FileDialog {
            id: iconPicker
            title: qsTr("Choose Local Icon (SVG, PNG, WebP)")
            nameFilters: [qsTr("Icons (*.svg *.png *.webp)")]
            onAccepted: {
                if (typeof sidebarConfig === "undefined" || !sidebarConfig || !fileMenu.target)
                    return
                const local = selectedFile.toString().replace(/^file:\/\//, "")
                const cur = sidebarConfig.itemStyle(fileMenu.target.path)
                sidebarConfig.setItemStyle(fileMenu.target.path, (cur && cur.color) ? cur.color : "", decodeURIComponent(local))
            }
        }
        Repeater {
            model: [
                { id: "red", label: qsTr("Red") },
                { id: "orange", label: qsTr("Orange") },
                { id: "yellow", label: qsTr("Yellow") },
                { id: "green", label: qsTr("Green") },
                { id: "cyan", label: qsTr("Cyan") },
                { id: "blue", label: qsTr("Blue") },
                { id: "magenta", label: qsTr("Magenta") }
            ]
            StashMenuItem {
                required property var modelData
                text: modelData.label
                onTriggered: if (typeof sidebarConfig !== "undefined" && sidebarConfig && fileMenu.target) {
                    const cur = sidebarConfig.itemStyle(fileMenu.target.path)
                    sidebarConfig.setItemStyle(fileMenu.target.path, modelData.id, (cur && cur.icon) ? cur.icon : "")
                }
            }
        }
        MenuLine { }
        StashMenuItem {
            text: qsTr("Choose Custom Icon…")
            onTriggered: iconPicker.open()
        }
        StashMenuItem {
            text: qsTr("Reset Color & Icon")
            onTriggered: if (typeof sidebarConfig !== "undefined" && sidebarConfig && fileMenu.target)
                sidebarConfig.clearItemStyle(fileMenu.target.path)
        }
    }
    StashMenu {
        id: sidebarSectionMenu
        title: qsTr("Add to Sidebar Section")
        Repeater {
            model: typeof sidebarConfig !== "undefined" && sidebarConfig ? sidebarConfig.customSections : []
            StashMenuItem {
                required property var modelData
                text: modelData.title
                onTriggered: if (typeof sidebarConfig !== "undefined" && sidebarConfig && fileMenu.target)
                    sidebarConfig.addBookmark(modelData.id, fileMenu.forFolder ? "folder" : "file", fileMenu.target.path, fileMenu.target.name)
            }
        }
    }
    // A folder of home's hidden from its sidebar section goes back there.
    StashMenuItem {
        shown: fileMenu.forFolder && places.hiddenFromHome(fileMenu.target.path)
        text: qsTr("Show in Home")
        onTriggered: places.showInHome(fileMenu.target.path)
    }
    MenuLine { shown: fileMenu.forItem && fileMenu.forFiles }
    StashMenuItem {
        shown: !fileMenu.trashView && fileMenu.forItem && fileMenu.forFiles
        text: qsTr("Rename…")
        keys: "F2"
        onTriggered: fileMenu.renameRequested(fileMenu.target)
    }
    StashMenuItem {
        shown: fileMenu.forItem && fileMenu.forFiles && !fileMenu.trashView && fileMenu.folder.startsWith("/") && fileMenu.paths.length > 0
        text: qsTr("New Folder with Selection")
        onTriggered: {
            const name = fileOps.suggestNewFolderName(fileMenu.folder)
            if (!fileOps.createFolder(fileMenu.folder, name)) {
                const dest = fileMenu.folder + "/" + name
                fileOps.moveTo(fileMenu.paths, dest)
            }
        }
    }
    StashMenu {
        id: recentDestMenu
        title: qsTr("Copy To Recent")
        Repeater {
            model: typeof opsCenter !== "undefined" && opsCenter ? opsCenter.recentDestinations : []
            StashMenuItem {
                required property string modelData
                text: modelData
                onTriggered: fileOps.copyTo(fileMenu.paths, modelData)
            }
        }
    }
    StashMenu {
        id: recentMoveMenu
        title: qsTr("Move To Recent")
        Repeater {
            model: typeof opsCenter !== "undefined" && opsCenter ? opsCenter.recentDestinations : []
            StashMenuItem {
                required property string modelData
                text: modelData
                onTriggered: fileOps.moveTo(fileMenu.paths, modelData)
            }
        }
    }
    FileDialog {
        id: verifyPicker
        title: qsTr("Choose File to Compare Against")
        onAccepted: {
            if (typeof opsCenter === "undefined" || !opsCenter || !fileMenu.target)
                return
            const other = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
            const res = opsCenter.verifyCopy(fileMenu.target.path, other)
            if (res.match)
                backend.showNotice(qsTr("Verified identical (SHA-256)."))
            else
                backend.showMessage(res.reason || res.error || qsTr("Files do not match."))
        }
    }
    StashMenu {
        id: linksMenu
        title: qsTr("Create Link Here")
        StashMenuItem {
            text: qsTr("Symbolic Link")
            onTriggered: {
                const err = opsCenter.createSymlink(fileMenu.target.path, fileMenu.folder)
                if (err) backend.showMessage(err)
            }
        }
        StashMenuItem {
            enabled: !fileMenu.forFolder
            text: qsTr("Hard Link")
            onTriggered: {
                const err = opsCenter.createHardLink(fileMenu.target.path, fileMenu.folder)
                if (err) backend.showMessage(err)
            }
        }
    }
    StashMenuItem {
        shown: fileMenu.forFolder && fileMenu.forFiles && !fileMenu.trashView && typeof opsCenter !== "undefined" && !!opsCenter
        text: qsTr("Copy Folder Structure Only")
        onTriggered: {
            const res = opsCenter.copyDirectoryStructure(fileMenu.target.path, fileMenu.folder)
            if (res.ok) backend.showNotice(qsTr("Created %1 empty folder(s).").arg(res.foldersCreated))
            else backend.showMessage(res.error || qsTr("Could not copy folder structure."))
        }
    }
    StashMenuItem {
        shown: fileMenu.forItem && !fileMenu.forFolder && fileMenu.forFiles && !fileMenu.trashView && typeof opsCenter !== "undefined" && !!opsCenter
        text: qsTr("Compute SHA-256 Checksum")
        onTriggered: opsCenter.computeChecksumAsync(fileMenu.target.path, "sha256")
    }
    StashMenuItem {
        shown: fileMenu.forItem && !fileMenu.forFolder && fileMenu.forFiles && !fileMenu.trashView && typeof opsCenter !== "undefined" && !!opsCenter
        text: qsTr("Verify Copy Against…")
        onTriggered: verifyPicker.open()
    }
    StashMenuItem {
        shown: fileMenu.forFolder && fileMenu.forFiles && !fileMenu.trashView && !!fileMenu.hostWindow && !!fileMenu.hostWindow.openDuplicates
        text: qsTr("Find Duplicates…")
        onTriggered: fileMenu.hostWindow.openDuplicates(fileMenu.target.path)
    }
    StashMenuItem {
        shown: fileMenu.forItem && !fileMenu.forFolder && fileMenu.forFiles && !fileMenu.trashView
               && typeof storage !== "undefined" && !!storage && fileOps.canBurn(fileMenu.target.path)
        text: qsTr("Mount Image Read-Only")
        onTriggered: storage.mountIso(fileMenu.target.path)
    }
    StashMenuItem {
        shown: fileMenu.forItem && fileMenu.forFiles && !!fileMenu.hostWindow && !!fileMenu.hostWindow.openProperties
        text: qsTr("Properties…")
        onTriggered: fileMenu.hostWindow.openProperties(fileMenu.paths.length > 0 ? fileMenu.paths : [fileMenu.target.path])
    }
    StashMenuItem {
        shown: fileMenu.forFiles && !fileMenu.trashView && typeof gitProvider !== "undefined" && !!gitProvider && !!fileMenu.hostWindow && !!fileMenu.hostWindow.openGit
        text: qsTr("Git Status & Diff…")
        onTriggered: fileMenu.hostWindow.openGit(fileMenu.folder, fileMenu.forItem ? fileMenu.target.path : "")
    }
    StashMenuItem {
        property string actionId: "file.duplicate"
        shown: !fileMenu.trashView && fileMenu.forItem && fileMenu.forFiles && fileMenu.menuShown("file.duplicate")
        text: qsTr("Duplicate")
        keys: fileMenu.actionKey("file.duplicate", "Ctrl+Shift+D")
        onTriggered: fileOps.duplicate(fileMenu.target.path)
    }
    StashMenuItem {
        property string actionId: "file.addToShelf"
        shown: fileMenu.forItem && fileMenu.forFiles && !fileMenu.trashView && (typeof chooser === "undefined" || !chooser) && typeof shelf !== "undefined" && !!shelf && fileMenu.menuShown("file.addToShelf")
        text: qsTr("Add to Shelf")
        onTriggered: shelf.add(fileMenu.paths)
    }
    StashMenu {
        id: tagsMenu
        title: qsTr("Tags")
        function tagColor(name) {
            switch (name) {
            case "red": return theme.red
            case "orange": return "#d9822b"
            case "yellow": return theme.yellow
            case "green": return theme.green
            case "cyan": return theme.cyan
            case "magenta": return theme.magenta
            default: return theme.accent
            }
        }
        function isAssigned(tagName) {
            if (typeof tagStore === "undefined" || !tagStore || !fileMenu.target || !fileMenu.target.path)
                return false
            void tagStore.revision
            return tagStore.tagNamesFor(fileMenu.target.path).indexOf(tagName) >= 0
        }
        Repeater {
            model: typeof tagStore !== "undefined" && tagStore ? tagStore.tags : []
            StashMenuItem {
                required property var modelData
                checkable: true
                checked: tagsMenu.isAssigned(modelData.name)
                text: modelData.name
                onTriggered: if (typeof tagStore !== "undefined" && tagStore) tagStore.toggle(fileMenu.paths, modelData.id)
            }
        }
        MenuLine { shown: typeof tagStore !== "undefined" && !!tagStore && tagStore.tags.length > 0 }
        StashMenuItem {
            text: qsTr("Manage Tags…")
            onTriggered: fileMenu.manageTagsRequested()
        }
    }
    StashMenuItem {
        shown: fileMenu.forItem && fileMenu.forFiles
        text: qsTr("Copy")
        keys: "Ctrl+C"
        onTriggered: fileOps.copy(fileMenu.paths)
    }
    StashMenuItem {
        shown: !fileMenu.trashView && fileMenu.forItem && fileMenu.forFiles
        text: qsTr("Cut")
        keys: "Ctrl+X"
        onTriggered: fileOps.cut(fileMenu.paths)
    }
    StashMenuItem {
        shown: !fileMenu.trashView && (!fileMenu.forItem || fileMenu.forFolder)
        text: fileMenu.forFolder ? qsTr("Paste Into Folder") : qsTr("Paste")
        keys: fileMenu.forItem ? "" : "Ctrl+V"
        enabled: fileOps.canPaste
        onTriggered: fileOps.paste(fileMenu.forItem ? fileMenu.target.path : fileMenu.folder)
    }
    StashMenuItem {
        shown: !fileMenu.trashView && (!fileMenu.forItem || fileMenu.forFolder) && (fileMenu.forItem ? fileMenu.target.path : fileMenu.folder).startsWith("/")
        enabled: fileOps.canPaste
        text: qsTr("Paste as Symbolic Links")
        onTriggered: fileOps.pasteSymlinks(fileMenu.forItem ? fileMenu.target.path : fileMenu.folder)
    }
    StashMenuItem {
        shown: fileMenu.forFiles
        text: qsTr("Copy Path")
        keys: "Ctrl+Shift+C"
        onTriggered: fileOps.yank(fileMenu.forItem ? fileMenu.paths : [fileMenu.folder])
    }
    StashMenu {
        id: copyAsMenu
        title: qsTr("Copy As")
        StashMenuItem {
            text: qsTr("Copy Names")
            onTriggered: fileOps.copyNames(fileMenu.forItem ? fileMenu.paths : [fileMenu.folder])
        }
        StashMenuItem {
            text: qsTr("Copy Paths")
            onTriggered: fileOps.yank(fileMenu.forItem ? fileMenu.paths : [fileMenu.folder])
        }
        StashMenuItem {
            text: qsTr("Copy Relative Paths")
            onTriggered: fileOps.copyRelativePaths(fileMenu.forItem ? fileMenu.paths : [fileMenu.folder], backend.path)
        }
        StashMenuItem {
            text: qsTr("Copy File URLs")
            onTriggered: fileOps.copyFileUrls(fileMenu.forItem ? fileMenu.paths : [fileMenu.folder])
        }
    }
    StashMenuItem {
        shown: !fileMenu.forItem && !fileMenu.trashView
        text: qsTr("New Folder")
        keys: "Ctrl+Shift+N"
        onTriggered: fileMenu.newFolderRequested(fileMenu.folder)
    }
    StashMenu {
        id: documentMenu
        title: qsTr("New Document")
        onAboutToShow: templates.model = fileOps.templates()
        StashMenuItem {
            text: qsTr("Empty File")
            onTriggered: fileMenu.newDocumentRequested(fileMenu.folder, "")
        }
        Instantiator {
            id: templates
            model: []
            delegate: StashMenuItem {
                required property string modelData
                text: modelData
                onTriggered: fileMenu.newDocumentRequested(fileMenu.folder, modelData)
            }
            onObjectAdded: (index, object) => documentMenu.insertItem(index + 1, object)
            onObjectRemoved: (index, object) => documentMenu.removeItem(object)
        }
    }
    // In the trash nothing an item gets below shows, so no line opens it.
    MenuLine { shown: fileMenu.forFiles && !(fileMenu.forItem && fileMenu.trashView) }
    // Archives are extracted, not compressed again.
    readonly property bool archives: !trashView && forItem && forFiles && fileOps.canExtract(paths)
    StashMenuItem {
        property string actionId: "file.compress"
        shown: !fileMenu.trashView && fileMenu.forItem && fileMenu.forFiles && !fileMenu.archives && fileMenu.menuShown("file.compress")
        text: qsTr("Compress")
        onTriggered: fileOps.compress(fileMenu.paths)
    }
    // Open says Extract already for one archive; this is for several.
    StashMenuItem {
        shown: fileMenu.archives && !(fileMenu.extractsOnOpen && !fileMenu.forSelection)
        text: qsTr("Extract")
        onTriggered: fileOps.extract(fileMenu.paths)
    }
    StashMenuItem {
        shown: fileMenu.canRun
        text: fileMenu.runs ? qsTr("Make Not Executable") : qsTr("Make Executable")
        onTriggered: fileOps.setExecutable(fileMenu.paths, !fileMenu.runs)
    }
    // Each USB stick or SD card the image could go on, those too small for
    // it listed but greyed out. Asked before anything's erased.
    StashMenu {
        id: burnMenu
        title: qsTr("Burn")
        Repeater {
            model: fileMenu.burnTargets
            StashMenuItem {
                required property var modelData
                text: modelData.text
                enabled: modelData.enabled
                onTriggered: fileMenu.burnRequested(fileMenu.target.path, modelData)
            }
        }
        StashMenuItem {
            shown: fileMenu.burnTargets.length === 0
            text: qsTr("No USB drives or SD cards")
            enabled: false
        }
    }
    // What plugins offer for these, as it stands when the menu opens: their
    // own actions here, and under Share (a Dropbox link, Taildrop,
    // the LocalSend app). Built-in LocalSend is available even without plugins.
    property var actions: []
    readonly property bool canShare: forItem && forFiles && !trashView
    // Menu's entries are numbered; plugins' actions go after Burn's.
    function afterBurn() {
        for (let i = 0; i < count; ++i)
            if (itemAt(i) && itemAt(i).subMenu === burnMenu)
                return i + 1
        return count
    }
    component ActionSubMenu: StashMenu {
        id: targetsMenu
        required property var modelData
        title: modelData.label
        Repeater {
            model: targetsMenu.modelData.targets
            StashMenuItem {
                required property var modelData
                text: modelData.name
                onTriggered: backend.perform(targetsMenu.modelData.plugin, targetsMenu.modelData.id, fileMenu.paths, modelData.id)
            }
        }
    }
    Instantiator {
        id: mainActions
        model: fileMenu.actions.filter(action => action.menu === "main" && !action.targets)
        delegate: StashMenuItem {
            required property var modelData
            text: modelData.label
            onTriggered: backend.perform(modelData.plugin, modelData.id, fileMenu.paths)
        }
        onObjectAdded: (index, object) => fileMenu.insertItem(fileMenu.afterBurn() + index, object)
        onObjectRemoved: (index, object) => fileMenu.removeItem(object)
    }
    Instantiator {
        model: fileMenu.actions.filter(action => action.menu === "main" && !!action.targets)
        delegate: ActionSubMenu { }
        // Submenus go after the plain entries, whichever are made first.
        onObjectAdded: (index, object) => fileMenu.insertMenu(fileMenu.afterBurn() + mainActions.count + index, object)
        onObjectRemoved: (index, object) => fileMenu.removeMenu(object)
    }

    // The entries are made only while they apply, rather than hidden:
    // opening Share from the keyboard highlights its first entry, even a
    // hidden one, and Return would run it.
    StashMenu {
        id: shareMenu
        title: qsTr("Share")
        StashMenuItem {
            text: qsTr("LocalSend…")
            onTriggered: fileMenu.nearbyRequested(fileMenu.paths)
        }
        Repeater {
            model: fileMenu.actions.filter(action => action.menu === "share" && !action.targets)
            StashMenuItem {
                required property var modelData
                text: modelData.label
                onTriggered: backend.perform(modelData.plugin, modelData.id, fileMenu.paths)
            }
        }
    }
    Instantiator {
        model: fileMenu.actions.filter(action => action.menu === "share" && !!action.targets)
        delegate: ActionSubMenu { }
        onObjectAdded: (index, object) => shareMenu.addMenu(object)
        onObjectRemoved: (index, object) => shareMenu.removeMenu(object)
    }
    // In a folder, or in the one a file or the empty space is in, where that
    // is one to work in.
    StashMenuItem {
        shown: !fileMenu.trashView && (fileMenu.forItem ? fileMenu.forFiles : fileMenu.folder.startsWith("/"))
        text: qsTr("Open Terminal Here")
        onTriggered: fileOps.openTerminal(!fileMenu.forItem ? fileMenu.folder : fileMenu.forFolder ? fileMenu.target.path
                                          : fileMenu.target.path.slice(0, fileMenu.target.path.lastIndexOf("/")) || "/")
    }
    StashMenuItem {
        shown: !fileMenu.forItem
        text: backend.folder.showHidden ? qsTr("Hide Hidden Files") : qsTr("Show Hidden Files")
        keys: fileMenu.actionKey("view.toggleHidden", "Ctrl+H")
        onTriggered: backend.folder.showHidden = !backend.folder.showHidden
    }
    StashMenuItem {
        shown: !fileMenu.forItem && fileMenu.folder.startsWith("/") && typeof sidebarConfig !== "undefined" && !!sidebarConfig && !!fileMenu.hostWindow && !!fileMenu.hostWindow.activePane
        text: qsTr("Save View for This Folder")
        onTriggered: {
            const p = fileMenu.hostWindow.activePane
            sidebarConfig.setFolderView(fileMenu.folder, p.viewMode, p.zoom, fileMenu.hostWindow.density)
        }
    }
    StashMenuItem {
        shown: !fileMenu.forItem && fileMenu.folder.startsWith("/") && typeof sidebarConfig !== "undefined" && !!sidebarConfig && !!sidebarConfig.folderView(fileMenu.folder).viewMode
        text: qsTr("Reset Folder View")
        onTriggered: sidebarConfig.clearFolderView(fileMenu.folder)
    }
    MenuLine { shown: fileMenu.forItem && fileMenu.forFiles }
    // Moving to the trash and deleting for good are two things: Trash
    // (Delete) moves it there, where Restore in any file manager brings it
    // back, and with Shift held it becomes Delete… (Shift+Delete), which
    // deletes for good after asking. In the trash there's only the second.
    StashMenuItem {
        readonly property bool forGood: fileMenu.shifted || fileMenu.trashView
        shown: fileMenu.forItem && fileMenu.forFiles
        text: forGood ? qsTr("Delete…") : qsTr("Trash")
        keys: fileMenu.trashView ? "Delete" : forGood ? "Shift+Delete" : "Delete"
        onTriggered: forGood ? fileMenu.deleteRequested(fileMenu.paths) : fileOps.trash(fileMenu.paths)
    }
}
