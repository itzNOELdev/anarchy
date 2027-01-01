#include "tabmodel.h"

#include <QDir>
#include <QFileInfo>
#include <QHash>
#include <QSet>
#include <QUrl>

#include "backend.h"
#include "fileops.h"
#include "foldermodel.h"
#include "mounter.h"

TabModel::TabModel(FileOps *fileOps, QObject *parent)
    : QAbstractListModel(parent), m_fileOps(fileOps) {}

TabModel::~TabModel() {
    const QList<Page> pages = std::exchange(m_pages, {});
    for (const Page &page : pages) {
        if (page.backend) {
            page.backend->disconnect(this);
            delete page.backend;
        }
    }
}

void TabModel::setFileOps(FileOps *fileOps) {
    m_fileOps = fileOps;
    for (const Page &page : m_pages) {
        if (page.backend)
            page.backend->setFileOps(fileOps);
    }
}

int TabModel::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : m_pages.size();
}

QVariant TabModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_pages.size())
        return {};
    const Page &page = m_pages.at(index.row());
    if (!page.backend)
        return {};
    switch (role) {
    case PageIdRole: return QVariant::fromValue(page.backend->pageId());
    case TitleRole: return page.missing && !page.missingPath.isEmpty() ? QFileInfo(page.missingPath).fileName() : page.backend->title();
    case DisplayTitleRole: return displayTitleFor(index.row());
    case FullPathRole: return fullPathFor(index.row());
    case DisplayPathRole: return displayPathFor(index.row());
    case IconRole: return iconFor(index.row());
    case PinnedRole: return page.pinned;
    case ActiveRole: return page.backend->pageId() == m_activePageId;
    case LoadingRole: return page.backend->folder()->loading();
    case ViewModeRole: return page.viewMode;
    case ZoomRole: return page.zoom;
    case MissingRole: return page.missing;
    case PendingRole: return !page.pendingPath.isEmpty();
    }
    return {};
}

QHash<int, QByteArray> TabModel::roleNames() const {
    return {
        {PageIdRole, "pageId"},
        {TitleRole, "title"},
        {DisplayTitleRole, "displayTitle"},
        {FullPathRole, "fullPath"},
        {DisplayPathRole, "displayPath"},
        {IconRole, "icon"},
        {PinnedRole, "pinned"},
        {ActiveRole, "active"},
        {LoadingRole, "loading"},
        {ViewModeRole, "viewMode"},
        {ZoomRole, "zoom"},
        {MissingRole, "missing"},
        {PendingRole, "pending"},
    };
}

int TabModel::activeIndex() const {
    return indexOfPage(m_activePageId);
}

bool TabModel::hasPinned() const {
    for (const Page &page : m_pages)
        if (page.pinned)
            return true;
    return false;
}

int TabModel::pinnedCount() const {
    int count = 0;
    for (const Page &page : m_pages)
        if (page.pinned)
            ++count;
        else
            break;
    return count;
}

Backend *TabModel::activeBackend() const {
    return backendFor(m_activePageId);
}

Backend *TabModel::backendAt(int index) const {
    return index >= 0 && index < m_pages.size() ? m_pages.at(index).backend : nullptr;
}

Backend *TabModel::backendFor(quint64 pageId) const {
    const int idx = indexOfPage(pageId);
    return idx >= 0 ? m_pages.at(idx).backend : nullptr;
}

int TabModel::indexOfPage(quint64 pageId) const {
    if (pageId == 0)
        return -1;
    for (int i = 0; i < m_pages.size(); ++i)
        if (m_pages.at(i).backend && m_pages.at(i).backend->pageId() == pageId)
            return i;
    return -1;
}

int TabModel::indexOfBackend(const Backend *backend) const {
    if (!backend)
        return -1;
    for (int i = 0; i < m_pages.size(); ++i)
        if (m_pages.at(i).backend == backend)
            return i;
    return -1;
}

