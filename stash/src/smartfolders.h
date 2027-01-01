#pragma once

#include <QAbstractListModel>
#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// Saved smart folders storing name, query, roots and sort — never duplicate
// file lists (Phase 10.8). Removing a smart folder only removes its rule.
class SmartFolderStore : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY changed)

public:
    struct SmartFolder {
        QString id;
        QString name;
        QString query;
        QStringList roots;
        QString sort = QStringLiteral("modified");
        bool pinned = false;
    };

    enum Role {
        IdRole = Qt::UserRole + 1,
        NameRole,
        QueryRole,
        RootsRole,
        SortRole,
        PinnedRole,
    };

    explicit SmartFolderStore(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const { return m_folders.size(); }

    Q_INVOKABLE QString create(const QString &name, const QString &query,
                               const QStringList &roots = {}, const QString &sort = QStringLiteral("modified"));
    Q_INVOKABLE bool update(const QString &id, const QString &name, const QString &query,
                            const QStringList &roots, const QString &sort);
    Q_INVOKABLE QString duplicate(const QString &id);
    Q_INVOKABLE bool remove(const QString &id);
    Q_INVOKABLE bool setPinned(const QString &id, bool pinned);
    Q_INVOKABLE QVariantMap get(const QString &id) const;
    Q_INVOKABLE QVariantList all() const;

    static void setStoreFile(const QString &file);
    static QString storeFilePath();
    bool save() const;
    bool load();

signals:
    void changed();

private:
    void ensurePresets();
    int indexOfId(const QString &id) const;

    QList<SmartFolder> m_folders;
    static inline QString s_file;
};
