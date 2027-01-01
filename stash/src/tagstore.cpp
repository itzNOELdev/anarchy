#include "tagstore.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>
#include <sys/stat.h>
#include <sys/xattr.h>

TagStore::TagStore(QObject *parent) : QObject(parent) {
    if (!load())
        ensureStarters();
}

void TagStore::ensureStarters() {
    if (!m_tags.isEmpty())
        return;
    const QList<QPair<QString, QString>> starters{
        {tr("Red"), QStringLiteral("red")},
        {tr("Orange"), QStringLiteral("orange")},
        {tr("Yellow"), QStringLiteral("yellow")},
        {tr("Green"), QStringLiteral("green")},
        {tr("Cyan"), QStringLiteral("cyan")},
        {tr("Blue"), QStringLiteral("blue")},
        {tr("Purple"), QStringLiteral("magenta")},
    };
    for (const auto &p : starters)
        m_tags.append({QStringLiteral("tag-") + p.second, p.first, p.second});
}

const TagStore::TagDef *TagStore::findTag(const QString &id) const {
    for (const TagDef &t : m_tags)
        if (t.id == id)
            return &t;
    return nullptr;
}

QVariantList TagStore::allTags() const {
    QVariantList out;
    for (const TagDef &t : m_tags)
        out.append(QVariantMap{{"id", t.id}, {"name", t.name}, {"color", t.color}});
    return out;
}

void TagStore::setWriteXattr(bool on) {
    if (m_writeXattr == on)
        return;
    m_writeXattr = on;
    bump();
}

void TagStore::pushUndo() {
    m_undoTags = m_tags;
    m_undoEntries = m_entries;
    m_hasUndo = true;
}

bool TagStore::undoLast() {
    if (!m_hasUndo)
        return false;
    m_tags = m_undoTags;
    m_entries = m_undoEntries;
    m_hasUndo = false;
    bump();
    return true;
}

QString TagStore::createTag(const QString &name, const QString &color) {
    const QString clean = name.trimmed();
    if (clean.isEmpty())
        return {};
    if (!tagIdByName(clean).isEmpty())
        return {};
    pushUndo();
    const QString id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    m_tags.append({id, clean, color.isEmpty() ? QStringLiteral("blue") : color});
    bump();
    return id;
}

bool TagStore::renameTag(const QString &tagId, const QString &newName) {
    const QString clean = newName.trimmed();
    if (clean.isEmpty())
        return false;
    for (TagDef &t : m_tags) {
        if (t.id == tagId) {
            if (t.name == clean)
                return false;
            pushUndo();
            t.name = clean;
            bump();
            return true;
        }
    }
    return false;
}

bool TagStore::recolorTag(const QString &tagId, const QString &color) {
    for (TagDef &t : m_tags) {
        if (t.id == tagId) {
            pushUndo();
            t.color = color;
            bump();
            return true;
        }
    }
    return false;
}

bool TagStore::deleteTag(const QString &tagId) {
    bool found = false;
    for (const TagDef &t : m_tags)
        if (t.id == tagId)
            found = true;
    if (!found)
        return false;
    pushUndo();
    m_tags.removeIf([&](const TagDef &t) { return t.id == tagId; });
    for (FileEntry &e : m_entries)
        e.tagIds.removeAll(tagId);
    m_entries.removeIf([](const FileEntry &e) { return e.tagIds.isEmpty(); });
    bump();
    return true;
}

bool TagStore::mergeTags(const QString &sourceTagId, const QString &targetTagId) {
    if (sourceTagId == targetTagId || !findTag(sourceTagId) || !findTag(targetTagId))
        return false;
    pushUndo();
    for (FileEntry &e : m_entries) {
        if (e.tagIds.contains(sourceTagId)) {
            e.tagIds.removeAll(sourceTagId);
            if (!e.tagIds.contains(targetTagId))
                e.tagIds.append(targetTagId);
        }
    }
    m_tags.removeIf([&](const TagDef &t) { return t.id == sourceTagId; });
    bump();
    return true;
}

QString TagStore::tagIdByName(const QString &name) const {
    const QString lower = name.trimmed().toLower();
    for (const TagDef &t : m_tags)
        if (t.name.toLower() == lower)
            return t.id;
    return {};
}

bool TagStore::statIdentity(const QString &path, quint64 *dev, quint64 *ino) {
    struct stat st{};
    if (::lstat(QFile::encodeName(path).constData(), &st) != 0)
        return false;
    if (dev) *dev = quint64(st.st_dev);
    if (ino) *ino = quint64(st.st_ino);
    return true;
}

