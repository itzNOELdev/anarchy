#include "shelfmodel.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QStorageInfo>
#include <algorithm>
#include <sys/stat.h>

#include "fileops.h"
#include "foldermodel.h"
#include "mounter.h"

ShelfModel::ShelfModel(QObject *parent) : QAbstractListModel(parent) {}

int ShelfModel::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : m_items.size();
}

QVariant ShelfModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_items.size())
        return {};
    const Item &item = m_items.at(index.row());
    switch (role) {
    case PathRole: return item.path;
    case NameRole: return QFileInfo(item.path).fileName().isEmpty() ? item.path : QFileInfo(item.path).fileName();
    case DisplayPathRole: return displayPathFor(item.path);
    case KindRole: return item.kind;
    case PinnedRole: return item.pinned;
    case StatusRole: return item.status;
    case StatusLabelRole: return statusLabel(item.status);
    case OverlappedRole: return isOverlappedAt(index.row());
    }
    return {};
}

QHash<int, QByteArray> ShelfModel::roleNames() const {
    return {
        {PathRole, "path"},
        {NameRole, "name"},
        {DisplayPathRole, "displayPath"},
        {KindRole, "kind"},
        {PinnedRole, "pinned"},
        {StatusRole, "status"},
        {StatusLabelRole, "statusLabel"},
        {OverlappedRole, "overlapped"},
    };
}

int ShelfModel::pinnedCount() const {
    int n = 0;
    for (const Item &item : m_items)
        if (item.pinned)
            ++n;
    return n;
}

int ShelfModel::invalidCount() const {
    int n = 0;
    for (const Item &item : m_items)
        if (item.status != QStringLiteral("ok"))
            ++n;
    return n;
}

int ShelfModel::overlapCount() const {
    return overlappingCount();
}

void ShelfModel::setOpen(bool open) {
    if (m_open == open)
        return;
    m_open = open;
    if (m_open)
        revalidate();
    emit openChanged();
}

bool ShelfModel::inspect(const QString &path, QString *kind, quint64 *device, quint64 *inode, bool *hasIdentity) {
    struct stat st{};
    if (::lstat(QFile::encodeName(path).constData(), &st) != 0) {
        if (hasIdentity)
            *hasIdentity = false;
        return false;
    }
    if (kind) {
        if (S_ISLNK(st.st_mode))
            *kind = QStringLiteral("symlink");
        else if (S_ISDIR(st.st_mode))
            *kind = QStringLiteral("folder");
        else
            *kind = QStringLiteral("file");
    }
    if (device)
        *device = quint64(st.st_dev);
    if (inode)
        *inode = quint64(st.st_ino);
    if (hasIdentity)
        *hasIdentity = true;
    return true;
}

bool ShelfModel::isSafeLocalPinPath(const QString &path) {
    if (path.isEmpty() || !path.startsWith('/') || FolderModel::isView(path))
        return false;
    if (path.startsWith(Mounter::root() + '/'))
        return false;
    if (FileOps::inTrash(path))
        return false;
    return true;
}

bool ShelfModel::isDisconnectablePath(const QString &path) {
    if (path.startsWith(Mounter::root() + '/'))
        return true;
    static const QStringList prefixes{QStringLiteral("/run/media/"), QStringLiteral("/media/"), QStringLiteral("/mnt/")};
    for (const QString &prefix : prefixes)
        if (path.startsWith(prefix))
            return true;
    return false;
}

QString ShelfModel::classifyStatus(const Item &item) {
    if (FileOps::inTrash(item.path))
        return QStringLiteral("trashed");
    QString kind;
    quint64 dev = 0, ino = 0;
    bool hasId = false;
    if (!inspect(item.path, &kind, &dev, &ino, &hasId)) {
        if (isDisconnectablePath(item.path)) {
            const QStorageInfo info(QFileInfo(item.path).absolutePath());
            if (!info.isValid() || !info.isReady() || info.rootPath() == QStringLiteral("/"))
                return QStringLiteral("disconnected");
        }
        return QStringLiteral("missing");
    }
    if (item.hasIdentity && (dev != item.device || ino != item.inode))
        return QStringLiteral("replaced");
    if (!item.kind.isEmpty() && kind != item.kind)
        return QStringLiteral("replaced");
    return QStringLiteral("ok");
}

