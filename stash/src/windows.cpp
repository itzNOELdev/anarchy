#include "windows.h"

#include <QDir>
#include <QFileInfo>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlProperty>
#include <QQuickItem>
#include <QQuickWindow>
#include <QUrl>
#include <utility>

#include "backend.h"
#include "fileops.h"
#include "foreignparent.h"
#include "tabmodel.h"

static void initQmlCache() {
    Q_INIT_RESOURCE(qmlcache_stash_core);
}

QString Windows::startPath(const QString &arg, QString *select) {
    if (arg.isEmpty())
        return QDir::homePath();
    const QUrl url(arg);
    const QString path = url.isLocalFile() ? url.toLocalFile() : QFileInfo(arg).absoluteFilePath();
    const QFileInfo info(path);
    if (info.isDir())
        return info.absoluteFilePath();
    if (info.exists() || info.isSymLink()) {
        if (select)
            *select = info.fileName();
        return info.absolutePath();
    }
    return QDir::homePath();
}

Windows::Windows(QQmlEngine *engine, Plugins *plugins, Places *places, QObject *parent)
    : QObject(parent), m_engine(engine), m_plugins(plugins), m_places(places),
      m_component((initQmlCache(), engine), QUrl("qrc:/StashUI/Main.qml")),
      m_pane(engine, QUrl("qrc:/StashUI/FolderPane.qml")) {
    engine->rootContext()->setContextProperty("windows", this);
    // Only a file chooser's windows have one.
    engine->rootContext()->setContextProperty("chooser", static_cast<QObject *>(nullptr));
}

Windows::~Windows() {
    const QList<QPointer<QObject>> releasing = std::exchange(m_releasing, {});
    for (const QPointer<QObject> &item : releasing) {
        if (item) {
            item->disconnect(this);
            delete item.data();
        }
    }
    const QList<Window> open = std::exchange(m_windows, {});
    for (const Window &w : open) {
        if (w.window)
            w.window->disconnect(this);
        delete w.right.item.data();
        delete w.left.item.data();
        delete w.window.data();
    }
}

Backend *Windows::makeBackend(bool choosing) {
    auto *backend = new Backend({}, this);
    backend->setPlugins(m_plugins);
    if (m_places)
        backend->setPlaces(m_places);
    backend->setChoosing(choosing);
    connect(backend, &Backend::newWindowRequested, this, [this](const QString &path) { open(path); });
    return backend;
}

bool Windows::initPane(Pane &pane, QQmlContext *parentContext, bool isRight, bool choosing) {
    pane.isRight = isRight;
    pane.choosing = choosing;
    pane.fileOps = new FileOps(this);
    pane.tabs = new TabModel(pane.fileOps, this);
    pane.context = new QQmlContext(parentContext, this);
    pane.context->setContextProperty("fileOps", pane.fileOps);
    pane.context->setContextProperty("tabs", pane.tabs);
    return true;
}

void Windows::connectPane(Window &w, Pane &pane) {
    QPointer<QQuickWindow> winPtr = w.window;
    const bool isRight = pane.isRight;
    connect(pane.tabs, &TabModel::activeChanged, this, [this, winPtr, isRight] {
        if (!winPtr)
            return;
        Window *found = find(winPtr.data());
        if (!found)
            return;
        Pane &target = isRight ? found->right : found->left;
        if (!target.tabs)
            return;
        if (target.tabs->activePageId() != target.mountedPageId)
            mountActivePage(*found, target);
    });
}

void Windows::unmountActivePage(Pane &pane) {
    if (pane.item || pane.pageContext) {
        releasePage(pane.item, pane.pageContext);
        pane.item = nullptr;
        pane.pageContext = nullptr;
        pane.mountedPageId = 0;
    }
}