int TabModel::clampToGroup(bool pinned, int desired) const {
    const int pins = pinnedCount();
    if (pinned)
        return qBound(0, desired < 0 ? pins : desired, pins);
    return qBound(pins, desired < 0 ? m_pages.size() : desired, m_pages.size());
}

void TabModel::connectBackend(Backend *backend) {
    connect(backend, &Backend::placeChanged, this, [this, backend] {
        const int idx = indexOfBackend(backend);
        if (idx >= 0) {
            notifyAllTitles();
            emit changed();
        }
    });
    connect(backend, &Backend::pathChanged, this, [this, backend] {
        const int idx = indexOfBackend(backend);
        if (idx >= 0) {
            if (m_pages[idx].missing) {
                m_pages[idx].missing = false;
                m_pages[idx].missingPath.clear();
            }
            const QString locked = m_pages[idx].lockedAncestor;
            const QString cur = backend->path();
            if (!locked.isEmpty() && cur != locked && !cur.startsWith(locked + '/'))
                m_pages[idx].lockedAncestor.clear();
            notifyAllTitles();
            emit changed();
        }
    });
    connect(backend->folder(), &FolderModel::loadingChanged, this, [this, backend] {
        const int idx = indexOfBackend(backend);
        if (idx >= 0)
            notifyPage(idx);
    });
}

quint64 TabModel::addPage(Backend *backend, int index, bool shouldActivate, bool pinned,
                          const QString &viewMode, qreal zoom) {
    if (!backend)
        return 0;
    backend->setParent(this);
    if (m_fileOps)
        backend->setFileOps(m_fileOps);
    const quint64 id = backend->pageId();
    const int at = clampToGroup(pinned, index);
    const bool first = m_pages.isEmpty();

    beginInsertRows({}, at, at);
    Page page;
    page.backend = backend;
    page.pinned = pinned;
    page.viewMode = viewMode;
    page.zoom = zoom > 0 ? zoom : 0.0;
    m_pages.insert(at, page);
    endInsertRows();

    connectBackend(backend);
    backend->setActivePage(false);
    emit countChanged();
    emit pageAdded(id, at);
    notifyAllTitles();

    if (shouldActivate || first) {
        const quint64 oldId = m_activePageId;
        if (oldId != id) {
            if (Backend *prev = backendFor(oldId))
                prev->setActivePage(false);
            emit pageAboutToChange(oldId, id);
            m_activePageId = id;
            backend->setActivePage(true);
            notifyPage(indexOfPage(oldId));
            notifyPage(indexOfPage(id));
            emit activeChanged();
        } else {
            backend->setActivePage(true);
        }
    }
    emit changed();
    return id;
}

TabModel::Page TabModel::takePage(quint64 pageId, int *closedIndex) {
    const int idx = indexOfPage(pageId);
    if (idx < 0) {
        if (closedIndex)
            *closedIndex = -1;
        return {};
    }
    if (closedIndex)
        *closedIndex = idx;
    const bool wasActive = pageId == m_activePageId;
    quint64 nextActive = m_activePageId;
    if (wasActive) {
        // Right neighbor if available, otherwise left neighbor.
        if (idx + 1 < m_pages.size())
            nextActive = m_pages.at(idx + 1).backend->pageId();
        else if (idx - 1 >= 0)
            nextActive = m_pages.at(idx - 1).backend->pageId();
        else
            nextActive = 0;
        emit pageAboutToChange(pageId, nextActive);
    }

    beginRemoveRows({}, idx, idx);
    Page taken = m_pages.takeAt(idx);
    endRemoveRows();

    if (taken.backend) {
        taken.backend->disconnect(this);
        taken.backend->setActivePage(false);
    }
    emit countChanged();
    emit pageRemoved(pageId, idx);
    notifyAllTitles();

    if (wasActive) {
        m_activePageId = nextActive;
        if (Backend *next = backendFor(nextActive))
            next->setActivePage(true);
        const int nextIdx = indexOfPage(nextActive);
        if (nextIdx >= 0)
            notifyPage(nextIdx);
        emit activeChanged();
    }
    emit changed();
    return taken;
}

