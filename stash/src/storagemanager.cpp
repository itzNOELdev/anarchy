#include "storagemanager.h"

#include "disks.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QtConcurrent>
#include <algorithm>
#include <cstring>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>

#undef signals
#include <gio/gio.h>
#define signals Q_SIGNALS

namespace {

QVariantList collectExternalGioDevices() {
    QVariantList out;
    GVolumeMonitor *mon = g_volume_monitor_get();
    if (!mon)
        return out;
    GList *vols = g_volume_monitor_get_volumes(mon);
    for (GList *l = vols; l != nullptr; l = l->next) {
        GVolume *vol = G_VOLUME(l->data);
        char *name = g_volume_get_name(vol);
        GFile *rootFile = g_volume_get_activation_root(vol);
        char *uri = rootFile ? g_file_get_uri(rootFile) : nullptr;
        const QString uriStr = uri ? QString::fromUtf8(uri) : QString();
        QString kind;
        QString hint;
        if (uriStr.startsWith(QLatin1String("mtp://"))) {
            kind = QStringLiteral("mtp");
            hint = QObject::tr("Unlock the phone and choose File Transfer (MTP) if empty.");
        } else if (uriStr.startsWith(QLatin1String("afc://"))) {
            kind = QStringLiteral("iphone");
            hint = QObject::tr("Unlock the iPhone and tap Trust This Computer if inaccessible.");
        } else if (uriStr.startsWith(QLatin1String("gphoto2://"))) {
            kind = QStringLiteral("camera");
            hint = QObject::tr("Camera access requires gvfs-gphoto2; reconnect if unresponsive.");
        } else {
            if (name) g_free(name);
            if (uri) g_free(uri);
            if (rootFile) g_object_unref(rootFile);
            continue;
        }
        GMount *mount = g_volume_get_mount(vol);
        out.append(QVariantMap{
            {QStringLiteral("name"), name ? QString::fromUtf8(name) : kind.toUpper()},
            {QStringLiteral("kind"), kind},
            {QStringLiteral("uri"), uriStr},
            {QStringLiteral("mounted"), mount != nullptr},
            {QStringLiteral("canMount"), g_volume_can_mount(vol) != FALSE},
            {QStringLiteral("canEject"), g_volume_can_eject(vol) != FALSE},
            {QStringLiteral("hint"), hint},
        });
        if (mount) g_object_unref(mount);
        if (name) g_free(name);
        if (uri) g_free(uri);
        if (rootFile) g_object_unref(rootFile);
    }
    g_list_free_full(vols, g_object_unref);
    g_object_unref(mon);
    return out;
}

struct UsageKey {
    dev_t dev = 0;
    ino_t ino = 0;
    bool operator==(const UsageKey &o) const { return dev == o.dev && ino == o.ino; }
};

inline size_t qHash(const UsageKey &k, size_t seed = 0) noexcept {
    return ::qHash(quint64(k.dev), seed) ^ (::qHash(quint64(k.ino), seed) << 1);
}

qint64 dirSizeSingleMount(const QString &path, dev_t rootDev, QSet<UsageKey> &seen,
                          int &entries, int maxEntries, int &inaccessible,
                          const std::atomic<bool> *cancel) {
    if (cancel && cancel->load() || entries >= maxEntries)
        return 0;
    struct stat st {};
    const QByteArray native = QFile::encodeName(path);
    if (::lstat(native.constData(), &st) != 0) {
        ++inaccessible;
        return 0;
    }
    if (S_ISLNK(st.st_mode) || st.st_dev != rootDev)
        return 0;
    const UsageKey k{st.st_dev, st.st_ino};
    if (seen.contains(k))
        return 0;
    seen.insert(k);
    ++entries;
    if (!S_ISDIR(st.st_mode))
        return qint64(st.st_size);
    qint64 total = 0;
    DIR *dp = ::opendir(native.constData());
    if (!dp) {
        ++inaccessible;
        return 0;
    }
    QStringList kids;
    while (struct dirent *ent = ::readdir(dp)) {
        if (cancel && cancel->load())
            break;
        if (std::strcmp(ent->d_name, ".") == 0 || std::strcmp(ent->d_name, "..") == 0)
            continue;
        kids.append(path + QLatin1Char('/') + QFile::decodeName(ent->d_name));
    }
    ::closedir(dp);
    for (const QString &kid : kids) {
        if (cancel && cancel->load() || entries >= maxEntries)
            break;
        total += dirSizeSingleMount(kid, rootDev, seen, entries, maxEntries, inaccessible, cancel);
    }
    return total;
}

} // namespace

StorageManager::StorageManager(QObject *parent) : QObject(parent) {
    loadLabels();
}

StorageManager::~StorageManager() {
    m_usageCancel->store(true);
}

QString StorageManager::labelsFilePath() {
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/stash");
    return dir + QStringLiteral("/drive-labels.json");
}