QObject *Windows::mountActivePage(Window &w, Pane &pane) {
    Backend *backend = pane.tabs ? pane.tabs->activeBackend() : nullptr;
    if (!backend) {
        unmountActivePage(pane);
        return nullptr;
    }
    const quint64 nextId = backend->pageId();
    if (pane.mountedPageId == nextId && pane.item)
        return pane.item;

    // Remember the outgoing view's layout state before destroying its delegates.
    if (pane.item && pane.mountedPageId != 0 && pane.tabs) {
        const QString vm = pane.item->property("viewMode").toString();
        const qreal zm = pane.item->property("zoom").toReal();
        pane.tabs->setViewState(pane.mountedPageId, vm, zm > 0 ? zm : 1.0);
    }

    const bool hadFocus = pane.item && pane.item->property("activeFocus").toBool();
    const bool wasActivePane = w.window && w.window->property("activePane").value<QObject *>() == pane.item.data();

    QObject *oldItem = pane.item.data();
    QQmlContext *oldContext = pane.pageContext;
    pane.item = nullptr;
    pane.pageContext = nullptr;
    pane.mountedPageId = 0;

    auto *pageContext = new QQmlContext(pane.context, this);
    pageContext->setContextProperty("backend", backend);
    QObject *created = m_pane.create(pageContext);
    if (!created) {
        qWarning().noquote() << m_pane.errorString();
        pageContext->deleteLater();
        releasePage(oldItem, oldContext);
        return nullptr;
    }
    QQmlEngine::setObjectOwnership(created, QQmlEngine::CppOwnership);
    pane.item = created;
    pane.pageContext = pageContext;
    pane.mountedPageId = nextId;

    const QString savedView = pane.tabs->viewMode(nextId);
    const qreal savedZoom = pane.tabs->zoom(nextId);
    created->setProperty("closable", pane.isRight);

    if (w.window) {
        const char *slot = pane.isRight ? "attachRightPane" : "attachLeftPane";
        QMetaObject::invokeMethod(w.window.data(), slot, Q_ARG(QVariant, QVariant::fromValue(created)));
        if (!pane.isRight && w.context)
            w.context->setContextProperty("backend", backend);
        if (!savedView.isEmpty())
            QQmlProperty(created, QStringLiteral("viewMode")).write(savedView);
        if (savedZoom > 0)
            QQmlProperty(created, QStringLiteral("zoom")).write(savedZoom);
        if (wasActivePane || (!pane.isRight && !w.window->property("activePane").value<QObject *>()))
            w.window->setProperty("activePane", QVariant::fromValue(created));
        if (hadFocus)
            QMetaObject::invokeMethod(created, "focusView");
    } else {
        if (!savedView.isEmpty())
            QQmlProperty(created, QStringLiteral("viewMode")).write(savedView);
        if (savedZoom > 0)
            QQmlProperty(created, QStringLiteral("zoom")).write(savedZoom);
    }

    releasePage(oldItem, oldContext);
    return created;
}

Backend *Windows::open(const QString &folder, const QString &select, QObject *chooser, const QString &parentWindow) {
    Window w;
    w.choosing = chooser != nullptr;
    w.context = new QQmlContext(m_engine->rootContext(), this);
    if (chooser)
        w.context->setContextProperty("chooser", chooser);

    initPane(w.left, w.context, false, w.choosing);
    Backend *backend = makeBackend(w.choosing);
    w.left.tabs->addPage(backend, -1, true, false);
    w.context->setContextProperty("backend", backend);
    w.context->setContextProperty("fileOps", w.left.fileOps);
    w.context->setContextProperty("tabs", w.left.tabs);

    QObject *rootObj = m_component.create(w.context);
    auto *window = qobject_cast<QQuickWindow *>(rootObj);
    if (!window) {
        qWarning().noquote() << m_component.errorString();
        delete rootObj;
        releasePane(w.left);
        if (w.context)
            w.context->deleteLater();
        return nullptr;
    }
    w.window = window;
    if (!parentWindow.isEmpty())
        ForeignParent::attach(window, parentWindow);

    m_windows.prepend(w);
    Window &stored = m_windows.first();
    connectPane(stored, stored.left);
    connect(window, &QQuickWindow::closing, this, [this, window] { close(window); });

    if (!mountActivePage(stored, stored.left)) {
        close(window);
        return nullptr;
    }

    if (select.isEmpty()) {
        backend->navigate(folder);
    } else {
        if (select.startsWith('.'))
            backend->folder()->setShowHidden(true);
        backend->showItem(folder + "/" + select);
    }
    return backend;
}

