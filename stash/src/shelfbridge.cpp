#include "shelfbridge.h"

#include "backend.h"
#include "shelfmodel.h"
#include "windows.h"

#include <QDBusConnection>
#include <QDir>
#include <QFileInfo>
#include <QUrl>

ShelfBridge::ShelfBridge(Windows *windows) : QDBusAbstractAdaptor(windows), m_windows(windows) {
    if (ShelfModel *s = m_windows->shelf()) {
        connect(s, &ShelfModel::changed, this, [this] {
            emit Changed(count(), pinnedCount());
        });
    }
}

bool ShelfBridge::registerOn(Windows *windows) {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return false;
    auto *adaptor = new ShelfBridge(windows);
    const QString path = QStringLiteral("/org/reynard/stash/Shelf");
    if (bus.registerObject(path, windows))
        return true;
    delete adaptor;
    return false;
}

int ShelfBridge::count() const {
    return m_windows->shelf() ? m_windows->shelf()->count() : 0;
}

int ShelfBridge::pinnedCount() const {
    return m_windows->shelf() ? m_windows->shelf()->pinnedCount() : 0;
}

QStringList ShelfBridge::paths() const {
    QStringList out;
    ShelfModel *s = m_windows->shelf();
    if (!s)
        return out;
    const int n = s->rowCount();
    out.reserve(n);
    for (int i = 0; i < n; ++i)
        out.append(s->data(s->index(i), ShelfModel::PathRole).toString());
    return out;
}

void ShelfBridge::AddPaths(const QStringList &paths) {
    if (m_windows->shelf() && !paths.isEmpty())
        m_windows->shelf()->add(paths);
}

void ShelfBridge::ClearUnpinned() {
    if (m_windows->shelf())
        m_windows->shelf()->clearUnpinned();
}

void ShelfBridge::OpenShelf() {
    if (m_windows->shelf())
        m_windows->shelf()->setOpen(true);
}

void ShelfBridge::RevealInStash(const QString &uri) {
    QString local = uri;
    if (uri.startsWith(QLatin1String("file://")))
        local = QUrl(uri).toLocalFile();
    local = QDir::cleanPath(local);
    if (local.isEmpty() || !QFileInfo::exists(local))
        return;
    const QFileInfo fi(local);
    if (fi.isDir())
        m_windows->open(local);
    else
        m_windows->open(fi.absolutePath(), fi.fileName());
}
