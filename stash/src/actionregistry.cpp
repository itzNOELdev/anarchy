#include "actionregistry.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QKeySequence>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <algorithm>

ActionRegistry::ActionRegistry(QObject *parent) : QObject(parent) {
    registerDefaults();
    loadKeymap();
    loadMenu();
}

void ActionRegistry::registerDefaults() {
    auto add = [this](const char *id, const QString &name, const char *category,
                      const QStringList &synonyms, const char *icon, const char *scope,
                      const QStringList &shortcuts, const char *confirmation = "none",
                      bool essential = false, bool inMenu = false, const char *group = "") {
        m_actions.append({QString::fromLatin1(id), name, QString::fromLatin1(category), synonyms,
                          QString::fromLatin1(icon), QString::fromLatin1(scope), shortcuts,
                          QString::fromLatin1(confirmation), essential, inMenu, QString::fromLatin1(group)});
    };

    // File & selection actions
    add("file.open", tr("Open"), "Files", {"launch", "enter"}, "open", "selection", {"Return"}, "none", true, true, "open");
    add("file.preview", tr("Preview"), "Files", {"quick look", "space"}, "search", "selection", {"Space"}, "none", false, true, "open");
    add("file.rename", tr("Rename…"), "Files", {"batch rename", "move"}, "sort-name", "selection", {"F2"}, "none", true, true, "edit");
    add("file.duplicate", tr("Duplicate"), "Files", {"clone", "copy beside"}, "columns", "selection", {"Ctrl+Shift+D"}, "none", false, true, "edit");
    add("file.copy", tr("Copy"), "Files", {"yank"}, "columns", "selection", {"Ctrl+C"}, "none", true, true, "clipboard");
    add("file.cut", tr("Cut"), "Files", {"move clipboard"}, "swap", "selection", {"Ctrl+X"}, "none", true, true, "clipboard");
    add("file.paste", tr("Paste"), "Files", {"drop"}, "columns", "files", {"Ctrl+V"}, "none", true, true, "clipboard");
    add("file.pasteSymlinks", tr("Paste as Symbolic Links"), "Files", {"symlink", "shortcut"}, "lock", "files", {}, "none", false, true, "clipboard");
    add("file.copyNames", tr("Copy Names"), "Files", {"basename"}, "list", "selection", {}, "none", false, true, "copyAs");
    add("file.copyPaths", tr("Copy Paths"), "Files", {"yank path", "absolute"}, "list", "selection", {"Ctrl+Shift+C"}, "none", false, true, "copyAs");
    add("file.copyRelativePaths", tr("Copy Relative Paths"), "Files", {"relpath"}, "list", "selection", {}, "none", false, true, "copyAs");
    add("file.copyFileUrls", tr("Copy File URLs"), "Files", {"uri", "file://"}, "network", "selection", {}, "none", false, true, "copyAs");
    add("file.newFolder", tr("New Folder"), "Files", {"mkdir", "create directory"}, "folder", "files", {"Ctrl+Shift+N"}, "none", true, true, "create");
    add("file.addToShelf", tr("Add to Shelf"), "Shelf", {"stash", "collect", "basket"}, "folder", "selection", {}, "none", false, true, "shelf");
    add("file.compress", tr("Compress"), "Files", {"zip", "archive"}, "archive", "selection", {}, "none", false, true, "archive");
    add("file.extract", tr("Extract"), "Files", {"unzip", "unpack"}, "archive", "selection", {}, "none", false, true, "archive");
    add("file.pinFolder", tr("Pin or Unpin Folder"), "Files", {"bookmark", "sidebar"}, "pin", "pane", {"Ctrl+P"}, "none", false, true, "open");
    add("file.trash", tr("Move to Trash"), "Files", {"delete", "remove"}, "trash", "selection", {"Delete"}, "none", true, true, "danger");
    add("file.deleteForever", tr("Delete Permanently…"), "Files", {"erase", "shift delete"}, "trash", "selection", {"Shift+Delete"}, "destructive", true, true, "danger");
    add("file.openOtherPane", tr("Open in Other Pane"), "Split", {"side by side"}, "columns", "selection", {}, "none", false, true, "split");
    add("file.copyOtherPane", tr("Copy to Other Pane"), "Split", {"f5", "commander"}, "columns", "selection", {}, "none", false, true, "split");
    add("file.moveOtherPane", tr("Move to Other Pane"), "Split", {"f6", "commander"}, "swap", "selection", {}, "none", false, true, "split");
    add("file.undo", tr("Undo"), "Files", {"revert"}, "back", "pane", {"Ctrl+Z"}, "none", true, false, "");
    add("file.redo", tr("Redo"), "Files", {"repeat"}, "forward", "pane", {"Ctrl+Shift+Z", "Ctrl+Y"}, "none", false, false, "");
    add("file.selectAll", tr("Select All"), "Selection", {"all"}, "check", "files", {"Ctrl+A"}, "none", false, false, "");
    add("file.invertSelection", tr("Invert Selection"), "Selection", {"reverse selection"}, "swap", "files", {"Ctrl+I"}, "none", false, false, "");

    // Navigation & search
    add("nav.back", tr("Back"), "Navigation", {"previous"}, "back", "pane", {"Alt+Left"}, "none", false, false, "");
    add("nav.forward", tr("Forward"), "Navigation", {"next"}, "forward", "pane", {"Alt+Right"}, "none", false, false, "");
    add("nav.up", tr("Go to Parent Folder"), "Navigation", {"parent", "up"}, "back", "pane", {"Backspace", "Alt+Up"}, "none", false, false, "");
    add("nav.home", tr("Go Home"), "Navigation", {"~"}, "home", "pane", {"Alt+Home"}, "none", false, false, "");
    add("nav.editPath", tr("Edit Location"), "Navigation", {"address bar", "path", "url"}, "search", "pane", {"Ctrl+L", "Alt+D"}, "none", false, false, "");
    add("nav.search", tr("Search This Folder and Below"), "Navigation", {"find", "filter"}, "search", "pane", {"Ctrl+F", "/"}, "none", false, false, "");
    add("nav.reload", tr("Reload"), "Navigation", {"refresh"}, "forward", "pane", {"F5"}, "none", false, false, "");

    // Views & sorting
    add("view.columns", tr("Column View"), "View", {"miller"}, "columns", "pane", {"Ctrl+1"}, "none", false, false, "");
    add("view.list", tr("List View"), "View", {"tree", "details"}, "list", "pane", {"Ctrl+2"}, "none", false, false, "");
    add("view.grid", tr("Grid View"), "View", {"icons", "thumbnails"}, "grid", "pane", {"Ctrl+3"}, "none", false, false, "");
    add("view.toggleHidden", tr("Toggle Hidden Files"), "View", {"dotfiles"}, "lock", "pane", {"Ctrl+H"}, "none", false, true, "view");
    add("view.zoomIn", tr("Zoom In"), "View", {"bigger", "larger"}, "add", "pane", {"Ctrl+="}, "none", false, false, "");
    add("view.zoomOut", tr("Zoom Out"), "View", {"smaller"}, "close", "pane", {"Ctrl+-"}, "none", false, false, "");
    add("view.zoomReset", tr("Reset Zoom"), "View", {"normal size"}, "grid", "pane", {"Ctrl+0"}, "none", false, false, "");
    add("view.sortNext", tr("Next Sort Order"), "View", {"sort"}, "sort-name", "pane", {"Ctrl+S"}, "none", false, false, "");
    add("view.sortPrev", tr("Previous Sort Order"), "View", {"sort"}, "sort-name", "pane", {"Ctrl+Shift+S"}, "none", false, false, "");
    add("view.toggleFoldersFirst", tr("Toggle Folders First"), "View", {"sort folders"}, "folder", "pane", {"Ctrl+Alt+S"}, "none", false, false, "");

    // Tabs
    add("tab.new", tr("New Tab"), "Tabs", {"open tab"}, "add", "window", {"Ctrl+T"}, "none", false, true, "tabs");
    add("tab.reopen", tr("Reopen Closed Tab"), "Tabs", {"undo close"}, "recent", "window", {"Ctrl+Shift+T"}, "none", false, false, "");
    add("tab.close", tr("Close Tab or Split"), "Tabs", {"dismiss"}, "close", "window", {"Ctrl+W"}, "none", false, false, "");
    add("tab.next", tr("Next Tab"), "Tabs", {"cycle tab"}, "forward", "window", {"Ctrl+Tab", "Ctrl+PgDown"}, "none", false, false, "");
    add("tab.prev", tr("Previous Tab"), "Tabs", {"cycle tab"}, "back", "window", {"Ctrl+Shift+Tab", "Ctrl+PgUp"}, "none", false, false, "");
    add("tab.duplicate", tr("Duplicate Tab"), "Tabs", {"clone tab"}, "columns", "window", {}, "none", false, false, "");
    add("tab.togglePin", tr("Pin or Unpin Tab"), "Tabs", {"lock tab"}, "pin", "window", {}, "none", false, false, "");

    // Splits
    add("split.toggle", tr("Open Split Pane"), "Split", {"dual pane", "two panes"}, "columns", "window", {"Ctrl+Alt+N"}, "none", false, false, "");
    add("split.swap", tr("Swap Panes"), "Split", {"exchange panes"}, "swap", "split", {}, "none", false, true, "split");
    add("split.stack", tr("Toggle Stacked Split"), "Split", {"vertical", "horizontal"}, "rows", "split", {}, "none", false, false, "");
    add("split.link", tr("Toggle Linked Navigation"), "Split", {"sync folders"}, "swap", "split", {}, "none", false, false, "");
    add("split.compare", tr("Compare Folders…"), "Split", {"diff folders"}, "compare", "split", {}, "none", false, true, "split");

    // Shelf, network, sharing & window
    add("shelf.toggle", tr("Toggle Shelf"), "Shelf", {"basket", "drawer"}, "folder", "window", {}, "none", false, false, "");
    add("shelf.clearUnpinned", tr("Clear Unpinned Shelf Items"), "Shelf", {"empty shelf"}, "trash", "shelf", {}, "none", false, false, "");
    add("network.connect", tr("Connect to Server…"), "Network", {"smb", "sftp", "dav", "nfs"}, "network", "window", {"Ctrl+K"}, "none", false, false, "");
    add("nearby.localsend", tr("Open LocalSend…"), "Network", {"share nearby"}, "peer", "window", {"Ctrl+Shift+K"}, "none", false, false, "");
    add("window.new", tr("New Window"), "Window", {"open window"}, "add", "window", {"Ctrl+N"}, "none", false, false, "");
    add("window.commandPalette", tr("Command Palette…"), "Window", {"actions", "run command"}, "search", "window", {"Ctrl+Shift+P"}, "none", false, false, "");
    add("window.operations", tr("Operations Center…"), "Window", {"jobs", "transfers", "queue", "progress"}, "list", "window", {"Ctrl+Shift+O"}, "none", false, false, "");
    add("file.findDuplicates", tr("Find Duplicates…"), "Files", {"dedupe", "duplicate"}, "compare", "pane", {}, "none", false, false, "");
    add("file.properties", tr("Properties…"), "Files", {"info", "metadata", "permissions", "size"}, "list", "selection", {}, "none", false, false, "");
    add("storage.manager", tr("Storage & Devices…"), "System", {"drives", "disks", "mount", "unlock", "luks"}, "drive", "window", {}, "none", false, false, "");
    add("storage.usage", tr("Disk Usage Breakdown…"), "System", {"space", "folder size", "du"}, "grid", "pane", {}, "none", false, false, "");
    add("dev.git", tr("Git Status & Diff…"), "Developer", {"git", "diff", "branch", "repo", "init"}, "compare", "pane", {}, "none", false, false, "");
    add("dev.terminal", tr("Toggle Terminal Drawer"), "Developer", {"shell", "pty", "console"}, "list", "window", {}, "none", false, false, "");
    add("plugins.manager", tr("Plugins & Integrations…"), "System", {"extensions", "providers", "localsend", "dropbox", "tailscale"}, "grid", "window", {}, "none", false, false, "");
    add("window.preferences", tr("Preferences…"), "Window", {"settings", "options", "keymap"}, "sort-kind", "window", {"Ctrl+,"}, "none", false, false, "");
    add("window.help", tr("Keyboard Shortcuts"), "Window", {"help", "cheatsheet"}, "list", "window", {"?"}, "none", false, false, "");

    for (const Action &a : m_actions)
        if (a.inContextMenu)
            m_menuOrder.append(a.id);
}