bool TabModel::removePage(quint64 pageId) {
    Page taken = takePage(pageId);
    if (!taken.backend)
        return false;
    taken.backend->deleteLater();
    return true;
}

bool TabModel::movePage(quint64 pageId, int toIndex) {
    const int from = indexOfPage(pageId);
    if (from < 0)
        return false;
    const bool pinned = m_pages.at(from).pinned;
    const int pins = pinnedCount();
    const int minIdx = pinned ? 0 : pins;
    const int maxIdx = pinned ? pins - 1 : m_pages.size() - 1;
    const int to = qBound(minIdx, toIndex, maxIdx);
    if (to == from)
        return false;

    const int destRow = to > from ? to + 1 : to;
    beginMoveRows({}, from, from, {}, destRow);
    m_pages.move(from, to);
    endMoveRows();
    emit pageMoved(pageId, from, to);
    emit activeChanged();
    emit changed();
    return true;
}

bool TabModel::stepPage(quint64 pageId, int delta) {
    const int from = indexOfPage(pageId);
    if (from < 0 || delta == 0)
        return false;
    return movePage(pageId, from + delta);
}

bool TabModel::setPinned(quint64 pageId, bool pinned) {
    const int from = indexOfPage(pageId);
    if (from < 0 || m_pages.at(from).pinned == pinned)
        return false;
    const int pins = pinnedCount();
    const int target = pinned ? pins : qMax(pins - 1, 0);
    m_pages[from].pinned = pinned;
    if (from != target) {
        const int destRow = target > from ? target + 1 : target;
        beginMoveRows({}, from, from, {}, destRow);
        m_pages.move(from, target);
        endMoveRows();
        emit pageMoved(pageId, from, target);
    }
    notifyPage(target);
    emit activeChanged();
    emit changed();
    return true;
}

bool TabModel::isPinned(quint64 pageId) const {
    const int idx = indexOfPage(pageId);
    return idx >= 0 && m_pages.at(idx).pinned;
}

void TabModel::setViewState(quint64 pageId, const QString &viewMode, qreal zoom) {
    const int idx = indexOfPage(pageId);
    if (idx < 0)
        return;
    bool dirty = false;
    if (!viewMode.isEmpty() && m_pages[idx].viewMode != viewMode) {
        m_pages[idx].viewMode = viewMode;
        dirty = true;
    }
    if (zoom > 0 && !qFuzzyCompare(m_pages[idx].zoom, zoom)) {
        m_pages[idx].zoom = zoom;
        dirty = true;
    }
    if (dirty) {
        notifyPage(idx);
        emit changed();
    }
}

QString TabModel::viewMode(quint64 pageId) const {
    const int idx = indexOfPage(pageId);
    return idx >= 0 ? m_pages.at(idx).viewMode : QString();
}

qreal TabModel::zoom(quint64 pageId) const {
    const int idx = indexOfPage(pageId);
    return idx >= 0 ? m_pages.at(idx).zoom : 0.0;
}

void TabModel::setLockedAncestor(quint64 pageId, const QString &path) {
    const int idx = indexOfPage(pageId);
    if (idx < 0 || m_pages[idx].lockedAncestor == path)
        return;
    m_pages[idx].lockedAncestor = path;
    emit changed();
}

QString TabModel::lockedAncestor(quint64 pageId) const {
    const int idx = indexOfPage(pageId);
    return idx >= 0 ? m_pages.at(idx).lockedAncestor : QString();
}

void TabModel::setPendingPath(quint64 pageId, const QString &path) {
    const int idx = indexOfPage(pageId);
    if (idx < 0)
        return;
    m_pages[idx].pendingPath = path;
    notifyAllTitles();
    emit changed();
}

