#pragma once

#include <QAbstractListModel>
#include <QHash>
#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// Local user tags keyed by stable tag ID and file identity (device + inode)
// with atomic JSON persistence and optional portable user.xdg.tags xattr
// writes (Phase 10.6–10.7). Replaced files at an old path never inherit stale tags.
class TagStore : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList tags READ allTags NOTIFY tagsChanged)
    Q_PROPERTY(bool writeXattr READ writeXattr WRITE setWriteXattr NOTIFY tagsChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY tagsChanged)
    Q_PROPERTY(int revision READ revision NOTIFY tagsChanged)

public:
    struct TagDef {
        QString id;
        QString name;
        QString color; // Theme token name: red, orange, yellow, green, cyan, blue, magenta
    };
    struct FileEntry {
        QString path;
        quint64 device = 0;
        quint64 inode = 0;
        bool hasIdentity = false;
        QStringList tagIds;
    };

    explicit TagStore(QObject *parent = nullptr);

    QVariantList allTags() const;
    bool writeXattr() const { return m_writeXattr; }
    void setWriteXattr(bool on);
    bool canUndo() const { return m_hasUndo; }
    int revision() const { return m_revision; }
    Q_INVOKABLE bool undoLast();

    // Tag definitions (7 editable theme-aware starter colors).
    Q_INVOKABLE QString createTag(const QString &name, const QString &color = QStringLiteral("blue"));
    Q_INVOKABLE bool renameTag(const QString &tagId, const QString &newName);
    Q_INVOKABLE bool recolorTag(const QString &tagId, const QString &color);
    Q_INVOKABLE bool deleteTag(const QString &tagId);
    Q_INVOKABLE bool mergeTags(const QString &sourceTagId, const QString &targetTagId);
    Q_INVOKABLE QString tagIdByName(const QString &name) const;

    // Assignments keyed by dev/ino identity + path fallback with validation.
    Q_INVOKABLE bool assign(const QStringList &paths, const QString &tagId);
    Q_INVOKABLE bool unassign(const QStringList &paths, const QString &tagId);
    Q_INVOKABLE bool toggle(const QStringList &paths, const QString &tagId);
    Q_INVOKABLE QVariantList tagsFor(const QString &path) const;
    Q_INVOKABLE QStringList tagNamesFor(const QString &path) const;
    Q_INVOKABLE QStringList pathsWithTag(const QString &tagId) const;
    Q_INVOKABLE void relocate(const QString &fromPath, const QString &toPath);

    static void setTagsFile(const QString &file);
    static QString tagsFilePath();
    bool save() const;
    bool load();

signals:
    void tagsChanged();

private:
    void ensureStarters();
    static bool statIdentity(const QString &path, quint64 *dev, quint64 *ino);
    int findEntry(const QString &path, bool validateIdentity) const;
    const TagDef *findTag(const QString &id) const;
    void syncXattr(const QString &path, const QStringList &tagIds) const;
    void pushUndo();
    void bump();

    QList<TagDef> m_tags;
    QList<FileEntry> m_entries;
    QList<TagDef> m_undoTags;
    QList<FileEntry> m_undoEntries;
    bool m_hasUndo = false;
    bool m_writeXattr = false;
    int m_revision = 0;
    static inline QString s_tagsFile;
};