const ActionRegistry::Action *ActionRegistry::findAction(const QString &id) const {
    for (const Action &a : m_actions)
        if (a.id == id)
            return &a;
    return nullptr;
}

QVariantList ActionRegistry::profiles() const {
    return {
        QVariantMap{{"id", "anarchy"}, {"name", tr("Anarchy (Default)")}, {"description", tr("Default Stash shortcuts with live type-to-filter.")}},
        QVariantMap{{"id", "vim"}, {"name", tr("Vim / Yazi")}, {"description", tr("Adds j/k/h/l modal navigation keys (overrides single-letter filter).")}},
        QVariantMap{{"id", "finder"}, {"name", tr("Finder")}, {"description", tr("macOS-inspired navigation and Go to Folder shortcuts.")}},
        QVariantMap{{"id", "explorer"}, {"name", tr("Windows Explorer")}, {"description", tr("Explorer-style F4 address bar and Back navigation.")}},
        QVariantMap{{"id", "commander"}, {"name", tr("Commander")}, {"description", tr("Dual-pane F3 preview, F5 copy, F6 move, F7 mkdir, F8 trash.")}},
        QVariantMap{{"id", "custom"}, {"name", tr("Custom")}, {"description", tr("User-modified shortcut overrides on top of the active profile.")}},
    };
}