QString TabModel::pendingPath(quint64 pageId) const {
    const int idx = indexOfPage(pageId);
    return idx >= 0 ? m_pages.at(idx).pendingPath : QString();
}

void TabModel::setMissing(quint64 pageId, bool missing, const QString &missingPath) {
    const int idx = indexOfPage(pageId);
    if (idx < 0)
        return;
    m_pages[idx].missing = missing;
    m_pages[idx].missingPath = missing ? missingPath : QString();
    notifyAllTitles();
    emit changed();
}

bool TabModel::isMissing(quint64 pageId) const {
    const int idx = indexOfPage(pageId);
    return idx >= 0 && m_pages.at(idx).missing;
}

QString TabModel::missingPath(quint64 pageId) const {
    const int idx = indexOfPage(pageId);
    return idx >= 0 ? m_pages.at(idx).missingPath : QString();
}

bool TabModel::activate(quint64 pageId) {
    const int idx = indexOfPage(pageId);
    if (idx < 0)
        return false;
    if (m_activePageId == pageId)
        return true;
    const quint64 oldId = m_activePageId;
    const int oldIdx = indexOfPage(oldId);
    if (Backend *old = backendFor(oldId))
        old->setActivePage(false);
    emit pageAboutToChange(oldId, pageId);
    m_activePageId = pageId;
    if (Backend *next = backendFor(pageId))
        next->setActivePage(true);
    if (oldIdx >= 0)
        notifyPage(oldIdx);
    notifyPage(idx);
    emit activeChanged();
    emit changed();
    return true;
}

bool TabModel::activateIndex(int index) {
    if (index < 0 || index >= m_pages.size() || !m_pages.at(index).backend)
        return false;
    return activate(m_pages.at(index).backend->pageId());
}

bool TabModel::cycle(int step) {
    if (m_pages.size() <= 1 || step == 0)
        return false;
    const int cur = qMax(0, activeIndex());
    const int next = ((cur + step) % m_pages.size() + m_pages.size()) % m_pages.size();
    return activateIndex(next);
}

QVariantMap TabModel::get(int index) const {
    if (index < 0 || index >= m_pages.size() || !m_pages.at(index).backend)
        return {};
    const Page &page = m_pages.at(index);
    return {
        {"pageId", QVariant::fromValue(page.backend->pageId())},
        {"title", data(this->index(index, 0), TitleRole)},
        {"displayTitle", displayTitleFor(index)},
        {"fullPath", fullPathFor(index)},
        {"displayPath", displayPathFor(index)},
        {"icon", iconFor(index)},
        {"pinned", page.pinned},
        {"active", page.backend->pageId() == m_activePageId},
        {"loading", page.backend->folder()->loading()},
        {"viewMode", page.viewMode},
        {"zoom", page.zoom},
        {"missing", page.missing},
        {"pending", !page.pendingPath.isEmpty()},
    };
}

QVariantList TabModel::snapshot() const {
    QVariantList list;
    list.reserve(m_pages.size());
    for (int i = 0; i < m_pages.size(); ++i)
        list.append(get(i));
    return list;
}

QList<quint64> TabModel::closableOthers(quint64 keepPageId) const {
    QList<quint64> ids;
    for (const Page &page : m_pages) {
        if (!page.backend)
            continue;
        const quint64 id = page.backend->pageId();
        if (id != keepPageId && !page.pinned)
            ids.append(id);
    }
    return ids;
}

void TabModel::notifyPage(int index) {
    if (index < 0 || index >= m_pages.size())
        return;
    const QModelIndex mi = this->index(index, 0);
    emit dataChanged(mi, mi);
}

void TabModel::notifyAllTitles() {
    if (m_pages.isEmpty())
        return;
    emit dataChanged(index(0, 0), index(m_pages.size() - 1, 0),
                     {TitleRole, DisplayTitleRole, FullPathRole, DisplayPathRole, IconRole, MissingRole, PendingRole});
}

