#pragma once

#include <QAbstractListModel>
#include <QList>
#include <QObject>
#include <QString>
#include <QUrl>

class Backend;
class FileOps;

// One pane's ordered list of browser pages (tabs). The model owns the
// pane's Backend instances and points them at the pane's shared FileOps so
// closing a tab never abandons a running file operation or conflict prompt.
class TabModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(int activeIndex READ activeIndex NOTIFY activeChanged)
    Q_PROPERTY(quint64 activePageId READ activePageId NOTIFY activeChanged)
    Q_PROPERTY(bool hasPinned READ hasPinned NOTIFY changed)
    Q_PROPERTY(bool showStrip READ showStrip NOTIFY changed)

public:
    enum Role {
        PageIdRole = Qt::UserRole + 1,
        TitleRole,
        DisplayTitleRole,
        FullPathRole,
        DisplayPathRole,
        IconRole,
        PinnedRole,
        ActiveRole,
        LoadingRole,
        ViewModeRole,
        ZoomRole,
        MissingRole,
        PendingRole,
    };

    struct Page {
        Backend *backend = nullptr;
        bool pinned = false;
        QString viewMode;
        qreal zoom = 0.0;
        QString lockedAncestor;
        // Pending lazy-restore state (7.5): path to load only when activated.
        QString pendingPath;
        bool missing = false;
        QString missingPath;
        // Optional peek restoration when dragging files across a tab (7.2.7).
    };

    explicit TabModel(FileOps *fileOps, QObject *parent = nullptr);
    ~TabModel() override;

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    FileOps *fileOps() const { return m_fileOps; }
    void setFileOps(FileOps *fileOps);

    int count() const { return m_pages.size(); }
    int activeIndex() const;
    quint64 activePageId() const { return m_activePageId; }
    bool hasPinned() const;
    bool showStrip() const { return m_pages.size() > 1 || hasPinned(); }

    Backend *activeBackend() const;
    Backend *backendAt(int index) const;
    Backend *backendFor(quint64 pageId) const;
    int indexOfPage(quint64 pageId) const;
    int indexOfBackend(const Backend *backend) const;
    int pinnedCount() const;

    // Adds `backend` at `index` (-1 appends to its group). Takes QObject
    // ownership unless moved later with takePage().
    quint64 addPage(Backend *backend, int index = -1, bool activate = true, bool pinned = false,
                    const QString &viewMode = {}, qreal zoom = 0.0);
    // Removes a page without deleting its Backend (for moving to another pane/window).
    Page takePage(quint64 pageId, int *closedIndex = nullptr);
    // Removes a page and schedules its Backend for deletion.
    bool removePage(quint64 pageId);
    // Replaces the order of pages with `page` inserted at `index` (clamped to group).
    bool movePage(quint64 pageId, int toIndex);
    bool stepPage(quint64 pageId, int delta);
    bool setPinned(quint64 pageId, bool pinned);
    bool isPinned(quint64 pageId) const;

    void setViewState(quint64 pageId, const QString &viewMode, qreal zoom);
    QString viewMode(quint64 pageId) const;
    qreal zoom(quint64 pageId) const;
    Q_INVOKABLE void setLockedAncestor(quint64 pageId, const QString &path);
    Q_INVOKABLE QString lockedAncestor(quint64 pageId) const;
    void setPendingPath(quint64 pageId, const QString &path);
    QString pendingPath(quint64 pageId) const;
    void setMissing(quint64 pageId, bool missing, const QString &missingPath = {});
    Q_INVOKABLE bool isMissing(quint64 pageId) const;
    Q_INVOKABLE QString missingPath(quint64 pageId) const;

    Q_INVOKABLE bool activate(quint64 pageId);
    Q_INVOKABLE bool activateIndex(int index);
    Q_INVOKABLE bool cycle(int step);
    Q_INVOKABLE QVariantMap get(int index) const;
    Q_INVOKABLE QVariantList snapshot() const;
    Q_INVOKABLE QList<quint64> closableOthers(quint64 keepPageId) const;

signals:
    void countChanged();
    void activeChanged();
    void changed();
    void pageAboutToChange(quint64 oldPageId, quint64 newPageId);
    void pageAdded(quint64 pageId, int index);
    void pageRemoved(quint64 pageId, int index);
    void pageMoved(quint64 pageId, int fromIndex, int toIndex);

private:
    void connectBackend(Backend *backend);
    void notifyPage(int index);
    void notifyAllTitles();
    QString displayTitleFor(int index) const;
    QString fullPathFor(int index) const;
    QString displayPathFor(int index) const;
    QString iconFor(int index) const;
    int clampToGroup(bool pinned, int desired) const;

    FileOps *m_fileOps = nullptr;
    QList<Page> m_pages;
    quint64 m_activePageId = 0;
};