QHash<QString, QStringList> ActionRegistry::profileOverrides(const QString &profileId) const {
    QHash<QString, QStringList> map;
    if (profileId == QStringLiteral("vim")) {
        map.insert("file.rename", {"F2", "r"});
        map.insert("nav.up", {"Backspace", "Alt+Up", "h"});
        map.insert("file.open", {"Return", "l"});
        map.insert("nav.home", {"Alt+Home", "~"});
        map.insert("nav.search", {"Ctrl+F", "/"});
    } else if (profileId == QStringLiteral("finder")) {
        map.insert("nav.up", {"Ctrl+Up", "Backspace", "Alt+Up"});
        map.insert("file.open", {"Return", "Ctrl+Down"});
        map.insert("nav.editPath", {"Ctrl+Shift+G", "Ctrl+L"});
        map.insert("file.trash", {"Ctrl+Backspace", "Delete"});
    } else if (profileId == QStringLiteral("explorer")) {
        map.insert("nav.editPath", {"F4", "Ctrl+L", "Alt+D"});
        map.insert("nav.back", {"Alt+Left", "Backspace"});
        map.insert("nav.up", {"Alt+Up"});
        map.insert("view.toggleHidden", {"Ctrl+H"});
    } else if (profileId == QStringLiteral("commander")) {
        map.insert("file.preview", {"F3", "Space"});
        map.insert("file.copyOtherPane", {"F5"});
        map.insert("file.moveOtherPane", {"F6"});
        map.insert("file.newFolder", {"F7", "Ctrl+Shift+N"});
        map.insert("file.trash", {"F8", "Delete"});
        map.insert("nav.reload", {"Ctrl+R"});
    }
    return map;
}

