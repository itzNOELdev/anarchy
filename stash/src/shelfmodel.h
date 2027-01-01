#pragma once

#include <QAbstractListModel>
#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>

// Shared ordered collection of file references across normal Stash windows
// (Phase 8). Holds references only — adding, removing or clearing leaves
// originals and the file clipboard untouched. Symlinks are tracked as their
// own entries via lstat(), and directories are never expanded for display.
class ShelfModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(int pinnedCount READ pinnedCount NOTIFY changed)
    Q_PROPERTY(int invalidCount READ invalidCount NOTIFY changed)
    Q_PROPERTY(int overlapCount READ overlapCount NOTIFY changed)
    Q_PROPERTY(bool open READ open WRITE setOpen NOTIFY openChanged)

public:
    enum Role {
        PathRole = Qt::UserRole + 1,
        NameRole,
        DisplayPathRole,
        KindRole,
        PinnedRole,
        StatusRole,
        StatusLabelRole,
        OverlappedRole,
    };

    struct Item {
        QString path;
        QString kind; // "file", "folder", "symlink"
        quint64 device = 0;
        quint64 inode = 0;
        bool hasIdentity = false;
        bool pinned = false;
        QString status = QStringLiteral("ok"); // "ok", "missing", "replaced", "trashed", "disconnected"
    };

    explicit ShelfModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const { return m_items.size(); }
    int pinnedCount() const;
    int invalidCount() const;
    int overlapCount() const;
    bool open() const { return m_open; }
    void setOpen(bool open);

    // Adds local paths idempotently without touching the clipboard.
    // Returns the number of newly added references.
    Q_INVOKABLE int add(const QStringList &paths);
    Q_INVOKABLE int addUrls(const QList<QUrl> &urls);
    Q_INVOKABLE bool contains(const QString &path) const;
    Q_INVOKABLE bool remove(const QString &path);
    Q_INVOKABLE int removeMany(const QStringList &paths);
    Q_INVOKABLE void clearUnpinned();
    Q_INVOKABLE void clearAll();
    Q_INVOKABLE bool setPinned(const QString &path, bool pinned);
    Q_INVOKABLE bool togglePin(const QString &path);
    Q_INVOKABLE bool move(int fromIndex, int toIndex);
    Q_INVOKABLE bool step(const QString &path, int delta);
    Q_INVOKABLE bool relocate(const QString &oldPath, const QString &newPath);

    Q_INVOKABLE QStringList allPaths() const;
    Q_INVOKABLE QStringList effectivePaths(const QStringList &subset = {}) const;
    Q_INVOKABLE int overlappingCount(const QStringList &subset = {}) const;
    Q_INVOKABLE void revalidate();
    Q_INVOKABLE QVariantMap resolveForAction(const QStringList &subset = {});
    // Removes entries confirmed moved (keeping any failures).
    Q_INVOKABLE void removeMoved(const QStringList &movedPaths);

    // Ordinary references expire when the last normal window closes; pinned
    // safe local references persist atomically.
    void expireUnpinned();
    static void setPinsFile(const QString &file);
    static QString pinsFilePath();
    bool savePins() const;
    bool loadPins();

signals:
    void countChanged();
    void changed();
    void openChanged();

private:
    static bool inspect(const QString &path, QString *kind, quint64 *device, quint64 *inode, bool *hasIdentity);
    static bool isSafeLocalPinPath(const QString &path);
    static bool isDisconnectablePath(const QString &path);
    static QString classifyStatus(const Item &item);
    static QString statusLabel(const QString &status);
    static QString displayPathFor(const QString &path);
    int indexOfPath(const QString &path) const;
    bool isOverlappedAt(int index) const;
    void notifyAll();

    QList<Item> m_items;
    bool m_open = false;
    static inline QString s_pinsFile;
};