Backend *Windows::latest() const {
    return m_windows.isEmpty() || !m_windows.first().left.tabs ? nullptr : m_windows.first().left.tabs->activeBackend();
}

void Windows::close(QObject *window) {
    for (int i = 0; i < m_windows.size(); ++i) {
        if (m_windows[i].window != window)
            continue;
        Window w = m_windows.takeAt(i);
        if (w.window) {
            m_releasing.removeIf([](const QPointer<QObject> &p) { return p.isNull(); });
            m_releasing.append(w.window.data());
            w.window->deleteLater();
        }
        releasePane(w.right);
        releasePane(w.left);
        if (w.context)
            w.context->deleteLater();
        return;
    }
}

Windows::Window *Windows::find(QObject *window) {
    for (Window &w : m_windows)
        if (w.window == window)
            return &w;
    return nullptr;
}

const Windows::Window *Windows::find(QObject *window) const {
    for (const Window &w : m_windows)
        if (w.window == window)
            return &w;
    return nullptr;
}

Windows::Pane *Windows::findPane(Window &w, bool right) {
    return right ? &w.right : &w.left;
}

QObject *Windows::tabsFor(QObject *window, bool right) const {
    const Window *w = find(window);
    if (!w)
        return nullptr;
    return right ? w->right.tabs : w->left.tabs;
}

QObject *Windows::paneView(QObject *window, bool right) const {
    const Window *w = find(window);
    if (!w)
        return nullptr;
    return right ? w->right.item.data() : w->left.item.data();
}

bool Windows::activateTab(QObject *window, bool right, quint64 pageId) {
    Window *w = find(window);
    if (!w)
        return false;
    Pane *pane = findPane(*w, right);
    if (!pane || !pane->tabs)
        return false;
    return pane->tabs->activate(pageId);
}

int Windows::pageCount(QObject *window, bool right) const {
    const Window *w = find(window);
    if (!w)
        return 0;
    const TabModel *tabs = right ? w->right.tabs : w->left.tabs;
    return tabs ? tabs->count() : 0;
}

QObject *Windows::openSplit(QObject *window, const QString &folder) {
    Window *w = find(window);
    if (!w)
        return nullptr;
    if (!w->right.tabs) {
        initPane(w->right, w->context, true, w->choosing);
        Backend *backend = makeBackend(w->choosing);
        const QString vm = w->left.item ? w->left.item->property("viewMode").toString() : QString();
        const qreal zm = w->left.item ? w->left.item->property("zoom").toReal() : 1.0;
        w->right.tabs->addPage(backend, -1, true, false, vm, zm > 0 ? zm : 1.0);
        connectPane(*w, w->right);
        if (!mountActivePage(*w, w->right)) {
            releasePane(w->right);
            return nullptr;
        }
        backend->navigate(folder);
    } else if (!w->right.item) {
        mountActivePage(*w, w->right);
    }
    return w->right.item;
}

void Windows::closeSplit(QObject *window) {
    if (Window *w = find(window))
        releasePane(w->right);
}

void Windows::releasePage(QObject *item, QQmlContext *pageContext) {
    if (item) {
        m_releasing.removeIf([](const QPointer<QObject> &p) { return p.isNull(); });
        m_releasing.append(item);
        item->deleteLater();
    }
    if (pageContext)
        pageContext->deleteLater();
}

void Windows::releasePane(Pane &pane) {
    unmountActivePage(pane);
    if (pane.tabs) {
        pane.tabs->disconnect(this);
        pane.tabs->deleteLater();
    }
    if (pane.fileOps)
        pane.fileOps->deleteWhenDone();
    if (pane.context)
        pane.context->deleteLater();
    pane = {};
}