QString ActionRegistry::normalizeSequence(const QString &seq) {
    const QString trimmed = seq.trimmed();
    if (trimmed.isEmpty())
        return {};
    const QKeySequence ks(trimmed, QKeySequence::PortableText);
    return ks.isEmpty() ? trimmed : ks.toString(QKeySequence::PortableText);
}

bool ActionRegistry::isSingleLetterShortcut(const QString &seq) {
    const QString n = normalizeSequence(seq);
    return n.size() == 1 && n.at(0).isLetter();
}

QStringList ActionRegistry::profileShortcuts(const QString &profileId, const QString &actionId) const {
    const Action *action = findAction(actionId);
    if (!action)
        return {};
    const auto ov = profileOverrides(profileId);
    if (ov.contains(actionId))
        return ov.value(actionId);
    return action->defaultShortcuts;
}

QStringList ActionRegistry::shortcutsFor(const QString &actionId) const {
    if (m_overrides.contains(actionId))
        return m_overrides.value(actionId);
    return profileShortcuts(m_profile, actionId);
}

QString ActionRegistry::primaryShortcut(const QString &actionId) const {
    const QStringList list = shortcutsFor(actionId);
    return list.isEmpty() ? QString() : list.first();
}

QVariantList ActionRegistry::previewProfile(const QString &profileId) const {
    QVariantList diff;
    for (const Action &a : m_actions) {
        const QStringList before = shortcutsFor(a.id);
        const QStringList after = profileShortcuts(profileId, a.id);
        if (before != after) {
            diff.append(QVariantMap{
                {"id", a.id},
                {"name", a.name},
                {"before", before},
                {"after", after},
            });
        }
    }
    return diff;
}

QVariantList ActionRegistry::activeBindings() const {
    QVariantList out;
    for (const Action &a : m_actions) {
        const QStringList seqs = shortcutsFor(a.id);
        for (const QString &seq : seqs) {
            if (!seq.isEmpty())
                out.append(QVariantMap{
                    {QStringLiteral("id"), a.id},
                    {QStringLiteral("sequence"), seq},
                    {QStringLiteral("isCustom"), !a.defaultShortcuts.contains(seq) || m_profile != QLatin1String("anarchy")},
                });
        }
    }
    return out;
}