int TagStore::findEntry(const QString &path, bool validateIdentity) const {
    const QString clean = QDir::cleanPath(path);
    quint64 dev = 0, ino = 0;
    const bool hasStat = statIdentity(clean, &dev, &ino);
    if (hasStat) {
        for (int i = 0; i < m_entries.size(); ++i) {
            const FileEntry &e = m_entries.at(i);
            if (e.hasIdentity && e.device == dev && e.inode == ino)
                return i;
        }
    }
    for (int i = 0; i < m_entries.size(); ++i) {
        const FileEntry &e = m_entries.at(i);
        if (e.path != clean)
            continue;
        // Replaced file at the same path must not inherit stale tags (10.7)!
        if (validateIdentity && hasStat && e.hasIdentity && (e.device != dev || e.inode != ino))
            return -1;
        return i;
    }
    return -1;
}

bool TagStore::assign(const QStringList &paths, const QString &tagId) {
    if (!findTag(tagId))
        return false;
    const QList<TagDef> prevTags = m_tags;
    const QList<FileEntry> prevEntries = m_entries;
    bool changed = false;
    for (const QString &raw : paths) {
        const QString clean = QDir::cleanPath(raw);
        if (!clean.startsWith('/'))
            continue;
        quint64 dev = 0, ino = 0;
        const bool hasId = statIdentity(clean, &dev, &ino);
        const int idx = findEntry(clean, true);
        if (idx >= 0) {
            if (!m_entries[idx].tagIds.contains(tagId)) {
                m_entries[idx].tagIds.append(tagId);
                m_entries[idx].path = clean;
                if (hasId) {
                    m_entries[idx].device = dev;
                    m_entries[idx].inode = ino;
                    m_entries[idx].hasIdentity = true;
                }
                syncXattr(clean, m_entries[idx].tagIds);
                changed = true;
            }
        } else {
            FileEntry e{clean, dev, ino, hasId, {tagId}};
            m_entries.append(e);
            syncXattr(clean, e.tagIds);
            changed = true;
        }
    }
    if (changed) {
        m_undoTags = prevTags;
        m_undoEntries = prevEntries;
        m_hasUndo = true;
        bump();
    }
    return changed;
}

bool TagStore::unassign(const QStringList &paths, const QString &tagId) {
    const QList<TagDef> prevTags = m_tags;
    const QList<FileEntry> prevEntries = m_entries;
    bool changed = false;
    for (const QString &raw : paths) {
        const int idx = findEntry(raw, true);
        if (idx >= 0 && m_entries[idx].tagIds.removeAll(tagId) > 0) {
            syncXattr(raw, m_entries[idx].tagIds);
            if (m_entries[idx].tagIds.isEmpty())
                m_entries.removeAt(idx);
            changed = true;
        }
    }
    if (changed) {
        m_undoTags = prevTags;
        m_undoEntries = prevEntries;
        m_hasUndo = true;
        bump();
    }
    return changed;
}

bool TagStore::toggle(const QStringList &paths, const QString &tagId) {
    if (paths.isEmpty() || !findTag(tagId))
        return false;
    bool allHave = true;
    for (const QString &p : paths) {
        const int idx = findEntry(p, true);
        if (idx < 0 || !m_entries.at(idx).tagIds.contains(tagId)) {
            allHave = false;
            break;
        }
    }
    return allHave ? unassign(paths, tagId) : assign(paths, tagId);
}

QVariantList TagStore::tagsFor(const QString &path) const {
    QVariantList out;
    const int idx = findEntry(path, true);
    if (idx < 0)
        return out;
    for (const QString &id : m_entries.at(idx).tagIds) {
        if (const TagDef *t = findTag(id))
            out.append(QVariantMap{{"id", t->id}, {"name", t->name}, {"color", t->color}});
    }
    return out;
}

QStringList TagStore::tagNamesFor(const QString &path) const {
    QStringList out;
    const int idx = findEntry(path, true);
    if (idx < 0)
        return out;
    for (const QString &id : m_entries.at(idx).tagIds)
        if (const TagDef *t = findTag(id))
            out.append(t->name);
    return out;
}