QString ShelfModel::statusLabel(const QString &status) {
    if (status == QStringLiteral("missing"))
        return tr("Missing");
    if (status == QStringLiteral("replaced"))
        return tr("Replaced");
    if (status == QStringLiteral("trashed"))
        return tr("In Trash");
    if (status == QStringLiteral("disconnected"))
        return tr("Disconnected");
    return {};
}

QString ShelfModel::displayPathFor(const QString &path) {
    const QString home = QDir::homePath();
    if (path == home)
        return QStringLiteral("~");
    if (path.startsWith(home + '/'))
        return '~' + path.mid(home.size());
    return path;
}

int ShelfModel::indexOfPath(const QString &path) const {
    const QString clean = QDir::cleanPath(path);
    for (int i = 0; i < m_items.size(); ++i)
        if (m_items.at(i).path == clean)
            return i;
    return -1;
}

bool ShelfModel::isOverlappedAt(int index) const {
    if (index < 0 || index >= m_items.size())
        return false;
    const Item &target = m_items.at(index);
    for (int i = 0; i < m_items.size(); ++i) {
        if (i == index)
            continue;
        const Item &other = m_items.at(i);
        if (other.kind != QStringLiteral("folder") || other.status != QStringLiteral("ok"))
            continue;
        const QString prefix = other.path.endsWith('/') ? other.path : other.path + '/';
        if (target.path.startsWith(prefix))
            return true;
    }
    return false;
}

int ShelfModel::add(const QStringList &paths) {
    int added = 0;
    for (const QString &raw : paths) {
        if (raw.isEmpty() || !raw.startsWith('/') || FolderModel::isView(raw))
            continue;
        const QString clean = QDir::cleanPath(raw);
        if (indexOfPath(clean) >= 0)
            continue;
        Item item;
        item.path = clean;
        item.kind = QStringLiteral("file");
        if (inspect(clean, &item.kind, &item.device, &item.inode, &item.hasIdentity))
            item.status = FileOps::inTrash(clean) ? QStringLiteral("trashed") : QStringLiteral("ok");
        else
            item.status = isDisconnectablePath(clean) ? QStringLiteral("disconnected") : QStringLiteral("missing");

        const int at = m_items.size();
        beginInsertRows({}, at, at);
        m_items.append(item);
        endInsertRows();
        ++added;
    }
    if (added > 0) {
        emit countChanged();
        notifyAll();
        emit changed();
    }
    return added;
}

int ShelfModel::addUrls(const QList<QUrl> &urls) {
    QStringList paths;
    for (const QUrl &url : urls)
        if (url.isLocalFile())
            paths << url.toLocalFile();
    return add(paths);
}

bool ShelfModel::contains(const QString &path) const {
    return indexOfPath(path) >= 0;
}

bool ShelfModel::remove(const QString &path) {
    const int idx = indexOfPath(path);
    if (idx < 0)
        return false;
    const bool wasPinned = m_items.at(idx).pinned;
    beginRemoveRows({}, idx, idx);
    m_items.removeAt(idx);
    endRemoveRows();
    if (wasPinned)
        savePins();
    emit countChanged();
    notifyAll();
    emit changed();
    return true;
}

int ShelfModel::removeMany(const QStringList &paths) {
    int removed = 0;
    bool touchedPin = false;
    for (const QString &p : paths) {
        const int idx = indexOfPath(p);
        if (idx < 0)
            continue;
        touchedPin = touchedPin || m_items.at(idx).pinned;
        beginRemoveRows({}, idx, idx);
        m_items.removeAt(idx);
        endRemoveRows();
        ++removed;
    }
    if (removed > 0) {
        if (touchedPin)
            savePins();
        emit countChanged();
        notifyAll();
        emit changed();
    }
    return removed;
}

void ShelfModel::clearUnpinned() {
    bool removedAny = false;
    for (int i = m_items.size() - 1; i >= 0; --i) {
        if (!m_items.at(i).pinned) {
            beginRemoveRows({}, i, i);
            m_items.removeAt(i);
            endRemoveRows();
            removedAny = true;
        }
    }
    if (removedAny) {
        emit countChanged();
        notifyAll();
        emit changed();
    }
}

