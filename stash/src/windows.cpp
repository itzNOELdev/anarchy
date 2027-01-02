#include "windows.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlProperty>
#include <QQuickItem>
#include <QQuickWindow>
#include <QSaveFile>
#include <QSet>
#include <QSettings>
#include <QStandardPaths>
#include <QUrl>
#include <utility>

#include "actionregistry.h"
#include "backend.h"
#include "fileops.h"
#include "fileproperties.h"
#include "foldermodel.h"
#include "foreignparent.h"
#include "gitprovider.h"
#include "mounter.h"
#include "notifications.h"
#include "operationscenter.h"
#include "shelfmodel.h"
#include "sidebarconfig.h"
#include "smartfolders.h"
#include "storagemanager.h"
#include "tabmodel.h"
#include "tagstore.h"
#include "terminalsession.h"

static void initQmlCache() {
    Q_INIT_RESOURCE(qmlcache_stash_core);
}

static QString realLocationOrHome(const Backend *backend) {
    if (!backend)
        return QDir::homePath();
    const QString p = backend->path();
    if (p.isEmpty() || FolderModel::isView(p) || !QFileInfo(p).isDir())
        return QDir::homePath();
    return p;
}

static bool isLocalSafePath(const QString &path) {
    if (path.isEmpty() || FolderModel::isView(path) || !path.startsWith('/'))
        return false;
    if (path.startsWith(Mounter::root() + '/'))
        return false;
    return true;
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
      m_shelf(new ShelfModel(this)),
      m_actions(new ActionRegistry(this)),
      m_tags(new TagStore(this)),
      m_smartFolders(new SmartFolderStore(this)),
      m_sidebarConfig(new SidebarConfig(this)),
      m_opsCenter(new OperationsCenter(this)),
      m_fileProps(new FileProperties(this)),
      m_storage(new StorageManager(this)),
      m_git(new GitProvider(this)),
      m_terminal(new TerminalSession(this)),
      m_component((initQmlCache(), engine), QUrl("qrc:/StashUI/Main.qml")),
      m_pane(engine, QUrl("qrc:/StashUI/FolderPane.qml")) {
    m_shelf->loadPins();
    m_tags->load();
    m_smartFolders->load();
    m_sidebarConfig->load();
    engine->rootContext()->setContextProperty("windows", this);
    engine->rootContext()->setContextProperty("shelf", m_shelf);
    engine->rootContext()->setContextProperty("actionRegistry", m_actions);
    engine->rootContext()->setContextProperty("tagStore", m_tags);
    engine->rootContext()->setContextProperty("smartFolders", m_smartFolders);
    engine->rootContext()->setContextProperty("sidebarConfig", m_sidebarConfig);
    engine->rootContext()->setContextProperty("opsCenter", m_opsCenter);
    engine->rootContext()->setContextProperty("fileProps", m_fileProps);
    engine->rootContext()->setContextProperty("storage", m_storage);
    engine->rootContext()->setContextProperty("gitProvider", m_git);
    FolderModel::setGitStatusResolver([git = m_git](const QString &path) {
        if (!git || !git->enabled())
            return 5;
        const QString st = git->statusFor(path);
        if (st == QLatin1String("conflict")) return 0;
        if (st == QLatin1String("modified")) return 1;
        if (st == QLatin1String("added")) return 2;
        if (st == QLatin1String("deleted")) return 3;
        if (st == QLatin1String("untracked")) return 4;
        if (st == QLatin1String("ignored")) return 6;
        return 5;
    });
    engine->rootContext()->setContextProperty("terminalSession", m_terminal);
    // Connect Operations Center failures & dismissals to rate-limited, redacted notifications (17.3).
    connect(m_opsCenter, &OperationsCenter::jobFailed, this,
            [this](const QString &jobId, const QString &label, const QString &error) {
                Q_UNUSED(error);
                Notifications::instance()->send(
                    {label.isEmpty() ? tr("File operation failed") : label,
                     QString(), true, jobId, true},
                    this,
                    [this] {
                        if (QObject *win = latestWindow())
                            QMetaObject::invokeMethod(win, "openOperations");
                    });
            });
    connect(m_opsCenter, &OperationsCenter::jobRetired, this, [](const QString &jobId) {
        Notifications::instance()->retireJob(jobId);
    });
    // Replay failed/partial remaining items through the active pane's FileOps (Phase 13.3).
    connect(m_opsCenter, &OperationsCenter::retryReplay, this,
            [this](const QString &, const QString &kind, const QStringList &remainingPaths, const QString &destination) {
                if (remainingPaths.isEmpty() || destination.isEmpty() || m_windows.isEmpty())
                    return;
                FileOps *ops = m_windows.first().left.fileOps;
                if (!ops)
                    return;
                if (kind == QLatin1String("move"))
                    ops->moveTo(remainingPaths, destination);
                else
                    ops->copyTo(remainingPaths, destination);
            });
    // Rate-limited, body-redacted aggregated progress notification for long-running jobs (17.3).
    connect(m_opsCenter, &OperationsCenter::jobProgressNotice, this,
            [this](const QString &jobId, const QString &label, qreal progress) {
                const QString summary = progress >= 0.0
                    ? tr("%1 (%2%)").arg(label.isEmpty() ? tr("File operation") : label).arg(qRound(progress * 100.0))
                    : (label.isEmpty() ? tr("File operation in progress") : label);
                Notifications::instance()->send(
                    {summary, QString(), false, jobId, true},
                    this,
                    [this] {
                        if (QObject *win = latestWindow())
                            QMetaObject::invokeMethod(win, "openOperations");
                    });
            });
    // Opt-in bidirectional terminal->folder sync with tab validation (15.4).
    connect(m_terminal, &TerminalSession::shellDirectoryChanged, this, [this](quint64 pageId, const QString &path) {
        if (!QFileInfo(path).isDir())
            return;
        for (const Window &w : m_windows) {
            for (const Pane *pane : {&w.left, &w.right}) {
                if (pane->tabs && pane->tabs->activePageId() == pageId && pane->tabs->activeBackend()) {
                    pane->tabs->activeBackend()->navigate(path);
                    return;
                }
            }
        }
    });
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
    backend->folder()->setTagStore(m_tags);
    backend->setChoosing(choosing);
    connect(backend, &Backend::newWindowRequested, this, [this](const QString &path) { open(path); });
    return backend;
}

bool Windows::initPane(Pane &pane, QQmlContext *parentContext, bool isRight, bool choosing) {
    pane.isRight = isRight;
    pane.choosing = choosing;
    pane.fileOps = new FileOps(this);
    connect(pane.fileOps, &FileOps::renamed, m_tags, &TagStore::relocate);
    // Mirror active FileOps jobs into the process-wide Operations Center (13.1).
    auto liveJobId = std::make_shared<QString>();
    connect(pane.fileOps, &FileOps::busyChanged, this, [this, ops = pane.fileOps, liveJobId] {
        const QString text = ops->busy();
        if (!text.isEmpty() && liveJobId->isEmpty()) {
            *liveJobId = m_opsCenter->recordJob(QStringLiteral("fileop"), text, {}, QStringLiteral("running"));
        } else if (text.isEmpty() && !liveJobId->isEmpty()) {
            m_opsCenter->finishJob(*liveJobId, QStringLiteral("completed"));
            liveJobId->clear();
        } else if (!text.isEmpty() && !liveJobId->isEmpty()) {
            m_opsCenter->updateJob(*liveJobId, QStringLiteral("running"), ops->progress());
        }
    });
    connect(pane.fileOps, &FileOps::progressChanged, this, [this, ops = pane.fileOps, liveJobId] {
        if (!liveJobId->isEmpty())
            m_opsCenter->updateJob(*liveJobId, QStringLiteral("running"), ops->progress());
    });
    connect(pane.fileOps, &FileOps::clashChanged, this, [this, ops = pane.fileOps, liveJobId] {
        if (!liveJobId->isEmpty())
            m_opsCenter->updateJob(*liveJobId, ops->clash().isEmpty() ? QStringLiteral("running") : QStringLiteral("attention"));
    });
    pane.tabs = new TabModel(pane.fileOps, this);
    pane.context = new QQmlContext(parentContext, this);
    pane.context->setContextProperty("fileOps", pane.fileOps);
    pane.context->setContextProperty("tabs", pane.tabs);
    return true;
}

void Windows::connectPane(Window &w, Pane &pane) {
    QPointer<QQuickWindow> winPtr = w.window;
    TabModel *tabsPtr = pane.tabs;
    connect(tabsPtr, &TabModel::activeChanged, this, [this, winPtr, tabsPtr] {
        if (!winPtr)
            return;
        Window *found = find(winPtr.data());
        if (!found)
            return;
        Pane &target = (found->right.tabs == tabsPtr) ? found->right : found->left;
        if (!target.tabs)
            return;
        if (target.tabs->activePageId() != target.mountedPageId)
            mountActivePage(*found, target);
    });
    auto wireBackend = [this, winPtr, tabsPtr](Backend *b) {
        if (!b)
            return;
        connect(b, &Backend::pathChanged, this, [this, winPtr, tabsPtr, b] {
            if (!winPtr)
                return;
            Window *wNow = find(winPtr.data());
            if (!wNow || !wNow->linked.active || wNow->linked.syncing)
                return;
            const bool isRight = (wNow->right.tabs == tabsPtr);
            if (tabsPtr->activeBackend() == b)
                handleLinkedNavigation(winPtr.data(), isRight, b->path());
        });
    };
    for (int i = 0; i < tabsPtr->count(); ++i)
        wireBackend(tabsPtr->backendAt(i));
    connect(tabsPtr, &TabModel::pageAdded, this, [tabsPtr, wireBackend](quint64 pageId, int) {
        wireBackend(tabsPtr->backendFor(pageId));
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
        pane.tabs->setViewState(pane.mountedPageId, vm, zm > 0 ? zm : 0.0);
    }

    const bool hadFocus = pane.item && pane.item->property("activeFocus").toBool();
    const bool wasActivePane = w.window && w.window->property("activePane").value<QObject *>() == pane.item.data();

    QObject *oldItem = pane.item.data();
    QQmlContext *oldContext = pane.pageContext;
    pane.item = nullptr;
    pane.pageContext = nullptr;
    pane.mountedPageId = 0;

    // Lazy restore (7.5.3): load pending path only when the tab is actually activated.
    if (pane.tabs) {
        const QString pending = pane.tabs->pendingPath(nextId);
        if (!pending.isEmpty()) {
            pane.tabs->setPendingPath(nextId, {});
            if (isLocalSafePath(pending) && QFileInfo(pending).isDir()) {
                backend->navigate(pending);
            } else {
                pane.tabs->setMissing(nextId, true, pending);
            }
        }
    }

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

    const QString savedView = pane.tabs ? pane.tabs->viewMode(nextId) : QString();
    const qreal savedZoom = pane.tabs ? pane.tabs->zoom(nextId) : 0.0;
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

QObject *Windows::latestWindow() const {
    return m_windows.isEmpty() ? nullptr : m_windows.first().window.data();
}

void Windows::close(QObject *window) {
    for (int i = 0; i < m_windows.size(); ++i) {
        if (m_windows[i].window != window)
            continue;
        if (!m_windows[i].choosing && m_windows.size() == 1) {
            const QString mode = QSettings().value("startupMode", QStringLiteral("home")).toString();
            if (mode == QStringLiteral("restore"))
                saveSession(window);
        }
        Window w = m_windows.takeAt(i);
        // Ordinary Shelf references expire once the last normal window closes (8.4).
        if (!w.choosing && m_shelf) {
            bool anyNormalLeft = false;
            for (const Window &other : m_windows)
                if (!other.choosing) {
                    anyNormalLeft = true;
                    break;
                }
            if (!anyNormalLeft)
                m_shelf->expireUnpinned();
        }
        // Closed tab history is cleared on window close (7.2.5).
        w.closedTabs.clear();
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

const Windows::Pane *Windows::findPane(const Window &w, bool right) const {
    return right ? &w.right : &w.left;
}

void Windows::broadcastPreference(const QString &key, const QVariant &value) {
    if (key.isEmpty())
        return;
    for (const Window &w : m_windows) {
        if (w.choosing || !w.window)
            continue;
        w.window->setProperty(key.toUtf8().constData(), value);
    }
}

bool Windows::isRightPane(QObject *window, QObject *paneItem) const {
    const Window *w = find(window);
    return w && w->right.item.data() == paneItem && paneItem != nullptr;
}

bool Windows::swapPanes(QObject *window) {
    Window *w = find(window);
    if (!w || !w->right.tabs || !w->left.tabs)
        return false;

    QObject *prevActive = w->window ? w->window->property("activePane").value<QObject *>() : nullptr;
    const bool wasLeftFocused = (prevActive == w->left.item.data());

    std::swap(w->left, w->right);
    w->left.isRight = false;
    w->right.isRight = true;
    std::swap(w->linked.leftRoot, w->linked.rightRoot);

    if (w->context) {
        w->context->setContextProperty("backend", w->left.tabs->activeBackend());
        w->context->setContextProperty("fileOps", w->left.fileOps);
        w->context->setContextProperty("tabs", w->left.tabs);
    }

    if (w->window) {
        QMetaObject::invokeMethod(w->window.data(), "attachLeftPane",
                                  Q_ARG(QVariant, QVariant::fromValue(w->left.item.data())));
        QMetaObject::invokeMethod(w->window.data(), "attachRightPane",
                                  Q_ARG(QVariant, QVariant::fromValue(w->right.item.data())));
        // Keep focus on the same logical page after swapping.
        QObject *keep = wasLeftFocused ? w->right.item.data() : w->left.item.data();
        if (keep) {
            w->window->setProperty("activePane", QVariant::fromValue(keep));
            QMetaObject::invokeMethod(keep, "focusView");
        }
    }
    emit panesSwapped(window);
    return true;
}

QString Windows::otherPanePath(QObject *window, bool fromRight) const {
    const Window *w = find(window);
    if (!w || !w->right.tabs)
        return {};
    const Pane *other = findPane(*w, !fromRight);
    if (!other || !other->tabs)
        return {};
    const Backend *b = other->tabs->activeBackend();
    if (!b)
        return {};
    const QString p = b->path();
    if (p.isEmpty() || FolderModel::isView(p) || FileOps::inTrash(p) || !QFileInfo(p).isDir())
        return {};
    return p;
}

bool Windows::openInOtherPane(QObject *window, bool fromRight, const QString &path) {
    Window *w = find(window);
    if (!w || path.isEmpty())
        return false;
    const QFileInfo info(path);
    const bool isDir = FolderModel::isView(path) || info.isDir();
    const QString targetDir = isDir ? path : info.absolutePath();
    if (!w->right.tabs) {
        if (w->window)
            QMetaObject::invokeMethod(w->window.data(), "openSplit");
        if (!w->right.tabs)
            return false;
        fromRight = false;
    }
    Pane *other = findPane(*w, !fromRight);
    if (!other || !other->tabs || !other->tabs->activeBackend())
        return false;
    Backend *b = other->tabs->activeBackend();
    if (isDir)
        b->navigate(targetDir);
    else
        b->showItem(path);
    return true;
}

bool Windows::toggleLinkedNav(QObject *window) {
    Window *w = find(window);
    if (!w || !w->right.tabs)
        return false;
    if (w->linked.active) {
        w->linked = {};
        emit linkedNavChanged(window);
        return false;
    }
    Backend *leftB = w->left.tabs ? w->left.tabs->activeBackend() : nullptr;
    Backend *rightB = w->right.tabs ? w->right.tabs->activeBackend() : nullptr;
    if (!leftB || !rightB || !isLocalSafePath(leftB->path()) || !isLocalSafePath(rightB->path())) {
        w->linked.message = tr("Linked navigation needs local folders in both panes.");
        if (leftB)
            leftB->showMessage(w->linked.message);
        emit linkedNavChanged(window);
        return false;
    }
    w->linked.active = true;
    w->linked.leftRoot = QDir::cleanPath(leftB->path());
    w->linked.rightRoot = QDir::cleanPath(rightB->path());
    w->linked.message.clear();
    emit linkedNavChanged(window);
    return true;
}

bool Windows::linkedNavActive(QObject *window) const {
    const Window *w = find(window);
    return w && w->linked.active;
}

QString Windows::linkedNavMessage(QObject *window) const {
    const Window *w = find(window);
    return w ? w->linked.message : QString();
}

void Windows::handleLinkedNavigation(QObject *window, bool fromRight, const QString &newPath) {
    Window *w = find(window);
    if (!w || !w->linked.active || w->linked.syncing || !w->right.tabs)
        return;
    const QString srcRoot = fromRight ? w->linked.rightRoot : w->linked.leftRoot;
    const QString dstRoot = fromRight ? w->linked.leftRoot : w->linked.rightRoot;
    Pane *srcPane = findPane(*w, fromRight);
    Pane *dstPane = findPane(*w, !fromRight);
    Backend *srcB = srcPane && srcPane->tabs ? srcPane->tabs->activeBackend() : nullptr;
    Backend *dstB = dstPane && dstPane->tabs ? dstPane->tabs->activeBackend() : nullptr;
    if (!srcB || !dstB)
        return;

    const QString clean = QDir::cleanPath(newPath);
    if (clean != srcRoot && !clean.startsWith(srcRoot + '/')) {
        w->linked.active = false;
        w->linked.message = tr("Linked navigation stopped because you left the anchor folder.");
        srcB->showMessage(w->linked.message);
        emit linkedNavChanged(window);
        return;
    }
    if (!QFileInfo(dstRoot).isDir()) {
        w->linked.active = false;
        w->linked.message = tr("Linked navigation stopped because the other anchor folder is unavailable.");
        srcB->showMessage(w->linked.message);
        emit linkedNavChanged(window);
        return;
    }
    const QString rel = clean == srcRoot ? QString() : clean.mid(srcRoot.size());
    const QString target = QDir::cleanPath(dstRoot + rel);
    if (!QFileInfo(target).isDir()) {
        w->linked.active = false;
        w->linked.message = tr("Linked navigation stopped: %1 doesn't exist in the other pane.").arg(rel.isEmpty() ? target : rel);
        srcB->showMessage(w->linked.message);
        emit linkedNavChanged(window);
        return;
    }
    if (QDir::cleanPath(dstB->path()) != target) {
        w->linked.syncing = true;
        dstB->navigate(target);
        w->linked.syncing = false;
    }
}

QVariantMap Windows::compareFolders(const QString &leftPath, const QString &rightPath) {
    QVariantMap out;
    if (!QFileInfo(leftPath).isDir() || !QFileInfo(rightPath).isDir()) {
        out.insert("error", tr("Both panes must show accessible folders to compare."));
        return out;
    }
    auto listChildren = [](const QString &dirPath) {
        QHash<QString, QFileInfo> map;
        QDir dir(dirPath);
        const QFileInfoList entries = dir.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System, QDir::Name);
        for (const QFileInfo &info : entries)
            map.insert(info.fileName(), info);
        return map;
    };
    const auto leftMap = listChildren(leftPath);
    const auto rightMap = listChildren(rightPath);
    QSet<QString> allNames;
    for (auto it = leftMap.cbegin(); it != leftMap.cend(); ++it)
        allNames.insert(it.key());
    for (auto it = rightMap.cbegin(); it != rightMap.cend(); ++it)
        allNames.insert(it.key());
    QStringList sorted = allNames.values();
    sorted.sort(Qt::CaseInsensitive);

    QVariantList rows;
    int leftOnly = 0, rightOnly = 0, changed = 0, equal = 0, uncertain = 0;
    auto kindOf = [](const QFileInfo &info) {
        if (info.isSymLink())
            return QStringLiteral("symlink");
        if (info.isDir())
            return QStringLiteral("folder");
        return QStringLiteral("file");
    };
    for (const QString &name : sorted) {
        const bool inLeft = leftMap.contains(name);
        const bool inRight = rightMap.contains(name);
        QVariantMap row{{"name", name}};
        if (inLeft && !inRight) {
            const QFileInfo &l = leftMap[name];
            row.insert("status", QStringLiteral("left-only"));
            row.insert("leftKind", kindOf(l));
            row.insert("leftSize", l.isDir() ? -1 : l.size());
            row.insert("note", tr("Only in left"));
            ++leftOnly;
        } else if (!inLeft && inRight) {
            const QFileInfo &r = rightMap[name];
            row.insert("status", QStringLiteral("right-only"));
            row.insert("rightKind", kindOf(r));
            row.insert("rightSize", r.isDir() ? -1 : r.size());
            row.insert("note", tr("Only in right"));
            ++rightOnly;
        } else {
            const QFileInfo &l = leftMap[name];
            const QFileInfo &r = rightMap[name];
            const QString lk = kindOf(l);
            const QString rk = kindOf(r);
            row.insert("leftKind", lk);
            row.insert("rightKind", rk);
            row.insert("leftSize", l.isDir() ? -1 : l.size());
            row.insert("rightSize", r.isDir() ? -1 : r.size());
            if (lk != rk) {
                row.insert("status", QStringLiteral("changed"));
                row.insert("note", tr("Different kind"));
                ++changed;
            } else if (lk == "symlink") {
                if (l.symLinkTarget() == r.symLinkTarget()) {
                    row.insert("status", QStringLiteral("equal"));
                    row.insert("note", tr("Same link target"));
                    ++equal;
                } else {
                    row.insert("status", QStringLiteral("changed"));
                    row.insert("note", tr("Different link target"));
                    ++changed;
                }
            } else if (lk == "folder") {
                row.insert("status", QStringLiteral("uncertain"));
                row.insert("note", tr("Folder (not compared recursively)"));
                ++uncertain;
            } else if (l.size() != r.size()) {
                row.insert("status", QStringLiteral("changed"));
                row.insert("note", tr("Different size"));
                ++changed;
            } else if (l.lastModified().isValid() && r.lastModified().isValid()
                       && l.lastModified().toSecsSinceEpoch() == r.lastModified().toSecsSinceEpoch()) {
                row.insert("status", QStringLiteral("equal"));
                row.insert("note", tr("Apparently equal (size and time)"));
                ++equal;
            } else {
                row.insert("status", QStringLiteral("uncertain"));
                row.insert("note", tr("Same size, different or unknown time"));
                ++uncertain;
            }
        }
        rows.append(row);
    }
    out.insert("rows", rows);
    out.insert("leftOnly", leftOnly);
    out.insert("rightOnly", rightOnly);
    out.insert("changed", changed);
    out.insert("equal", equal);
    out.insert("uncertain", uncertain);
    return out;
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
    const QString target = folder.isEmpty() ? realLocationOrHome(w->left.tabs ? w->left.tabs->activeBackend() : nullptr) : folder;
    if (!w->right.tabs) {
        initPane(w->right, w->context, true, w->choosing);
        Backend *backend = makeBackend(w->choosing);
        const QString vm = w->left.item ? w->left.item->property("viewMode").toString() : QString();
        const qreal zm = w->left.item ? w->left.item->property("zoom").toReal() : 0.0;
        w->right.tabs->addPage(backend, -1, true, false, vm, zm > 0 ? zm : 0.0);
        connectPane(*w, w->right);
        if (!mountActivePage(*w, w->right)) {
            releasePane(w->right);
            return nullptr;
        }
        backend->navigate(target);
    } else if (!w->right.item) {
        mountActivePage(*w, w->right);
    }
    return w->right.item;
}

void Windows::closeSplit(QObject *window) {
    if (Window *w = find(window))
        releasePane(w->right);
}

void Windows::recordClosed(Window &w, bool right, Backend *backend, int index, const QString &viewMode, qreal zoom) {
    if (!backend)
        return;
    const QString path = backend->path();
    if (!isLocalSafePath(path))
        return;
    ClosedTab entry{path, index, viewMode, zoom, right};
    w.closedTabs.prepend(entry);
    while (w.closedTabs.size() > kMaxClosedTabs)
        w.closedTabs.removeLast();
}

quint64 Windows::newTab(QObject *window, bool right, const QString &path, bool activate,
                        bool pinned, const QString &viewMode, qreal zoom) {
    Window *w = find(window);
    if (!w || w->choosing)
        return 0;
    Pane *pane = findPane(*w, right);
    if (!pane || !pane->tabs)
        return 0;

    QString target = path;
    QString select;
    if (target.isEmpty()) {
        target = realLocationOrHome(pane->tabs->activeBackend());
    } else {
        const QUrl url(target);
        const QString local = url.isLocalFile() ? url.toLocalFile() : target;
        const QFileInfo info(local);
        if (!FolderModel::isView(local) && (info.exists() || info.isSymLink()) && !info.isDir()) {
            select = info.fileName();
            target = info.absolutePath();
        } else {
            target = local;
        }
    }

    const QString vm = !viewMode.isEmpty() ? viewMode
                     : (pane->item ? pane->item->property("viewMode").toString() : QString());
    const qreal zm = zoom > 0 ? zoom : (pane->item ? pane->item->property("zoom").toReal() : 0.0);

    Backend *backend = makeBackend(false);
    if (pane->tabs->activeBackend())
        backend->folder()->setShowHidden(pane->tabs->activeBackend()->folder()->showHidden());

    const quint64 id = pane->tabs->addPage(backend, -1, activate, pinned, vm, zm);
    if (select.isEmpty()) {
        if (FolderModel::isView(target) || QFileInfo(target).isDir())
            backend->navigate(target);
        else
            pane->tabs->setMissing(id, true, target);
    } else {
        if (select.startsWith('.'))
            backend->folder()->setShowHidden(true);
        backend->showItem(target + "/" + select);
    }
    return id;
}

quint64 Windows::duplicateTab(QObject *window, bool right, quint64 pageId) {
    Window *w = find(window);
    if (!w || w->choosing)
        return 0;
    Pane *pane = findPane(*w, right);
    if (!pane || !pane->tabs)
        return 0;
    const quint64 srcId = pageId != 0 ? pageId : pane->tabs->activePageId();
    const int srcIdx = pane->tabs->indexOfPage(srcId);
    Backend *src = pane->tabs->backendFor(srcId);
    if (srcIdx < 0 || !src)
        return 0;

    const bool srcActive = srcId == pane->tabs->activePageId();
    const QString vm = srcActive && pane->item ? pane->item->property("viewMode").toString() : pane->tabs->viewMode(srcId);
    const qreal zm = srcActive && pane->item ? pane->item->property("zoom").toReal() : pane->tabs->zoom(srcId);

    Backend *copy = makeBackend(false);
    copy->folder()->setShowHidden(src->folder()->showHidden());
    copy->folder()->setSortMode(src->folder()->sortMode());
    copy->folder()->setFoldersFirst(src->folder()->foldersFirst());

    const int insertAt = pane->tabs->isPinned(srcId) ? pane->tabs->pinnedCount() : srcIdx + 1;
    const quint64 id = pane->tabs->addPage(copy, insertAt, true, false, vm, zm);
    const QString target = src->path();
    if (!target.isEmpty() && (FolderModel::isView(target) || QFileInfo(target).isDir()))
        copy->navigate(target);
    else if (pane->tabs->isMissing(srcId))
        pane->tabs->setMissing(id, true, pane->tabs->missingPath(srcId));
    else
        copy->navigate(QDir::homePath());
    return id;
}

bool Windows::closeTab(QObject *window, bool right, quint64 pageId, bool force) {
    Window *w = find(window);
    if (!w || w->choosing)
        return false;
    Pane *pane = findPane(*w, right);
    if (!pane || !pane->tabs)
        return false;
    const quint64 id = pageId != 0 ? pageId : pane->tabs->activePageId();
    const int idx = pane->tabs->indexOfPage(id);
    Backend *backend = pane->tabs->backendFor(id);
    if (idx < 0 || !backend)
        return false;

    if (pane->tabs->isPinned(id) && !force) {
        emit pinnedCloseRequested(window, right, id, backend->title());
        return false;
    }

    if (pane->tabs->count() <= 1) {
        if (right && w->window) {
            recordClosed(*w, right, backend, idx, pane->item ? pane->item->property("viewMode").toString() : QString(),
                         pane->item ? pane->item->property("zoom").toReal() : 0.0);
            QMetaObject::invokeMethod(w->window.data(), "closeSplit");
            return true;
        }
        return false;
    }

    const bool wasActive = id == pane->tabs->activePageId();
    const QString vm = wasActive && pane->item ? pane->item->property("viewMode").toString() : pane->tabs->viewMode(id);
    const qreal zm = wasActive && pane->item ? pane->item->property("zoom").toReal() : pane->tabs->zoom(id);
    if (!pane->tabs->isMissing(id))
        recordClosed(*w, right, backend, idx, vm, zm);
    return pane->tabs->removePage(id);
}

bool Windows::unpinAndCloseTab(QObject *window, bool right, quint64 pageId) {
    Window *w = find(window);
    if (!w)
        return false;
    Pane *pane = findPane(*w, right);
    if (!pane || !pane->tabs)
        return false;
    pane->tabs->setPinned(pageId, false);
    return closeTab(window, right, pageId, true);
}

bool Windows::closeOtherTabs(QObject *window, bool right, quint64 keepPageId) {
    Window *w = find(window);
    if (!w || w->choosing)
        return false;
    Pane *pane = findPane(*w, right);
    if (!pane || !pane->tabs)
        return false;
    const quint64 keep = keepPageId != 0 ? keepPageId : pane->tabs->activePageId();
    const QList<quint64> toClose = pane->tabs->closableOthers(keep);
    if (toClose.isEmpty())
        return false;
    for (quint64 id : toClose)
        closeTab(window, right, id, false);
    return true;
}

quint64 Windows::reopenTab(QObject *window, bool right) {
    Window *w = find(window);
    if (!w || w->choosing || w->closedTabs.isEmpty())
        return 0;
    Pane *pane = findPane(*w, right);
    if (!pane || !pane->tabs)
        return 0;

    int pick = -1;
    for (int i = 0; i < w->closedTabs.size(); ++i) {
        if (w->closedTabs.at(i).right == right) {
            pick = i;
            break;
        }
    }
    if (pick < 0)
        pick = 0;
    const ClosedTab entry = w->closedTabs.takeAt(pick);

    Backend *backend = makeBackend(false);
    const quint64 id = pane->tabs->addPage(backend, entry.index, true, false, entry.viewMode, entry.zoom);
    if (isLocalSafePath(entry.path) && QFileInfo(entry.path).isDir()) {
        backend->navigate(entry.path);
    } else {
        pane->tabs->setMissing(id, true, entry.path);
    }
    return id;
}

int Windows::closedTabCount(QObject *window) const {
    const Window *w = find(window);
    return w ? w->closedTabs.size() : 0;
}

bool Windows::togglePinTab(QObject *window, bool right, quint64 pageId) {
    Window *w = find(window);
    if (!w || w->choosing)
        return false;
    Pane *pane = findPane(*w, right);
    if (!pane || !pane->tabs)
        return false;
    const quint64 id = pageId != 0 ? pageId : pane->tabs->activePageId();
    return pane->tabs->setPinned(id, !pane->tabs->isPinned(id));
}

bool Windows::moveTabIndex(QObject *window, bool right, quint64 pageId, int toIndex) {
    Window *w = find(window);
    if (!w || w->choosing)
        return false;
    Pane *pane = findPane(*w, right);
    return pane && pane->tabs && pane->tabs->movePage(pageId, toIndex);
}

bool Windows::reorderTab(QObject *window, bool right, quint64 pageId, int delta) {
    Window *w = find(window);
    if (!w || w->choosing)
        return false;
    Pane *pane = findPane(*w, right);
    if (!pane || !pane->tabs)
        return false;
    const quint64 id = pageId != 0 ? pageId : pane->tabs->activePageId();
    return pane->tabs->stepPage(id, delta);
}

bool Windows::cycleTab(QObject *window, bool right, int step) {
    Window *w = find(window);
    if (!w || w->choosing)
        return false;
    Pane *pane = findPane(*w, right);
    return pane && pane->tabs && pane->tabs->cycle(step);
}

bool Windows::transferTab(QObject *fromWindow, bool fromRight, quint64 pageId,
                          QObject *toWindow, bool toRight, int toIndex) {
    Window *srcWin = find(fromWindow);
    Window *dstWin = find(toWindow);
    if (!srcWin || !dstWin || srcWin->choosing || dstWin->choosing)
        return false;
    if (srcWin == dstWin && fromRight == toRight)
        return moveTabIndex(fromWindow, fromRight, pageId, toIndex);

    Pane *srcPane = findPane(*srcWin, fromRight);
    Pane *dstPane = findPane(*dstWin, toRight);
    if (!srcPane || !srcPane->tabs || !dstPane || !dstPane->tabs)
        return false;
    if (srcPane->tabs->indexOfPage(pageId) < 0)
        return false;

    // Preserve outgoing view state before moving the live page.
    if (srcPane->item && srcPane->mountedPageId == pageId) {
        srcPane->tabs->setViewState(pageId, srcPane->item->property("viewMode").toString(),
                                    srcPane->item->property("zoom").toReal());
    }

    int oldIdx = -1;
    TabModel::Page moved = srcPane->tabs->takePage(pageId, &oldIdx);
    if (!moved.backend)
        return false;

    // Confirm receiver mounts a working page before tearing down an emptied source pane.
    const quint64 newId = dstPane->tabs->addPage(moved.backend, toIndex, true, moved.pinned, moved.viewMode, moved.zoom);
    if (!moved.missingPath.isEmpty())
        dstPane->tabs->setMissing(newId, moved.missing, moved.missingPath);
    if (!moved.lockedAncestor.isEmpty())
        dstPane->tabs->setLockedAncestor(newId, moved.lockedAncestor);
    if (dstPane->item.isNull() || dstPane->mountedPageId != newId) {
        // Restore to source if receiver failed to mount.
        TabModel::Page rollback = dstPane->tabs->takePage(newId);
        if (rollback.backend)
            srcPane->tabs->addPage(rollback.backend, oldIdx, true, rollback.pinned, rollback.viewMode, rollback.zoom);
        return false;
    }

    if (srcPane->tabs->count() == 0) {
        if (fromRight && srcWin->window) {
            QMetaObject::invokeMethod(srcWin->window.data(), "closeSplit");
        } else if (!fromRight && srcWin->right.tabs && srcWin->right.tabs->count() > 0) {
            // Move the first right tab to left so primary stays populated.
            const quint64 rescueId = srcWin->right.tabs->activePageId();
            transferTab(fromWindow, true, rescueId, fromWindow, false, 0);
        } else if (srcWin->window && m_windows.size() > 1) {
            srcWin->window->close();
        }
    }
    return true;
}

QObject *Windows::detachTab(QObject *window, bool right, quint64 pageId) {
    Window *srcWin = find(window);
    if (!srcWin || srcWin->choosing)
        return nullptr;
    Pane *srcPane = findPane(*srcWin, right);
    if (!srcPane || !srcPane->tabs || srcPane->tabs->indexOfPage(pageId) < 0)
        return nullptr;
    // Never detach the sole tab of the sole pane.
    if (srcPane->tabs->count() <= 1 && (!right && !srcWin->right.tabs))
        return nullptr;

    Backend *targetBackend = srcPane->tabs->backendFor(pageId);
    if (!targetBackend)
        return nullptr;

    const QString vm = (srcPane->item && srcPane->mountedPageId == pageId)
                         ? srcPane->item->property("viewMode").toString()
                         : srcPane->tabs->viewMode(pageId);
    const qreal zm = (srcPane->item && srcPane->mountedPageId == pageId)
                         ? srcPane->item->property("zoom").toReal()
                         : srcPane->tabs->zoom(pageId);

    // Open the receiver window FIRST (with a placeholder folder, replaced by
    // the moved live page) and confirm it works before removing from source.
    Backend *placeholder = open(realLocationOrHome(targetBackend));
    if (!placeholder || m_windows.isEmpty())
        return nullptr;
    QQuickWindow *dstWin = m_windows.first().window.data();
    const quint64 placeholderId = placeholder->pageId();
    if (!dstWin || !transferTab(window, right, pageId, dstWin, false, 0)) {
        if (dstWin)
            dstWin->close();
        return nullptr;
    }
    // Remove the temporary placeholder page so the detached window holds only the moved page.
    if (Window *dw = find(dstWin); dw && dw->left.tabs) {
        dw->left.tabs->removePage(placeholderId);
        dw->left.tabs->setViewState(pageId, vm, zm);
        dw->left.tabs->activate(pageId);
    }
    return dstWin;
}

bool Windows::dropIntoTabStrip(QObject *window, bool right, const QList<QUrl> &urls) {
    Window *w = find(window);
    if (!w || w->choosing || urls.isEmpty())
        return false;
    bool handled = false;
    for (const QUrl &url : urls) {
        if (!url.isLocalFile())
            continue;
        const QString local = url.toLocalFile();
        const QFileInfo info(local);
        if (!info.exists() && !info.isSymLink())
            continue;
        if (newTab(window, right, local, true) != 0)
            handled = true;
    }
    return handled;
}

QString Windows::handleCloseShortcut(QObject *window, bool right) {
    Window *w = find(window);
    if (!w || w->choosing)
        return QStringLiteral("ignored");
    const bool split = w->right.tabs != nullptr;
    const int activeCount = pageCount(window, right);
    const int otherCount = split ? pageCount(window, !right) : 0;

    if (activeCount > 1) {
        const quint64 id = (right ? w->right.tabs : w->left.tabs)->activePageId();
        return closeTab(window, right, id, false) ? QStringLiteral("closed-tab") : QStringLiteral("pinned-prompt");
    }
    if (!split)
        return QStringLiteral("ignored");
    if (!right && otherCount > 1) {
        // Focus secondary pane and require explicit close choice instead of closing several tabs.
        if (w->right.item)
            QMetaObject::invokeMethod(w->right.item.data(), "focusView");
        return QStringLiteral("focused-secondary");
    }
    if (w->window)
        QMetaObject::invokeMethod(w->window.data(), "closeSplit");
    return QStringLiteral("closed-split");
}

bool Windows::retryMissingTab(QObject *window, bool right, quint64 pageId) {
    Window *w = find(window);
    if (!w)
        return false;
    Pane *pane = findPane(*w, right);
    if (!pane || !pane->tabs)
        return false;
    const QString missing = pane->tabs->missingPath(pageId);
    Backend *backend = pane->tabs->backendFor(pageId);
    if (missing.isEmpty() || !backend)
        return false;
    if (QFileInfo(missing).isDir()) {
        pane->tabs->setMissing(pageId, false);
        backend->navigate(missing);
        return true;
    }
    return false;
}

bool Windows::openMissingParent(QObject *window, bool right, quint64 pageId) {
    Window *w = find(window);
    if (!w)
        return false;
    Pane *pane = findPane(*w, right);
    if (!pane || !pane->tabs)
        return false;
    const QString missing = pane->tabs->missingPath(pageId);
    Backend *backend = pane->tabs->backendFor(pageId);
    if (missing.isEmpty() || !backend)
        return false;
    QString walk = QFileInfo(missing).absolutePath();
    while (!walk.isEmpty() && walk != "/" && !QFileInfo(walk).isDir())
        walk = QFileInfo(walk).absolutePath();
    const QString target = QFileInfo(walk).isDir() ? walk : QDir::homePath();
    pane->tabs->setMissing(pageId, false);
    backend->navigate(target);
    return true;
}

bool Windows::hasActiveTransfer(QObject *window) const {
    const Window *w = find(window);
    if (!w)
        return false;
    if (w->left.fileOps && w->left.fileOps->hasActiveWork())
        return true;
    if (w->right.fileOps && w->right.fileOps->hasActiveWork())
        return true;
    return false;
}

void Windows::cancelWindowTransfers(QObject *window) {
    Window *w = find(window);
    if (!w)
        return;
    if (w->left.fileOps)
        w->left.fileOps->cancelAll();
    if (w->right.fileOps)
        w->right.fileOps->cancelAll();
}

void Windows::beginTabDrag(QObject *window, bool right, quint64 pageId) {
    m_dragWindow = window;
    m_dragRight = right;
    m_dragPageId = pageId;
    emit tabDragChanged();
}

void Windows::endTabDrag() {
    if (m_dragPageId == 0 && m_dragWindow.isNull())
        return;
    m_dragWindow = nullptr;
    m_dragRight = false;
    m_dragPageId = 0;
    emit tabDragChanged();
}

bool Windows::dropActiveTabDrag(QObject *toWindow, bool toRight, int toIndex) {
    if (!hasActiveTabDrag())
        return false;
    const bool ok = transferTab(m_dragWindow.data(), m_dragRight, m_dragPageId, toWindow, toRight, toIndex);
    endTabDrag();
    return ok;
}

void Windows::setSessionFile(const QString &file) {
    s_sessionFile = file;
}

QString Windows::sessionFilePath() {
    if (!s_sessionFile.isEmpty())
        return s_sessionFile;
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return base.isEmpty() ? QString() : QDir(base).filePath(QStringLiteral("stash/session.json"));
}

static QJsonArray serializePane(const TabModel *tabs, const QObject *activeItem) {
    QJsonArray arr;
    if (!tabs)
        return arr;
    for (int i = 0; i < tabs->count(); ++i) {
        const Backend *b = tabs->backendAt(i);
        if (!b)
            continue;
        const quint64 id = b->pageId();
        const QString pending = tabs->pendingPath(id);
        const QString missing = tabs->missingPath(id);
        const QString path = !missing.isEmpty() ? missing : (!pending.isEmpty() ? pending : b->path());
        // Never persist remote shares, virtual views, passwords or searches.
        if (!isLocalSafePath(path))
            continue;
        const bool isActive = (id == tabs->activePageId());
        const QString vm = (isActive && activeItem) ? activeItem->property("viewMode").toString() : tabs->viewMode(id);
        const qreal zm = (isActive && activeItem) ? activeItem->property("zoom").toReal() : tabs->zoom(id);
        QJsonObject obj;
        obj.insert("path", path);
        obj.insert("pinned", tabs->isPinned(id));
        if (!vm.isEmpty())
            obj.insert("viewMode", vm);
        if (zm > 0)
            obj.insert("zoom", zm);
        if (isActive)
            obj.insert("active", true);
        arr.append(obj);
    }
    return arr;
}

bool Windows::saveSession(QObject *window) const {
    const QString file = sessionFilePath();
    if (file.isEmpty())
        return false;

    QJsonArray wins;
    for (const Window &w : m_windows) {
        if (w.choosing || (window && w.window.data() != window))
            continue;
        QJsonObject winObj;
        winObj.insert("left", serializePane(w.left.tabs, w.left.item.data()));
        if (w.right.tabs) {
            winObj.insert("split", true);
            winObj.insert("right", serializePane(w.right.tabs, w.right.item.data()));
        } else {
            winObj.insert("split", false);
        }
        if (w.window) {
            winObj.insert("splitOrientation", w.window->property("splitOrientation").toString());
            winObj.insert("splitRatioHorizontal", w.window->property("splitRatioHorizontal").toDouble());
            winObj.insert("splitRatioVertical", w.window->property("splitRatioVertical").toDouble());
        }
        wins.append(winObj);
    }
    if (wins.isEmpty())
        return false;

    QJsonObject root;
    root.insert("version", 1);
    root.insert("windows", wins);

    QDir().mkpath(QFileInfo(file).absolutePath());
    QSaveFile out(file);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    out.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
    return out.commit();
}

Backend *Windows::restoreSession(const QString &fallbackFolder) {
    const QString fallback = !fallbackFolder.isEmpty() && QFileInfo(fallbackFolder).isDir()
                                 ? fallbackFolder
                                 : QDir::homePath();
    const QString file = sessionFilePath();
    QFile in(file);
    if (file.isEmpty() || !in.exists())
        return open(fallback);
    if (!in.open(QIODevice::ReadOnly)) {
        Backend *b = open(fallback);
        if (b)
            b->showMessage(tr("Could not read saved session state. Opened Home instead."));
        return b;
    }

    QJsonParseError err{};
    const QJsonDocument doc = QJsonDocument::fromJson(in.readAll(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        Backend *b = open(fallback);
        if (b)
            b->showMessage(tr("Saved session data was unreadable. Opened Home instead."));
        return b;
    }
    const QJsonObject root = doc.object();
    if (root.value("version").toInt() != 1 || !root.value("windows").isArray()) {
        Backend *b = open(fallback);
        if (b)
            b->showMessage(tr("Saved session format is unsupported. Opened Home instead."));
        return b;
    }
    const QJsonArray wins = root.value("windows").toArray();
    if (wins.isEmpty())
        return open(fallback);

    auto restorePaneTabs = [this](QQuickWindow *win, bool right, const QJsonArray &arr) {
        Window *w = find(win);
        if (!w)
            return;
        Pane *pane = findPane(*w, right);
        if (!pane || !pane->tabs || arr.isEmpty())
            return;
        // Collect valid local entries only.
        struct Entry { QString path; bool pinned; QString vm; qreal zm; bool active; };
        QList<Entry> entries;
        int activeIdx = 0;
        for (const QJsonValue &val : arr) {
            const QJsonObject obj = val.toObject();
            const QString path = obj.value("path").toString();
            if (!isLocalSafePath(path))
                continue;
            Entry e{path, obj.value("pinned").toBool(), obj.value("viewMode").toString(),
                    obj.value("zoom").toDouble(0.0), obj.value("active").toBool()};
            if (e.active)
                activeIdx = entries.size();
            entries.append(e);
        }
        if (entries.isEmpty())
            return;

        // Replace placeholder initial page cleanly after adding restored pages.
        const quint64 placeholderId = pane->tabs->activePageId();
        quint64 targetActiveId = 0;
        for (int i = 0; i < entries.size(); ++i) {
            const Entry &e = entries.at(i);
            Backend *b = makeBackend(false);
            const bool isActive = (i == activeIdx);
            const quint64 id = pane->tabs->addPage(b, -1, false, e.pinned, e.vm, e.zm);
            if (isActive) {
                targetActiveId = id;
                if (QFileInfo(e.path).isDir())
                    b->navigate(e.path);
                else
                    pane->tabs->setMissing(id, true, e.path);
            } else {
                // Lazy restore: do not hit disk until user switches to this tab.
                pane->tabs->setPendingPath(id, e.path);
            }
        }
        if (targetActiveId != 0)
            pane->tabs->activate(targetActiveId);
        if (placeholderId != 0 && pane->tabs->count() > 1)
            pane->tabs->removePage(placeholderId);
    };

    Backend *firstBackend = nullptr;
    for (const QJsonValue &wv : wins) {
        const QJsonObject winObj = wv.toObject();
        Backend *b = open(fallback);
        if (!b || m_windows.isEmpty())
            continue;
        QQuickWindow *win = m_windows.first().window.data();
        if (!firstBackend)
            firstBackend = b;

        const QString orient = winObj.value("splitOrientation").toString();
        if (orient == QStringLiteral("horizontal") || orient == QStringLiteral("vertical"))
            win->setProperty("splitOrientation", orient);
        const double rh = winObj.value("splitRatioHorizontal").toDouble(0.0);
        const double rv = winObj.value("splitRatioVertical").toDouble(0.0);
        if (rh >= 0.2 && rh <= 0.8)
            win->setProperty("splitRatioHorizontal", rh);
        if (rv >= 0.2 && rv <= 0.8)
            win->setProperty("splitRatioVertical", rv);

        restorePaneTabs(win, false, winObj.value("left").toArray());
        if (winObj.value("split").toBool()) {
            QMetaObject::invokeMethod(win, "openSplit");
            restorePaneTabs(win, true, winObj.value("right").toArray());
        }
        if (Window *w = find(win); w && w->left.tabs)
            firstBackend = w->left.tabs->activeBackend();
    }
    return firstBackend ? firstBackend : open(fallback);
}

bool Windows::clearSessionData() {
    const QString file = sessionFilePath();
    if (file.isEmpty() || !QFile::exists(file))
        return true;
    return QFile::remove(file);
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