bool ActionRegistry::applyProfile(const QString &profileId) {
    static const QStringList valid{"anarchy", "vim", "finder", "explorer", "commander", "custom"};
    if (!valid.contains(profileId))
        return false;
    m_profile = profileId;
    if (profileId != QStringLiteral("custom"))
        m_overrides.clear();
    saveKeymap();
    ++m_keymapRevision;
    emit keymapChanged();
    emit changed();
    return true;
}

bool ActionRegistry::setShortcuts(const QString &actionId, const QStringList &sequences) {
    if (!findAction(actionId))
        return false;
    QStringList normalized;
    for (const QString &raw : sequences) {
        const QString n = normalizeSequence(raw);
        if (n.isEmpty())
            continue;
        // Single-letter plain keys require the explicit Vim/Yazi profile (9.4).
        if (isSingleLetterShortcut(n) && m_profile != QStringLiteral("vim"))
            continue;
        if (!normalized.contains(n))
            normalized.append(n);
    }
    m_overrides.insert(actionId, normalized);
    if (m_profile != QStringLiteral("custom") && m_profile != QStringLiteral("vim"))
        m_profile = QStringLiteral("custom");
    saveKeymap();
    ++m_keymapRevision;
    emit keymapChanged();
    emit changed();
    return true;
}

bool ActionRegistry::addShortcut(const QString &actionId, const QString &sequence) {
    const QString n = normalizeSequence(sequence);
    if (n.isEmpty() || !findAction(actionId))
        return false;
    if (isSingleLetterShortcut(n) && m_profile != QStringLiteral("vim"))
        return false;
    QStringList list = shortcutsFor(actionId);
    if (list.contains(n))
        return false;
    list.append(n);
    return setShortcuts(actionId, list);
}

bool ActionRegistry::removeShortcut(const QString &actionId, const QString &sequence) {
    const QString n = normalizeSequence(sequence);
    QStringList list = shortcutsFor(actionId);
    if (!list.removeAll(n))
        return false;
    return setShortcuts(actionId, list);
}

bool ActionRegistry::clearShortcuts(const QString &actionId) {
    return setShortcuts(actionId, {});
}

bool ActionRegistry::resetActionShortcuts(const QString &actionId) {
    if (!m_overrides.remove(actionId))
        return false;
    if (m_overrides.isEmpty() && m_profile == QStringLiteral("custom"))
        m_profile = QStringLiteral("anarchy");
    saveKeymap();
    ++m_keymapRevision;
    emit keymapChanged();
    emit changed();
    return true;
}

void ActionRegistry::resetKeymap() {
    m_profile = QStringLiteral("anarchy");
    m_overrides.clear();
    saveKeymap();
    ++m_keymapRevision;
    emit keymapChanged();
    emit changed();
}

bool ActionRegistry::scopesOverlap(const QString &a, const QString &b) {
    if (a == b || a == QStringLiteral("window") || b == QStringLiteral("window"))
        return true;
    const QSet<QString> paneLike{"pane", "files", "selection", "split"};
    if (paneLike.contains(a) && paneLike.contains(b))
        return true;
    return false;
}

QVariantList ActionRegistry::conflicts() const {
    QVariantList out;
    struct Binding { const Action *action; QString seq; };
    QList<Binding> all;
    for (const Action &a : m_actions) {
        for (const QString &raw : shortcutsFor(a.id)) {
            const QString seq = normalizeSequence(raw);
            if (!seq.isEmpty())
                all.append({&a, seq});
        }
    }
    for (int i = 0; i < all.size(); ++i) {
        for (int j = i + 1; j < all.size(); ++j) {
            if (all.at(i).action->id == all.at(j).action->id)
                continue;
            if (all.at(i).seq == all.at(j).seq
                && scopesOverlap(all.at(i).action->scope, all.at(j).action->scope)) {
                out.append(QVariantMap{
                    {"sequence", all.at(i).seq},
                    {"actionA", all.at(i).action->id},
                    {"nameA", all.at(i).action->name},
                    {"scopeA", all.at(i).action->scope},
                    {"actionB", all.at(j).action->id},
                    {"nameB", all.at(j).action->name},
                    {"scopeB", all.at(j).action->scope},
                });
            }
        }
    }
    return out;
}