void StorageManager::loadLabels() {
    m_labels.clear();
    QFile f(labelsFilePath());
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject obj = QJsonDocument::fromJson(f.readAll()).object();
    for (auto it = obj.begin(); it != obj.end(); ++it)
        m_labels.insert(it.key(), it.value().toString());
}

void StorageManager::saveLabels() const {
    const QString path = labelsFilePath();
    QDir().mkpath(QFileInfo(path).absolutePath());
    QJsonObject obj;
    for (auto it = m_labels.cbegin(); it != m_labels.cend(); ++it)
        obj.insert(it.key(), it.value());
    QSaveFile f(path);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
        f.commit();
    }
}

QString StorageManager::displayLabel(const QString &key) const {
    return m_labels.value(key);
}

void StorageManager::setDisplayLabel(const QString &key, const QString &label) {
    if (key.isEmpty())
        return;
    const QString trimmed = label.trimmed();
    if (trimmed.isEmpty())
        m_labels.remove(key);
    else
        m_labels.insert(key, trimmed);
    saveLabels();
    refresh();
}

void StorageManager::refresh() {
    const QList<Disk> disks = Disks::instance()->list();
    QVariantList grouped;
    for (const Disk &d : disks) {
        if (d.hintIgnore)
            continue;
        QVariantList parts;
        for (const Disk::Volume &v : d.volumes) {
            if (v.hintIgnore)
                continue;
            const QString mp = v.mounts.isEmpty() ? QString() : v.mounts.first();
            qint64 totalBytes = 0, freeBytes = -1;
            bool readOnly = d.readOnly;
            if (!mp.isEmpty()) {
                QStorageInfo si(mp);
                if (si.isValid()) {
                    totalBytes = si.bytesTotal();
                    freeBytes = si.bytesAvailable();
                    readOnly = si.isReadOnly();
                }
            }
            const bool isEncrypted = (v.type == QLatin1String("crypto_LUKS"));
            const bool isUnlocked = d.unlocked.contains(v.block) || !v.cryptoBacking.isEmpty();
            bool anySystemMount = false;
            for (const QString &m : v.mounts) {
                if (Disks::isSystemMount(m)) {
                    anySystemMount = true;
                    break;
                }
            }
            const bool safeToRelease = !anySystemMount && !d.inUse;
            parts.append(QVariantMap{
                {QStringLiteral("block"), v.block},
                {QStringLiteral("device"), v.device},
                {QStringLiteral("type"), v.type},
                {QStringLiteral("label"), v.label},
                {QStringLiteral("uuid"), v.uuid},
                {QStringLiteral("mountPath"), mp},
                {QStringLiteral("mounted"), !mp.isEmpty()},
                {QStringLiteral("readOnly"), readOnly},
                {QStringLiteral("capacity"), totalBytes},
                {QStringLiteral("freeBytes"), freeBytes},
                {QStringLiteral("usedBytes"), (totalBytes > 0 && freeBytes >= 0) ? (totalBytes - freeBytes) : qint64(-1)},
                {QStringLiteral("canMount"), mp.isEmpty() && !v.type.isEmpty() && !isEncrypted},
                {QStringLiteral("canUnmount"), !mp.isEmpty() && safeToRelease},
                {QStringLiteral("isEncrypted"), isEncrypted},
                {QStringLiteral("isUnlocked"), isUnlocked},
                {QStringLiteral("canUnlock"), isEncrypted && !isUnlocked},
                {QStringLiteral("canLock"), safeToRelease && (!v.cryptoBacking.isEmpty() || (isEncrypted && isUnlocked))},
                {QStringLiteral("cryptoBacking"), v.cryptoBacking},
                {QStringLiteral("localLabel"), m_labels.value(v.uuid.isEmpty() ? v.block : v.uuid)},
            });
        }
        const QString baseName = Disks::name(d);
        const QString customLabel = m_labels.value(d.identity.isEmpty() ? d.block : d.identity);
        grouped.append(QVariantMap{
            {QStringLiteral("id"), d.identity},
            {QStringLiteral("block"), d.block},
            {QStringLiteral("drive"), d.drive},
            {QStringLiteral("device"), d.device},
            {QStringLiteral("name"), customLabel.isEmpty() ? baseName : customLabel},
            {QStringLiteral("hardwareName"), baseName},
            {QStringLiteral("localLabel"), customLabel},
            {QStringLiteral("title"), Disks::title(d)},
            {QStringLiteral("size"), d.size},
            {QStringLiteral("bus"), d.bus},
            {QStringLiteral("removable"), d.removable},
            {QStringLiteral("readOnly"), d.readOnly},
            {QStringLiteral("hintSystem"), d.hintSystem || Disks::holdsSystem(d)},
            {QStringLiteral("canEject"), d.ejectable},
            {QStringLiteral("canPowerOff"), d.canPowerOff},
            {QStringLiteral("canFormat"), Disks::fit(d, 0) == Disks::Fits},
            {QStringLiteral("canWriteImage"), Disks::fit(d, 0) == Disks::Fits},
            {QStringLiteral("partitions"), parts},
        });
    }
    m_drives = grouped;
    m_externalDevices = collectExternalGioDevices();
    emit drivesChanged();
}

