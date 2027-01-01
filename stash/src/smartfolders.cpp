#include "smartfolders.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>

SmartFolderStore::SmartFolderStore(QObject *parent) : QAbstractListModel(parent) {
    if (!load())
        ensurePresets();
}

void SmartFolderStore::ensurePresets() {
    if (!m_folders.isEmpty())
        return;
    const QString home = QDir::homePath();
    m_folders = {
        {QStringLiteral("preset-downloads"), tr("Recently Downloaded"), QStringLiteral("modified:this-week"), {home + "/Downloads"}, QStringLiteral("modified"), false},
        {QStringLiteral("preset-screenshots"), tr("Screenshots"), QStringLiteral("screenshot type:image"), {home + "/Pictures"}, QStringLiteral("modified"), false},
        {QStringLiteral("preset-untagged-photos"), tr("Untagged Photos"), QStringLiteral("type:image is:untagged"), {home + "/Pictures"}, QStringLiteral("modified"), false},
        {QStringLiteral("preset-large"), tr("Large Files"), QStringLiteral("size:>100MB"), {home}, QStringLiteral("size"), false},
        {QStringLiteral("preset-recent"), tr("Recently Changed"), QStringLiteral("modified:today"), {home}, QStringLiteral("modified"), false},
    };
}

int SmartFolderStore::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : m_folders.size();
}

QVariant SmartFolderStore::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_folders.size())
        return {};
    const SmartFolder &f = m_folders.at(index.row());
    switch (role) {
    case IdRole: return f.id;
    case NameRole: return f.name;
    case QueryRole: return f.query;
    case RootsRole: return f.roots;
    case SortRole: return f.sort;
    case PinnedRole: return f.pinned;
    }
    return {};
}

QHash<int, QByteArray> SmartFolderStore::roleNames() const {
    return {
        {IdRole, "id"},
        {NameRole, "name"},
        {QueryRole, "query"},
        {RootsRole, "roots"},
        {SortRole, "sort"},
        {PinnedRole, "pinned"},
    };
}

int SmartFolderStore::indexOfId(const QString &id) const {
    for (int i = 0; i < m_folders.size(); ++i)
        if (m_folders.at(i).id == id)
            return i;
    return -1;
}

QString SmartFolderStore::create(const QString &name, const QString &query,
                                 const QStringList &roots, const QString &sort) {
    const QString clean = name.trimmed();
    if (clean.isEmpty() || query.trimmed().isEmpty())
        return {};
    const QString id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    const int at = m_folders.size();
    beginInsertRows({}, at, at);
    m_folders.append({id, clean, query.trimmed(), roots.isEmpty() ? QStringList{QDir::homePath()} : roots, sort, false});
    endInsertRows();
    save();
    emit changed();
    return id;
}

bool SmartFolderStore::update(const QString &id, const QString &name, const QString &query,
                              const QStringList &roots, const QString &sort) {
    const int idx = indexOfId(id);
    if (idx < 0 || name.trimmed().isEmpty() || query.trimmed().isEmpty())
        return false;
    SmartFolder &f = m_folders[idx];
    f.name = name.trimmed();
    f.query = query.trimmed();
    if (!roots.isEmpty())
        f.roots = roots;
    if (!sort.isEmpty())
        f.sort = sort;
    const QModelIndex mi = index(idx, 0);
    emit dataChanged(mi, mi);
    save();
    emit changed();
    return true;
}

QString SmartFolderStore::duplicate(const QString &id) {
    const int idx = indexOfId(id);
    if (idx < 0)
        return {};
    const SmartFolder &src = m_folders.at(idx);
    return create(tr("%1 (copy)").arg(src.name), src.query, src.roots, src.sort);
}

bool SmartFolderStore::remove(const QString &id) {
    const int idx = indexOfId(id);
    if (idx < 0)
        return false;
    beginRemoveRows({}, idx, idx);
    m_folders.removeAt(idx);
    endRemoveRows();
    save();
    emit changed();
    return true;
}

bool SmartFolderStore::setPinned(const QString &id, bool pinned) {
    const int idx = indexOfId(id);
    if (idx < 0 || m_folders.at(idx).pinned == pinned)
        return false;
    m_folders[idx].pinned = pinned;
    const QModelIndex mi = index(idx, 0);
    emit dataChanged(mi, mi, {PinnedRole});
    save();
    emit changed();
    return true;
}

QVariantMap SmartFolderStore::get(const QString &id) const {
    const int idx = indexOfId(id);
    if (idx < 0)
        return {};
    const SmartFolder &f = m_folders.at(idx);
    return {{"id", f.id}, {"name", f.name}, {"query", f.query}, {"roots", f.roots}, {"sort", f.sort}, {"pinned", f.pinned}};
}

QVariantList SmartFolderStore::all() const {
    QVariantList out;
    for (const SmartFolder &f : m_folders)
        out.append(QVariantMap{{"id", f.id}, {"name", f.name}, {"query", f.query}, {"roots", f.roots}, {"sort", f.sort}, {"pinned", f.pinned}});
    return out;
}

void SmartFolderStore::setStoreFile(const QString &file) { s_file = file; }

QString SmartFolderStore::storeFilePath() {
    if (!s_file.isEmpty())
        return s_file;
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return base.isEmpty() ? QString() : QDir(base).filePath(QStringLiteral("stash/smart-folders.json"));
}

bool SmartFolderStore::save() const {
    const QString file = storeFilePath();
    if (file.isEmpty())
        return false;
    QJsonArray arr;
    for (const SmartFolder &f : m_folders) {
        QJsonArray roots;
        for (const QString &r : f.roots)
            roots.append(r);
        arr.append(QJsonObject{{"id", f.id}, {"name", f.name}, {"query", f.query}, {"roots", roots}, {"sort", f.sort}, {"pinned", f.pinned}});
    }
    QJsonObject root{{"version", 1}, {"folders", arr}};
    QDir().mkpath(QFileInfo(file).absolutePath());
    QSaveFile out(file);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    out.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
    return out.commit();
}

bool SmartFolderStore::load() {
    const QString file = storeFilePath();
    QFile in(file);
    if (file.isEmpty() || !in.exists() || !in.open(QIODevice::ReadOnly))
        return false;
    const QJsonDocument doc = QJsonDocument::fromJson(in.readAll());
    if (!doc.isObject() || doc.object().value("version").toInt() != 1)
        return false;
    m_folders.clear();
    for (const QJsonValue &v : doc.object().value("folders").toArray()) {
        const QJsonObject o = v.toObject();
        QStringList roots;
        for (const QJsonValue &r : o.value("roots").toArray())
            roots.append(r.toString());
        if (!o.value("id").toString().isEmpty() && !o.value("name").toString().isEmpty())
            m_folders.append({o.value("id").toString(), o.value("name").toString(),
                              o.value("query").toString(), roots,
                              o.value("sort").toString(QStringLiteral("modified")),
                              o.value("pinned").toBool(false)});
    }
    ensurePresets();
    return true;
}
