#pragma once

#include <QList>
#include <QObject>
#include <QPointer>
#include <QQmlComponent>
#include <QUrl>

class ActionRegistry;
class Backend;
class FileOps;
class FileProperties;
class GitProvider;
class OperationsCenter;
class Places;
class Plugins;
class ShelfModel;
class SidebarConfig;
class SmartFolderStore;
class StorageManager;
class TabModel;
class TagStore;
class TerminalSession;
class QQmlContext;
class QQmlEngine;
class QQuickWindow;

// Stash's windows, all in one process. Each window owns one or two panes
// (left, and an optional right split). Each pane owns an ordered TabModel of
// browser pages (Backends) and a single FileOps shared by its tabs, so
// closing a tab never abandons a running file operation or conflict prompt.
// All windows share the theme, sidebar, thumbnail cache and compiled QML.
class Windows : public QObject {
    Q_OBJECT

public:
    static constexpr int kMaxClosedTabs = 20;

    explicit Windows(QQmlEngine *engine, Plugins *plugins, Places *places = nullptr, QObject *parent = nullptr);
    ~Windows() override;

    // Accepts a path, a file:// URI (how launchers and xdg-open pass folders),
    // or nothing for home. A file (or dangling symlink) opens its folder with
    // the entry selected.
    static QString startPath(const QString &arg, QString *select);

    // Opens a window on a folder, or on a file's folder with it selected;
    // with a `chooser`, a file chooser's window, answering it (and attached as
    // transient-for `parentWindow` when given). Null if the interface failed
    // to load (the errors are on stderr).
    Backend *open(const QString &folder, const QString &select = {}, QObject *chooser = nullptr,
                  const QString &parentWindow = {});

    // The most recently opened window's active backend.
    Backend *latest() const;
    // The most recently opened QQuickWindow (used by FileManager1::ShowItemProperties).
    QObject *latestWindow() const;

    // Splits a window: a second folder pane, with its own TabModel, history,
    // selection and file work, starting at `folder`. Returns its active
    // FolderPane item, for Main.qml to put on the right.
    Q_INVOKABLE QObject *openSplit(QObject *window, const QString &folder);
    Q_INVOKABLE void closeSplit(QObject *window);

    // Shared Shelf and ActionRegistry across normal windows (Phases 8 & 9).
    ShelfModel *shelf() const { return m_shelf; }
    ActionRegistry *actions() const { return m_actions; }
    TagStore *tagStore() const { return m_tags; }
    SmartFolderStore *smartFolders() const { return m_smartFolders; }
    SidebarConfig *sidebarConfig() const { return m_sidebarConfig; }
    OperationsCenter *opsCenter() const { return m_opsCenter; }
    FileProperties *fileProps() const { return m_fileProps; }
    StorageManager *storage() const { return m_storage; }
    GitProvider *gitProvider() const { return m_git; }
    TerminalSession *terminalSession() const { return m_terminal; }
    // Broadcasts a preference change live to all open normal windows (9.2).
    Q_INVOKABLE void broadcastPreference(const QString &key, const QVariant &value);

    // Tab model accessors for QML and tests.
    Q_INVOKABLE QObject *tabsFor(QObject *window, bool right) const;
    Q_INVOKABLE QObject *paneView(QObject *window, bool right) const;
    Q_INVOKABLE bool activateTab(QObject *window, bool right, quint64 pageId);
    Q_INVOKABLE int pageCount(QObject *window, bool right) const;

    // Tab lifecycle (Phase 7.2).
    Q_INVOKABLE quint64 newTab(QObject *window, bool right, const QString &path = {}, bool activate = true,
                               bool pinned = false, const QString &viewMode = {}, qreal zoom = 0.0);
    Q_INVOKABLE quint64 duplicateTab(QObject *window, bool right, quint64 pageId = 0);
    Q_INVOKABLE bool closeTab(QObject *window, bool right, quint64 pageId = 0, bool force = false);
    Q_INVOKABLE bool closeOtherTabs(QObject *window, bool right, quint64 keepPageId = 0);
    Q_INVOKABLE quint64 reopenTab(QObject *window, bool right);
    Q_INVOKABLE int closedTabCount(QObject *window) const;
    Q_INVOKABLE bool togglePinTab(QObject *window, bool right, quint64 pageId);
    Q_INVOKABLE bool unpinAndCloseTab(QObject *window, bool right, quint64 pageId);
    Q_INVOKABLE bool moveTabIndex(QObject *window, bool right, quint64 pageId, int toIndex);
    Q_INVOKABLE bool reorderTab(QObject *window, bool right, quint64 pageId, int delta);
    Q_INVOKABLE bool cycleTab(QObject *window, bool right, int step);
    // Transfers a live page (never resubmitting pending network requests or
    // duplicating jobs) between panes or regular windows.
    Q_INVOKABLE bool transferTab(QObject *fromWindow, bool fromRight, quint64 pageId,
                                 QObject *toWindow, bool toRight, int toIndex = -1);
    Q_INVOKABLE QObject *detachTab(QObject *window, bool right, quint64 pageId);
    // Drops URLs onto unused space in a tab strip: folders open in new tabs,
    // files reveal in their parent without moving anything.
    Q_INVOKABLE bool dropIntoTabStrip(QObject *window, bool right, const QList<QUrl> &urls);
    // Ctrl+W keyboard contract across tabs and split panes.
    Q_INVOKABLE QString handleCloseShortcut(QObject *window, bool right);
    // Missing-tab recovery actions (7.2.5 / 7.5.3).
    Q_INVOKABLE bool retryMissingTab(QObject *window, bool right, quint64 pageId);
    Q_INVOKABLE bool openMissingParent(QObject *window, bool right, quint64 pageId);
    // Window-close guards for active transfers (7.2.8).
    Q_INVOKABLE bool hasActiveTransfer(QObject *window) const;
    Q_INVOKABLE void cancelWindowTransfers(QObject *window);
    Q_INVOKABLE int windowCount() const { return m_windows.size(); }

