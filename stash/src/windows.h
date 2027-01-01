#pragma once

#include <QList>
#include <QObject>
#include <QPointer>
#include <QQmlComponent>

class Backend;
class FileOps;
class Places;
class Plugins;
class TabModel;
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

    // Splits a window: a second folder pane, with its own TabModel, history,
    // selection and file work, starting at `folder`. Returns its active
    // FolderPane item, for Main.qml to put on the right.
    Q_INVOKABLE QObject *openSplit(QObject *window, const QString &folder);
    Q_INVOKABLE void closeSplit(QObject *window);

    // Tab model accessors for QML and tests.
    Q_INVOKABLE QObject *tabsFor(QObject *window, bool right) const;
    Q_INVOKABLE QObject *paneView(QObject *window, bool right) const;
    Q_INVOKABLE bool activateTab(QObject *window, bool right, quint64 pageId);
    Q_INVOKABLE int pageCount(QObject *window, bool right) const;

private:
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
    };

    Backend *makeBackend(bool choosing);
    bool initPane(Pane &pane, QQmlContext *parentContext, bool isRight, bool choosing);
    QObject *mountActivePage(Window &w, Pane &pane);
    void unmountActivePage(Pane &pane);
    void connectPane(Window &w, Pane &pane);
    Window *find(QObject *window);
    const Window *find(QObject *window) const;
    Pane *findPane(Window &w, bool right);
    void releasePage(QObject *item, QQmlContext *pageContext);
    void releasePane(Pane &pane);
    void close(QObject *window);

    QQmlEngine *m_engine;
    Plugins *m_plugins;
    Places *m_places;
    QQmlComponent m_component;
    QQmlComponent m_pane;
    // Most recently used first.
    QList<Window> m_windows;
    // Panes queued for deleteLater(), tracked so ~Windows() can destroy any
    // still alive before the QQmlEngine unwinds.
    QList<QPointer<QObject>> m_releasing;
};