QVariantList StorageManager::busyBlockers(const QString &mountPath) const {
    QVariantList blockers;
    const QString clean = QDir::cleanPath(mountPath);
    if (clean.isEmpty() || clean == QLatin1String("/"))
        return blockers;
    const QString prefix = clean.endsWith('/') ? clean : clean + QLatin1Char('/');

    QDir proc(QStringLiteral("/proc"));
    const QStringList pids = proc.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    QSet<QString> seenPids;
    for (const QString &pid : pids) {
        bool isNum = false;
        pid.toInt(&isNum);
        if (!isNum)
            continue;
        QString reason;
        const QString cwd = QFileInfo(QStringLiteral("/proc/%1/cwd").arg(pid)).symLinkTarget();
        if (!cwd.isEmpty() && (cwd == clean || cwd.startsWith(prefix)))
            reason = tr("Working directory");
        if (reason.isEmpty()) {
            QDir fdDir(QStringLiteral("/proc/%1/fd").arg(pid));
            const QStringList fds = fdDir.entryList(QDir::NoDotAndDotDot | QDir::Files | QDir::Dirs | QDir::System);
            for (const QString &fd : fds) {
                const QString target = QFileInfo(fdDir.filePath(fd)).symLinkTarget();
                if (!target.isEmpty() && (target == clean || target.startsWith(prefix))) {
                    reason = tr("Open file: %1").arg(QFileInfo(target).fileName());
                    break;
                }
            }
        }
        if (!reason.isEmpty() && !seenPids.contains(pid)) {
            seenPids.insert(pid);
            QString comm = pid;
            QFile cf(QStringLiteral("/proc/%1/comm").arg(pid));
            if (cf.open(QIODevice::ReadOnly))
                comm = QString::fromUtf8(cf.readAll()).trimmed();
            blockers.append(QVariantMap{
                {QStringLiteral("pid"), pid.toInt()},
                {QStringLiteral("name"), comm},
                {QStringLiteral("reason"), reason},
            });
            if (blockers.size() >= 30)
                break;
        }
    }
    return blockers;
}

void StorageManager::setNotice(const QString &text) {
    m_lastError.clear();
    m_lastNotice = text;
    emit messageChanged();
}

void StorageManager::setError(const QString &text) {
    m_lastNotice.clear();
    m_lastError = text;
    emit messageChanged();
}

void StorageManager::runAction(std::function<QString()> work, const QString &okNotice) {
    m_busy = true;
    emit busyChanged();
    auto *watcher = new QFutureWatcher<QString>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, okNotice] {
        watcher->deleteLater();
        m_busy = false;
        emit busyChanged();
        const QString err = watcher->result();
        if (err.isEmpty())
            setNotice(okNotice);
        else
            setError(err);
        refresh();
    });
    watcher->setFuture(QtConcurrent::run(std::move(work)));
}

void StorageManager::mountVolume(const QString &fsPath) {
    runAction([fsPath] { return Disks::instance()->mount(fsPath); }, tr("Volume mounted."));
}

void StorageManager::unmountVolume(const QString &fsPath) {
    runAction([fsPath] { return Disks::instance()->unmount(fsPath); }, tr("Volume unmounted."));
}

void StorageManager::ejectDrive(const QString &diskId) {
    runAction([diskId] {
        const auto d = Disks::instance()->diskWithId(diskId);
        if (!d)
            return tr("The drive is no longer connected.");
        return Disks::instance()->eject(*d);
    }, tr("Drive ejected safely."));
}

void StorageManager::powerOffDrive(const QString &driveObjectPath) {
    runAction([driveObjectPath] {
        QDBusMessage msg = QDBusMessage::createMethodCall(
            QStringLiteral("org.freedesktop.UDisks2"), driveObjectPath,
            QStringLiteral("org.freedesktop.UDisks2.Drive"), QStringLiteral("PowerOff"));
        msg.setArguments({QVariantMap()});
        msg.setInteractiveAuthorizationAllowed(true);
        const QDBusMessage reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 30000);
        return reply.type() == QDBusMessage::ErrorMessage ? reply.errorMessage() : QString();
    }, tr("Drive powered off safely."));
}

void StorageManager::lockVolume(const QString &encryptedPath) {
    runAction([encryptedPath] { return Disks::instance()->lock(encryptedPath); }, tr("Volume locked."));
}