QString ActionRegistry::availabilityReason(const Action &a, const QVariantMap &ctx) const {
    if (ctx.isEmpty())
        return {};
    const bool choosing = ctx.value("choosing").toBool();
    const bool split = ctx.value("split").toBool();
    const bool inTrash = ctx.value("inTrash").toBool();
    const bool inView = ctx.value("inView").toBool();
    const bool hasCurrent = ctx.value("hasCurrent").toBool();
    const bool hasSel = ctx.value("hasSelection").toBool() || hasCurrent;
    const bool isLocal = ctx.value("isLocal", true).toBool();
    const bool canPaste = ctx.value("canPaste").toBool();
    const bool hasOtherDest = ctx.value("hasOtherDest").toBool();

    if (choosing && (a.id.startsWith("tab.") || a.id.startsWith("shelf.") || a.id == "nearby.localsend" || a.id == "window.new"))
        return tr("Unavailable in a file chooser dialog");
    if (a.id.startsWith("split.") && a.id != "split.toggle" && !split)
        return tr("Open a split pane first");
    if ((a.id == "file.copyOtherPane" || a.id == "file.moveOtherPane") && !hasOtherDest)
        return tr("Requires a valid folder in the other pane");
    if (a.id == "file.openOtherPane" && !hasSel && !isLocal)
        return tr("Select a folder or open a local location");
    if ((a.id == "file.paste" || a.id == "file.pasteSymlinks") && (!canPaste || !isLocal || inTrash))
        return inTrash ? tr("Cannot paste into Trash") : !isLocal ? tr("Open a local folder first") : tr("Clipboard has no files");
    if (a.id == "file.newFolder" && (!isLocal || inTrash))
        return inTrash ? tr("Cannot create folders in Trash") : tr("Open a local folder first");
    if (a.id == "file.rename" && (!hasSel || inTrash || inView))
        return inTrash ? tr("Restore items from Trash before renaming") : inView ? tr("Not available here") : tr("Select an item first");
    if (a.id == "file.duplicate" && (!hasCurrent || inTrash || inView))
        return inTrash ? tr("Cannot duplicate in Trash") : tr("Select an item first");
    if ((a.id == "file.copy" || a.id == "file.cut" || a.id == "file.trash" || a.id == "file.deleteForever"
         || a.id == "file.compress" || a.id == "file.extract" || a.id == "file.addToShelf" || a.id == "file.preview")
        && (!hasSel || inView))
        return inView ? tr("Not available in this view") : tr("Select an item first");
    if (a.id == "file.addToShelf" && inTrash)
        return tr("Cannot add trashed items to the Shelf");
    if (a.id == "tab.reopen" && ctx.value("closedTabCount").toInt() <= 0)
        return tr("No recently closed tabs");
    if ((a.id == "tab.next" || a.id == "tab.prev") && ctx.value("tabCount").toInt() <= 1)
        return tr("Only one tab open");
    if (a.id == "tab.close" && !split && ctx.value("tabCount").toInt() <= 1)
        return tr("Last tab in window");
    if (a.id == "nav.back" && !ctx.value("canBack", true).toBool())
        return tr("No previous folder");
    if (a.id == "nav.forward" && !ctx.value("canForward", true).toBool())
        return tr("No next folder");
    if (a.id == "shelf.clearUnpinned" && ctx.value("shelfUnpinnedCount", 0).toInt() <= 0)
        return tr("No unpinned Shelf items");
    return {};
}

QVariantMap ActionRegistry::toMap(const Action &a, const QVariantMap &ctx) const {
    const QString reason = availabilityReason(a, ctx);
    const QStringList keys = shortcutsFor(a.id);
    return {
        {"id", a.id},
        {"name", a.name},
        {"category", a.category},
        {"icon", a.icon},
        {"scope", a.scope},
        {"shortcuts", keys},
        {"primaryShortcut", keys.isEmpty() ? QString() : keys.first()},
        {"defaultShortcuts", a.defaultShortcuts},
        {"confirmation", a.confirmation},
        {"essential", a.essential},
        {"inContextMenu", a.inContextMenu},
        {"menuGroup", a.menuGroup},
        {"menuVisible", isMenuItemVisible(a.id)},
        {"enabled", reason.isEmpty()},
        {"disabledReason", reason},
    };
}

QVariantList ActionRegistry::allActions() const {
    QVariantList out;
    out.reserve(m_actions.size());
    for (const Action &a : m_actions)
        out.append(toMap(a, {}));
    return out;
}