QStringList TagStore::pathsWithTag(const QString &tagId) const {
    QStringList out;
    for (const FileEntry &e : m_entries) {
        if (!e.tagIds.contains(tagId))
            continue;
        quint64 dev = 0, ino = 0;
        if (e.hasIdentity && statIdentity(e.path, &dev, &ino) && (dev != e.device || ino != e.inode))
            continue; // Replaced file must not appear under stale tag.
        out.append(e.path);
    }
    return out;
}

void TagStore::relocate(const QString &fromPath, const QString &toPath) {
    const QString cleanFrom = QDir::cleanPath(fromPath);
    const QString cleanTo = QDir::cleanPath(toPath);
    bool changed = false;
    for (FileEntry &e : m_entries) {
        if (e.path == cleanFrom) {
            e.path = cleanTo;
            statIdentity(cleanTo, &e.device, &e.inode);
            changed = true;
        }
    }
    if (changed)
        bump();
}

void TagStore::syncXattr(const QString &path, const QStringList &tagIds) const {
    if (!m_writeXattr)
        return;
    QStringList names;
    for (const QString &id : tagIds)
        if (const TagDef *t = findTag(id))
            names.append(t->name);
    const QByteArray encodedPath = QFile::encodeName(path);
    if (names.isEmpty()) {
        ::removexattr(encodedPath.constData(), "user.xdg.tags");
    } else {
        const QByteArray value = names.join(',').toUtf8();
        ::setxattr(encodedPath.constData(), "user.xdg.tags", value.constData(), size_t(value.size()), 0);
    }
}

void TagStore::bump() {
    ++m_revision;
    save();
    emit tagsChanged();
}

void TagStore::setTagsFile(const QString &file) { s_tagsFile = file; }

QString TagStore::tagsFilePath() {
    if (!s_tagsFile.isEmpty())
        return s_tagsFile;
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return base.isEmpty() ? QString() : QDir(base).filePath(QStringLiteral("stash/tags.json"));
}

bool TagStore::save() const {
    const QString file = tagsFilePath();
    if (file.isEmpty())
        return false;
    QJsonArray tagsArr;
    for (const TagDef &t : m_tags)
        tagsArr.append(QJsonObject{{"id", t.id}, {"name", t.name}, {"color", t.color}});
    QJsonArray entriesArr;
    for (const FileEntry &e : m_entries) {
        QJsonArray ids;
        for (const QString &id : e.tagIds)
            ids.append(id);
        QJsonObject obj{{"path", e.path}, {"tagIds", ids}};
        if (e.hasIdentity) {
            obj.insert("device", QString::number(e.device));
            obj.insert("inode", QString::number(e.inode));
        }
        entriesArr.append(obj);
    }
    QJsonObject root{{"version", 1}, {"writeXattr", m_writeXattr}, {"tags", tagsArr}, {"entries", entriesArr}};
    QDir().mkpath(QFileInfo(file).absolutePath());
    QSaveFile out(file);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    out.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
    return out.commit();
}

bool TagStore::load() {
    const QString file = tagsFilePath();
    QFile in(file);
    if (file.isEmpty() || !in.exists() || !in.open(QIODevice::ReadOnly))
        return false;
    const QJsonDocument doc = QJsonDocument::fromJson(in.readAll());
    if (!doc.isObject() || doc.object().value("version").toInt() != 1)
        return false;
    const QJsonObject root = doc.object();
    m_writeXattr = root.value("writeXattr").toBool(false);
    m_tags.clear();
    for (const QJsonValue &v : root.value("tags").toArray()) {
        const QJsonObject o = v.toObject();
        const QString id = o.value("id").toString();
        const QString name = o.value("name").toString();
        if (!id.isEmpty() && !name.isEmpty())
            m_tags.append({id, name, o.value("color").toString(QStringLiteral("blue"))});
    }
    m_entries.clear();
    for (const QJsonValue &v : root.value("entries").toArray()) {
        const QJsonObject o = v.toObject();
        FileEntry e;
        e.path = QDir::cleanPath(o.value("path").toString());
        bool okD = false, okI = false;
        const quint64 d = o.value("device").toString().toULongLong(&okD);
        const quint64 i = o.value("inode").toString().toULongLong(&okI);
        if (okD && okI) {
            e.device = d;
            e.inode = i;
            e.hasIdentity = true;
        }
        for (const QJsonValue &tid : o.value("tagIds").toArray())
            e.tagIds.append(tid.toString());
        if (!e.path.isEmpty() && !e.tagIds.isEmpty())
            m_entries.append(e);
    }
    ensureStarters();
    return true;
}