    // Active tab drag state (in-process pointer/id lookup, never trusting MIME payloads).
    Q_INVOKABLE void beginTabDrag(QObject *window, bool right, quint64 pageId);
    Q_INVOKABLE void endTabDrag();
    Q_INVOKABLE bool hasActiveTabDrag() const { return m_dragPageId != 0 && !m_dragWindow.isNull(); }
    Q_INVOKABLE bool dropActiveTabDrag(QObject *toWindow, bool toRight, int toIndex = -1);

    // Optional session restoration (Phase 7.5, off by default).
    static void setSessionFile(const QString &file);
    static QString sessionFilePath();
    Q_INVOKABLE bool saveSession(QObject *window = nullptr) const;
    Q_INVOKABLE Backend *restoreSession(const QString &fallbackFolder = {});
    Q_INVOKABLE bool clearSessionData();

    // Split/pane actions (7.4).
    Q_INVOKABLE bool isRightPane(QObject *window, QObject *paneItem) const;
    Q_INVOKABLE bool swapPanes(QObject *window);
    Q_INVOKABLE QString otherPanePath(QObject *window, bool fromRight) const;
    Q_INVOKABLE bool openInOtherPane(QObject *window, bool fromRight, const QString &path);
    Q_INVOKABLE bool toggleLinkedNav(QObject *window);
    Q_INVOKABLE bool linkedNavActive(QObject *window) const;
    Q_INVOKABLE QString linkedNavMessage(QObject *window) const;
    Q_INVOKABLE static QVariantMap compareFolders(const QString &leftPath, const QString &rightPath);

signals:
    void pinnedCloseRequested(QObject *window, bool right, quint64 pageId, const QString &title);
    void tabDragChanged();
    void linkedNavChanged(QObject *window);
    void panesSwapped(QObject *window);

private:
    struct LinkedNav {
        bool active = false;
        QString leftRoot;
        QString rightRoot;
        QString message;
        bool syncing = false;
    };
    struct ClosedTab {
        QString path;
        int index = 0;
        QString viewMode;
        qreal zoom = 0.0;
        bool right = false;
    };
    struct Pane {
        TabModel *tabs = nullptr;
        FileOps *fileOps = nullptr;
        QQmlContext *context = nullptr;     // pane-scoped: fileOps, tabs
        QQmlContext *pageContext = nullptr; // active page-scoped: backend
        QPointer<QObject> item;             // active FolderPane QQuickItem
        quint64 mountedPageId = 0;
        bool isRight = false;
        bool choosing = false;
    };
    struct Window {
        QPointer<QQuickWindow> window;
        QQmlContext *context = nullptr;     // window-scoped: chooser, fileOps
        bool choosing = false;
        Pane left;
        Pane right;
        QList<ClosedTab> closedTabs;
        LinkedNav linked;
    };

    void handleLinkedNavigation(QObject *window, bool fromRight, const QString &newPath);

    Backend *makeBackend(bool choosing);
    bool initPane(Pane &pane, QQmlContext *parentContext, bool isRight, bool choosing);
    QObject *mountActivePage(Window &w, Pane &pane);
    void unmountActivePage(Pane &pane);
    void connectPane(Window &w, Pane &pane);
    Window *find(QObject *window);
    const Window *find(QObject *window) const;
    Pane *findPane(Window &w, bool right);
    const Pane *findPane(const Window &w, bool right) const;
    void recordClosed(Window &w, bool right, Backend *backend, int index, const QString &viewMode, qreal zoom);
    void releasePage(QObject *item, QQmlContext *pageContext);
    void releasePane(Pane &pane);
    void close(QObject *window);

    QQmlEngine *m_engine;
    Plugins *m_plugins;
    Places *m_places;
    ShelfModel *m_shelf = nullptr;
    ActionRegistry *m_actions = nullptr;
    TagStore *m_tags = nullptr;
    SmartFolderStore *m_smartFolders = nullptr;
    SidebarConfig *m_sidebarConfig = nullptr;
    OperationsCenter *m_opsCenter = nullptr;
    FileProperties *m_fileProps = nullptr;
    StorageManager *m_storage = nullptr;
    GitProvider *m_git = nullptr;
    TerminalSession *m_terminal = nullptr;
    QQmlComponent m_component;
    QQmlComponent m_pane;
    // Most recently used first.
    QList<Window> m_windows;
    // Panes queued for deleteLater(), tracked so ~Windows() can destroy any
    // still alive before the QQmlEngine unwinds.
    QList<QPointer<QObject>> m_releasing;
    QPointer<QObject> m_dragWindow;
    bool m_dragRight = false;
    quint64 m_dragPageId = 0;
    static inline QString s_sessionFile;
};