void ShelfModel::clearAll() {
    if (m_items.isEmpty())
        return;
    const bool hadPins = pinnedCount() > 0;
    beginResetModel();
    m_items.clear();
    endResetModel();
    if (hadPins)
        savePins();
    emit countChanged();
    emit changed();
}

bool ShelfModel::setPinned(const QString &path, bool pinned) {
    const int idx = indexOfPath(path);
    if (idx < 0 || m_items.at(idx).pinned == pinned)
        return false;
    m_items[idx].pinned = pinned;
    savePins();
    const QModelIndex mi = index(idx, 0);
    emit dataChanged(mi, mi, {PinnedRole});
    emit changed();
    return true;
}

bool ShelfModel::togglePin(const QString &path) {
    const int idx = indexOfPath(path);
    return idx >= 0 && setPinned(path, !m_items.at(idx).pinned);
}

bool ShelfModel::move(int fromIndex, int toIndex) {
    if (fromIndex < 0 || fromIndex >= m_items.size() || toIndex < 0 || toIndex >= m_items.size() || fromIndex == toIndex)
        return false;
    const int dest = toIndex > fromIndex ? toIndex + 1 : toIndex;
    beginMoveRows({}, fromIndex, fromIndex, {}, dest);
    m_items.move(fromIndex, toIndex);
    endMoveRows();
    savePins();
    emit changed();
    return true;
}

bool ShelfModel::step(const QString &path, int delta) {
    const int idx = indexOfPath(path);
    if (idx < 0 || delta == 0)
        return false;
    return move(idx, qBound(0, idx + delta, m_items.size() - 1));
}

bool ShelfModel::relocate(const QString &oldPath, const QString &newPath) {
    const int idx = indexOfPath(oldPath);
    const QString cleanNew = QDir::cleanPath(newPath);
    if (idx < 0 || cleanNew.isEmpty() || !cleanNew.startsWith('/'))
        return false;
    if (cleanNew != m_items.at(idx).path && indexOfPath(cleanNew) >= 0)
        return false;
    Item &item = m_items[idx];
    item.path = cleanNew;
    item.hasIdentity = false;
    if (inspect(cleanNew, &item.kind, &item.device, &item.inode, &item.hasIdentity))
        item.status = FileOps::inTrash(cleanNew) ? QStringLiteral("trashed") : QStringLiteral("ok");
    else
        item.status = isDisconnectablePath(cleanNew) ? QStringLiteral("disconnected") : QStringLiteral("missing");
    if (item.pinned)
        savePins();
    notifyAll();
    emit changed();
    return true;
}

QStringList ShelfModel::allPaths() const {
    QStringList out;
    out.reserve(m_items.size());
    for (const Item &item : m_items)
        out.append(item.path);
    return out;
}

QStringList ShelfModel::effectivePaths(const QStringList &subset) const {
    const QStringList raw = subset.isEmpty() ? allPaths() : subset;
    QStringList dirs;
    QStringList unique;
    for (const QString &p : raw) {
        const QString clean = QDir::cleanPath(p);
        if (unique.contains(clean))
            continue;
        unique.append(clean);
        const int idx = indexOfPath(clean);
        if (idx >= 0 && m_items.at(idx).kind == QStringLiteral("folder"))
            dirs.append(clean);
    }
    QStringList effective;
    for (const QString &clean : unique) {
        bool subsumed = false;
        for (const QString &dir : dirs) {
            if (dir == clean)
                continue;
            const QString prefix = dir.endsWith('/') ? dir : dir + '/';
            if (clean.startsWith(prefix)) {
                subsumed = true;
                break;
            }
        }
        if (!subsumed)
            effective.append(clean);
    }
    return effective;
}

int ShelfModel::overlappingCount(const QStringList &subset) const {
    const QStringList raw = subset.isEmpty() ? allPaths() : subset;
    return qMax(0, raw.size() - effectivePaths(raw).size());
}

void ShelfModel::revalidate() {
    bool anyChanged = false;
    for (Item &item : m_items) {
        const QString next = classifyStatus(item);
        if (next != item.status) {
            item.status = next;
            anyChanged = true;
        }
    }
    if (anyChanged) {
        notifyAll();
        emit changed();
    }
}