QVariantMap ActionRegistry::evaluate(const QString &actionId, const QVariantMap &context) const {
    const Action *a = findAction(actionId);
    return a ? toMap(*a, context) : QVariantMap();
}

int ActionRegistry::matchScore(const Action &action, const QString &query) {
    const QString q = query.trimmed().toLower();
    if (q.isEmpty())
        return 100;
    const QString name = action.name.toLower();
    const QString id = action.id.toLower();
    const QString cat = action.category.toLower();

    if (name == q || id == q)
        return 1000;
    if (name.startsWith(q))
        return 800;
    for (const QString &syn : action.synonyms) {
        if (syn.toLower() == q)
            return 750;
        if (syn.toLower().startsWith(q))
            return 650;
    }
    if (name.contains(' ' + q) || id.contains('.' + q))
        return 550;
    if (name.contains(q) || cat.contains(q) || id.contains(q))
        return 400;
    for (const QString &syn : action.synonyms)
        if (syn.toLower().contains(q))
            return 350;

    // Ordered fuzzy match against name.
    int qi = 0;
    for (int i = 0; i < name.size() && qi < q.size(); ++i)
        if (name.at(i) == q.at(qi))
            ++qi;
    if (qi == q.size())
        return 200;
    return 0;
}

QVariantList ActionRegistry::search(const QString &query, const QVariantMap &context) const {
    struct Scored { int score; bool enabled; QVariantMap map; };
    QList<Scored> matches;
    for (const Action &a : m_actions) {
        const int score = matchScore(a, query);
        if (score <= 0)
            continue;
        QVariantMap m = toMap(a, context);
        matches.append({score, m.value("enabled").toBool(), m});
    }
    std::stable_sort(matches.begin(), matches.end(), [](const Scored &x, const Scored &y) {
        if (x.score != y.score)
            return x.score > y.score;
        if (x.enabled != y.enabled)
            return x.enabled;
        return x.map.value("name").toString().compare(y.map.value("name").toString(), Qt::CaseInsensitive) < 0;
    });
    QVariantList out;
    out.reserve(matches.size());
    for (const Scored &s : matches)
        out.append(s.map);
    return out;
}

bool ActionRegistry::trigger(const QString &actionId, const QVariantMap &context) {
    const Action *a = findAction(actionId);
    if (!a)
        return false;
    if (!availabilityReason(*a, context).isEmpty())
        return false;
    emit invoked(actionId, context);
    return true;
}

QVariantList ActionRegistry::menuLayout() const {
    QVariantList out;
    for (const QString &id : m_menuOrder) {
        const Action *a = findAction(id);
        if (!a || !a->inContextMenu)
            continue;
        out.append(QVariantMap{
            {"id", a->id},
            {"name", a->name},
            {"group", a->menuGroup},
            {"essential", a->essential},
            {"visible", isMenuItemVisible(a->id)},
        });
    }
    return out;
}

bool ActionRegistry::isMenuItemVisible(const QString &actionId) const {
    const Action *a = findAction(actionId);
    if (!a)
        return true;
    if (a->essential)
        return true;
    return !m_menuHidden.value(actionId, false);
}

bool ActionRegistry::setMenuItemVisible(const QString &actionId, bool visible) {
    const Action *a = findAction(actionId);
    if (!a || !a->inContextMenu)
        return false;
    if (!visible && a->essential)
        return false; // Essential recovery actions cannot be hidden (9.5).
    if (visible)
        m_menuHidden.remove(actionId);
    else
        m_menuHidden.insert(actionId, true);
    ++m_menuRevision;
    saveMenu();
    emit menuChanged();
    emit changed();
    return true;
}

bool ActionRegistry::moveMenuItem(const QString &actionId, int delta) {
    const int from = m_menuOrder.indexOf(actionId);
    if (from < 0 || delta == 0)
        return false;
    const int to = qBound(0, from + delta, m_menuOrder.size() - 1);
    if (to == from)
        return false;
    m_menuOrder.move(from, to);
    ++m_menuRevision;
    saveMenu();
    emit menuChanged();
    emit changed();
    return true;
}

void ActionRegistry::resetMenuLayout() {
    m_menuOrder.clear();
    m_menuHidden.clear();
    for (const Action &a : m_actions)
        if (a.inContextMenu)
            m_menuOrder.append(a.id);
    ++m_menuRevision;
    saveMenu();
    emit menuChanged();
    emit changed();
}

void ActionRegistry::resetAll() {
    resetKeymap();
    resetMenuLayout();
}