void StorageManager::unlockVolume(const QString &encryptedPath, const QString &passphrase) {
    // Copy to mutable UTF-8 buffer and wipe immediately after UDisks2 call; never persisted.
    QByteArray secret = passphrase.toUtf8();
    runAction([encryptedPath, secret = std::move(secret)]() mutable {
        QDBusMessage msg = QDBusMessage::createMethodCall(
            QStringLiteral("org.freedesktop.UDisks2"), encryptedPath,
            QStringLiteral("org.freedesktop.UDisks2.Encrypted"), QStringLiteral("Unlock"));
        msg.setArguments({QString::fromUtf8(secret), QVariantMap()});
        msg.setInteractiveAuthorizationAllowed(true);
        const QDBusMessage reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 30000);
        secret.fill('\0');
        secret.clear();
        return reply.type() == QDBusMessage::ErrorMessage ? reply.errorMessage() : QString();
    }, tr("Encrypted volume unlocked."));
}

void StorageManager::mountIso(const QString &isoPath) {
    runAction([isoPath] {
        const QString exe = QStandardPaths::findExecutable(QStringLiteral("udisksctl"));
        if (exe.isEmpty())
            return tr("ISO mounting requires udisksctl (udisks2).");
        if (!QFileInfo(isoPath).isFile())
            return tr("Image file does not exist.");
        QProcess proc;
        proc.start(exe, {QStringLiteral("loop-setup"), QStringLiteral("-r"), QStringLiteral("-f"), isoPath});
        if (!proc.waitForFinished(15000))
            return tr("Timed out setting up loop device for image.");
        if (proc.exitStatus() != QProcess::NormalExit || proc.exitCode() != 0)
            return QString::fromUtf8(proc.readAllStandardError()).trimmed();
        return QString();
    }, tr("Disk image attached read-only."));
}

QVariantMap StorageManager::diskUsageSync(const QString &rootPath, const std::atomic<bool> *cancel, int maxEntries) {
    const QString clean = QDir::cleanPath(rootPath);
    struct stat st {};
    if (::lstat(QFile::encodeName(clean).constData(), &st) != 0 || !S_ISDIR(st.st_mode))
        return {{QStringLiteral("error"), tr("Folder is not accessible.")}, {QStringLiteral("items"), QVariantList{}}};
    QSet<UsageKey> seen;
    int entries = 0, inaccessible = 0;
    QDir dir(clean);
    const QStringList names = dir.entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden);
    QVariantList items;
    qint64 grandTotal = 0;
    for (const QString &name : names) {
        if (cancel && cancel->load() || entries >= maxEntries)
            break;
        const QString full = clean + QLatin1Char('/') + name;
        const qint64 bytes = dirSizeSingleMount(full, st.st_dev, seen, entries, maxEntries, inaccessible, cancel);
        grandTotal += bytes;
        items.append(QVariantMap{
            {QStringLiteral("name"), name},
            {QStringLiteral("path"), full},
            {QStringLiteral("bytes"), bytes},
            {QStringLiteral("isDir"), QFileInfo(full).isDir()},
        });
    }
    std::sort(items.begin(), items.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(QStringLiteral("bytes")).toLongLong() > b.toMap().value(QStringLiteral("bytes")).toLongLong();
    });
    for (int i = 0; i < items.size(); ++i) {
        QVariantMap m = items[i].toMap();
        const qint64 b = m.value(QStringLiteral("bytes")).toLongLong();
        m.insert(QStringLiteral("share"), grandTotal > 0 ? double(b) / double(grandTotal) : 0.0);
        items[i] = m;
    }
    const bool cancelled = cancel && cancel->load();
    const bool hitLimit = entries >= maxEntries;
    return {
        {QStringLiteral("root"), clean},
        {QStringLiteral("totalBytes"), grandTotal},
        {QStringLiteral("items"), items},
        {QStringLiteral("inaccessibleCount"), inaccessible},
        {QStringLiteral("cancelled"), cancelled},
        {QStringLiteral("partial"), cancelled || hitLimit || inaccessible > 0},
    };
}

void StorageManager::startDiskUsage(const QString &rootPath) {
    cancelDiskUsage();
    m_usageCancel = std::make_shared<std::atomic<bool>>(false);
    m_scanningUsage = true;
    emit usageChanged();
    auto cancel = m_usageCancel;
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, cancel] {
        watcher->deleteLater();
        if (cancel != m_usageCancel)
            return;
        m_scanningUsage = false;
        m_usageResult = watcher->result();
        emit usageChanged();
    });
    watcher->setFuture(QtConcurrent::run([rootPath, cancel] {
        return diskUsageSync(rootPath, cancel.get());
    }));
}

void StorageManager::cancelDiskUsage() {
    if (m_scanningUsage) {
        m_usageCancel->store(true);
        m_scanningUsage = false;
        emit usageChanged();
    }
}
