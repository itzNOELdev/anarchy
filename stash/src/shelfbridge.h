#pragma once

#include <QDBusAbstractAdaptor>
#include <QObject>
#include <QStringList>

class Windows;

// Optional event-driven session D-Bus interface for shell / launcher / capture
// Shelf integration (Phase 17.1-17.2). Stash owns the single collection; the
// shell consumes Changed signals with zero polling or duplicate databases.
class ShelfBridge : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.reynard.stash.Shelf")
    Q_PROPERTY(int Count READ count)
    Q_PROPERTY(int PinnedCount READ pinnedCount)
    Q_PROPERTY(QStringList Paths READ paths)

public:
    explicit ShelfBridge(Windows *windows);
    static bool registerOn(Windows *windows);

    int count() const;
    int pinnedCount() const;
    QStringList paths() const;

public slots:
    void AddPaths(const QStringList &paths);
    void ClearUnpinned();
    void OpenShelf();
    void RevealInStash(const QString &uri);

signals:
    void Changed(int count, int pinnedCount);

private:
    Windows *m_windows;
};