void ActionRegistry::setKeymapFile(const QString &file) { s_keymapFile = file; }
void ActionRegistry::setMenuFile(const QString &file) { s_menuFile = file; }

QString ActionRegistry::keymapFilePath() {
    if (!s_keymapFile.isEmpty())
        return s_keymapFile;
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return base.isEmpty() ? QString() : QDir(base).filePath(QStringLiteral("stash/keymap.json"));
}

QString ActionRegistry::menuFilePath() {
    if (!s_menuFile.isEmpty())
        return s_menuFile;
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return base.isEmpty() ? QString() : QDir(base).filePath(QStringLiteral("stash/menu.json"));
}

bool ActionRegistry::saveKeymap() const {
    const QString file = keymapFilePath();
    if (file.isEmpty())
        return false;
    if (m_profile == QStringLiteral("anarchy") && m_overrides.isEmpty()) {
        if (QFile::exists(file))
            return QFile::remove(file);
        return true;
    }
    QJsonObject ov;
    for (auto it = m_overrides.cbegin(); it != m_overrides.cend(); ++it) {
        QJsonArray arr;
        for (const QString &s : it.value())
            arr.append(s);
        ov.insert(it.key(), arr);
    }
    QJsonObject root;
    root.insert("version", 1);
    root.insert("profile", m_profile);
    root.insert("overrides", ov);
    QDir().mkpath(QFileInfo(file).absolutePath());
    QSaveFile out(file);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    out.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
    return out.commit();
}

bool ActionRegistry::loadKeymap() {
    const QString file = keymapFilePath();
    QFile in(file);
    if (file.isEmpty() || !in.exists() || !in.open(QIODevice::ReadOnly))
        return false;
    const QJsonDocument doc = QJsonDocument::fromJson(in.readAll());
    if (!doc.isObject() || doc.object().value("version").toInt() != 1)
        return false;
    const QJsonObject root = doc.object();
    const QString prof = root.value("profile").toString(QStringLiteral("anarchy"));
    static const QStringList valid{"anarchy", "vim", "finder", "explorer", "commander", "custom"};
    m_profile = valid.contains(prof) ? prof : QStringLiteral("anarchy");
    m_overrides.clear();
    const QJsonObject ov = root.value("overrides").toObject();
    for (auto it = ov.cbegin(); it != ov.cend(); ++it) {
        if (!findAction(it.key()))
            continue;
        QStringList seqs;
        for (const QJsonValue &v : it.value().toArray()) {
            const QString s = normalizeSequence(v.toString());
            if (!s.isEmpty() && (!isSingleLetterShortcut(s) || m_profile == QStringLiteral("vim")))
                seqs.append(s);
        }
        m_overrides.insert(it.key(), seqs);
    }
    return true;
}

bool ActionRegistry::saveMenu() const {
    const QString file = menuFilePath();
    if (file.isEmpty())
        return false;
    QJsonArray order;
    for (const QString &id : m_menuOrder)
        order.append(id);
    QJsonArray hidden;
    for (auto it = m_menuHidden.cbegin(); it != m_menuHidden.cend(); ++it)
        if (it.value())
            hidden.append(it.key());
    QJsonObject root;
    root.insert("version", 1);
    root.insert("order", order);
    root.insert("hidden", hidden);
    QDir().mkpath(QFileInfo(file).absolutePath());
    QSaveFile out(file);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    out.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
    return out.commit();
}

bool ActionRegistry::loadMenu() {
    const QString file = menuFilePath();
    QFile in(file);
    if (file.isEmpty() || !in.exists() || !in.open(QIODevice::ReadOnly))
        return false;
    const QJsonDocument doc = QJsonDocument::fromJson(in.readAll());
    if (!doc.isObject() || doc.object().value("version").toInt() != 1)
        return false;
    const QJsonObject root = doc.object();
    QStringList newOrder;
    for (const QJsonValue &v : root.value("order").toArray()) {
        const QString id = v.toString();
        const Action *a = findAction(id);
        if (a && a->inContextMenu && !newOrder.contains(id))
            newOrder.append(id);
    }
    for (const Action &a : m_actions)
        if (a.inContextMenu && !newOrder.contains(a.id))
            newOrder.append(a.id);
    m_menuOrder = newOrder;
    m_menuHidden.clear();
    for (const QJsonValue &v : root.value("hidden").toArray()) {
        const QString id = v.toString();
        const Action *a = findAction(id);
        if (a && !a->essential)
            m_menuHidden.insert(id, true);
    }
    return true;
}