QVariantMap ShelfModel::resolveForAction(const QStringList &subset) {
    revalidate();
    const QStringList candidates = subset.isEmpty() ? allPaths() : subset;
    QStringList valid;
    QVariantList skipped;
    for (const QString &raw : candidates) {
        const int idx = indexOfPath(raw);
        if (idx < 0)
            continue;
        const Item &item = m_items.at(idx);
        if (item.status == QStringLiteral("ok")) {
            valid.append(item.path);
        } else {
            skipped.append(QVariantMap{
                {"path", item.path},
                {"name", QFileInfo(item.path).fileName()},
                {"status", item.status},
                {"statusLabel", statusLabel(item.status)},
            });
        }
    }
    const QStringList effective = effectivePaths(valid);
    return {
        {"valid", valid},
        {"effective", effective},
        {"skipped", skipped},
        {"overlaps", qMax(0, valid.size() - effective.size())},
    };
}

void ShelfModel::removeMoved(const QStringList &movedPaths) {
    QStringList gone;
    for (const QString &p : movedPaths) {
        if (!QFileInfo::exists(p) && !QFileInfo(p).isSymLink())
            gone.append(p);
    }
    if (!gone.isEmpty())
        removeMany(gone);
    revalidate();
}

void ShelfModel::expireUnpinned() {
    clearUnpinned();
    savePins();
}

void ShelfModel::setPinsFile(const QString &file) {
    s_pinsFile = file;
}

QString ShelfModel::pinsFilePath() {
    if (!s_pinsFile.isEmpty())
        return s_pinsFile;
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return base.isEmpty() ? QString() : QDir(base).filePath(QStringLiteral("stash/shelf.json"));
}

bool ShelfModel::savePins() const {
    const QString file = pinsFilePath();
    if (file.isEmpty())
        return false;
    QJsonArray pins;
    for (const Item &item : m_items) {
        if (!item.pinned || !isSafeLocalPinPath(item.path))
            continue;
        QJsonObject obj;
        obj.insert("path", item.path);
        obj.insert("kind", item.kind);
        if (item.hasIdentity) {
            obj.insert("device", QString::number(item.device));
            obj.insert("inode", QString::number(item.inode));
        }
        pins.append(obj);
    }
    if (pins.isEmpty()) {
        if (QFile::exists(file))
            return QFile::remove(file);
        return true;
    }
    QJsonObject root;
    root.insert("version", 1);
    root.insert("pins", pins);
    QDir().mkpath(QFileInfo(file).absolutePath());
    QSaveFile out(file);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    out.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
    return out.commit();
}

bool ShelfModel::loadPins() {
    const QString file = pinsFilePath();
    QFile in(file);
    if (file.isEmpty() || !in.exists() || !in.open(QIODevice::ReadOnly))
        return false;
    QJsonParseError err{};
    const QJsonDocument doc = QJsonDocument::fromJson(in.readAll(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return false;
    const QJsonObject root = doc.object();
    if (root.value("version").toInt() != 1 || !root.value("pins").isArray())
        return false;
    int loaded = 0;
    for (const QJsonValue &val : root.value("pins").toArray()) {
        const QJsonObject obj = val.toObject();
        const QString path = QDir::cleanPath(obj.value("path").toString());
        if (!isSafeLocalPinPath(path) || indexOfPath(path) >= 0)
            continue;
        Item item;
        item.path = path;
        item.kind = obj.value("kind").toString(QStringLiteral("file"));
        item.pinned = true;
        bool okDev = false, okIno = false;
        const quint64 dev = obj.value("device").toString().toULongLong(&okDev);
        const quint64 ino = obj.value("inode").toString().toULongLong(&okIno);
        if (okDev && okIno) {
            item.device = dev;
            item.inode = ino;
            item.hasIdentity = true;
        }
        item.status = classifyStatus(item);
        const int at = m_items.size();
        beginInsertRows({}, at, at);
        m_items.append(item);
        endInsertRows();
        ++loaded;
    }
    if (loaded > 0) {
        emit countChanged();
        notifyAll();
        emit changed();
    }
    return loaded > 0;
}

void ShelfModel::notifyAll() {
    if (m_items.isEmpty())
        return;
    emit dataChanged(index(0, 0), index(m_items.size() - 1, 0),
                     {StatusRole, StatusLabelRole, OverlappedRole, PinnedRole, PathRole, NameRole, DisplayPathRole});
}