QString TabModel::fullPathFor(int index) const {
    const Page &page = m_pages.at(index);
    if (page.missing && !page.missingPath.isEmpty())
        return page.missingPath;
    if (!page.pendingPath.isEmpty())
        return page.pendingPath;
    return page.backend ? page.backend->path() : QString();
}

QString TabModel::displayPathFor(int index) const {
    const QString path = fullPathFor(index);
    if (FolderModel::isView(path))
        return m_pages.at(index).backend ? m_pages.at(index).backend->title() : path;
    const QString home = QDir::homePath();
    if (path == home)
        return QStringLiteral("~");
    if (path.startsWith(home + '/'))
        return '~' + path.mid(home.size());
    return path;
}

QString TabModel::iconFor(int index) const {
    const QString path = fullPathFor(index);
    if (m_pages.at(index).missing)
        return QStringLiteral("warning");
    if (path == FolderModel::recentPath())
        return QStringLiteral("recent");
    if (FolderModel::isPluginView(path))
        return QStringLiteral("folder");
    if (path == QDir::cleanPath(FileOps::homeTrash() + "/files"))
        return QStringLiteral("trash");
    if (path == QDir::homePath())
        return QStringLiteral("home");
    if (path.startsWith(Mounter::root() + '/'))
        return QStringLiteral("network");
    return QStringLiteral("folder");
}

QString TabModel::displayTitleFor(int index) const {
    const Page &page = m_pages.at(index);
    if (!page.backend)
        return {};
    const QString path = fullPathFor(index);
    const QString base = page.missing && !page.missingPath.isEmpty() ? QFileInfo(page.missingPath).fileName()
                       : !page.pendingPath.isEmpty() ? QFileInfo(page.pendingPath).fileName()
                       : page.backend->title();
    if (base.isEmpty() || FolderModel::isView(path) || path == "/")
        return base.isEmpty() ? tr("Files") : base;

    // Only disambiguate tabs that share the same basename across *different* paths.
    int dupes = 0;
    QStringList otherPaths;
    const QString cleanPath = QDir::cleanPath(path);
    for (int i = 0; i < m_pages.size(); ++i) {
        if (i == index || !m_pages.at(i).backend)
            continue;
        const QString otherPath = fullPathFor(i);
        if (QDir::cleanPath(otherPath) == cleanPath)
            continue;
        const QString otherBase = m_pages.at(i).missing && !m_pages.at(i).missingPath.isEmpty()
                                      ? QFileInfo(m_pages.at(i).missingPath).fileName()
                                  : !m_pages.at(i).pendingPath.isEmpty() ? QFileInfo(m_pages.at(i).pendingPath).fileName()
                                  : m_pages.at(i).backend->title();
        if (otherBase == base) {
            ++dupes;
            otherPaths << otherPath;
        }
    }
    if (dupes == 0)
        return base;

    // Use the shortest distinguishing parent or host.
    const QString gvfs = Mounter::root() + '/';
    if (path.startsWith(gvfs)) {
        const QString host = Backend::mountLabel(path.section('/', 0, 5));
        if (!host.isEmpty())
            return base + QStringLiteral(" · ") + host;
    }
    const QStringList parts = QDir::cleanPath(path).split('/', Qt::SkipEmptyParts);
    for (int depth = 2; depth <= parts.size(); ++depth) {
        const QString parent = parts.at(parts.size() - depth);
        bool unique = true;
        for (const QString &other : otherPaths) {
            const QStringList op = QDir::cleanPath(other).split('/', Qt::SkipEmptyParts);
            if (op.size() >= depth && op.at(op.size() - depth) == parent) {
                unique = false;
                break;
            }
        }
        if (unique)
            return parent + '/' + base;
    }
    return displayPathFor(index);
}
