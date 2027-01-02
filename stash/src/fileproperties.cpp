#include "fileproperties.h"

#include "operationscenter.h"
#include "previewer.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QImageReader>
#include <QMimeDatabase>
#include <QProcess>
#include <QSet>
#include <QStandardPaths>
#include <QtConcurrent>
#include <algorithm>
#include <cerrno>
#include <cstring>
#include <dirent.h>
#include <grp.h>
#include <pwd.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/xattr.h>
#include <unistd.h>

// GIO headers use `signals` as a struct member, which Qt defines as a keyword.
#undef signals
#include <gio/gio.h>
#define signals Q_SIGNALS

namespace {

QString userNameFor(uid_t uid) {
    if (const struct passwd *pw = ::getpwuid(uid))
        return QString::fromLocal8Bit(pw->pw_name);
    return QString::number(uid);
}

QString groupNameFor(gid_t gid) {
    if (const struct group *gr = ::getgrgid(gid))
        return QString::fromLocal8Bit(gr->gr_name);
    return QString::number(gid);
}

QString formatTime(const QDateTime &dt) {
    return dt.isValid() ? dt.toString(QStringLiteral("yyyy-MM-dd HH:mm:ss")) : QString();
}

QString defaultAppForMime(const QString &mimeName) {
    if (mimeName.isEmpty())
        return {};
    GAppInfo *info = g_app_info_get_default_for_type(mimeName.toUtf8().constData(), FALSE);
    if (!info)
        return {};
    const char *name = g_app_info_get_display_name(info);
    const QString out = name ? QString::fromUtf8(name) : QString();
    g_object_unref(info);
    return out;
}

QVariantList readXattrs(const QString &path) {
    QVariantList list;
    const QByteArray native = QFile::encodeName(path);
    const ssize_t needed = ::llistxattr(native.constData(), nullptr, 0);
    if (needed <= 0)
        return list;
    QByteArray buf(int(needed), '\0');
    const ssize_t got = ::llistxattr(native.constData(), buf.data(), size_t(buf.size()));
    if (got <= 0)
        return list;
    const QList<QByteArray> names = buf.left(int(got)).split('\0');
    int count = 0;
    for (const QByteArray &name : names) {
        if (name.isEmpty() || count >= 32)
            continue;
        QByteArray val;
        const ssize_t vlen = ::lgetxattr(native.constData(), name.constData(), nullptr, 0);
        if (vlen > 0 && vlen <= 1024) {
            val.resize(int(vlen));
            const ssize_t vgot = ::lgetxattr(native.constData(), name.constData(), val.data(), size_t(val.size()));
            if (vgot < 0)
                val.clear();
            else
                val.resize(int(vgot));
        }
        QString display = QString::fromUtf8(val);
        if (display.contains(QChar('\0')) || vlen > 1024)
            display = QObject::tr("<%1 bytes>").arg(vlen);
        list.append(QVariantMap{{QStringLiteral("name"), QString::fromUtf8(name)},
                                {QStringLiteral("value"), display}});
        ++count;
    }
    return list;
}

QString readAclText(const QString &path) {
    const QString exe = QStandardPaths::findExecutable(QStringLiteral("getfacl"));
    if (exe.isEmpty())
        return {};
    QProcess proc;
    proc.start(exe, {QStringLiteral("-p"), QStringLiteral("--"), path});
    if (!proc.waitForFinished(1500) || proc.exitStatus() != QProcess::NormalExit || proc.exitCode() != 0)
        return {};
    return QString::fromUtf8(proc.readAllStandardOutput()).trimmed();
}

struct DevIno {
    dev_t dev = 0;
    ino_t ino = 0;
    bool operator==(const DevIno &o) const { return dev == o.dev && ino == o.ino; }
};

inline size_t qHash(const DevIno &k, size_t seed = 0) noexcept {
    return ::qHash(quint64(k.dev), seed) ^ (::qHash(quint64(k.ino), seed) << 1);
}

void walkTree(const QString &root, dev_t rootDev, bool includeStats, bool applyMode, mode_t newMode,
              QSet<DevIno> &seen, int &entries, int maxEntries,
              qint64 &logical, qint64 &allocated, int &files, int &dirs,
              int &inaccessible, int &skippedSymlinks, int &skippedMounts,
              int &changed, int &failed, QString &firstError,
              const std::atomic<bool> *cancel) {
    if (cancel && cancel->load())
        return;
    struct stat st {};
    const QByteArray native = QFile::encodeName(root);
    if (::lstat(native.constData(), &st) != 0) {
        ++inaccessible;
        if (firstError.isEmpty())
            firstError = QString::fromLocal8Bit(std::strerror(errno));
        return;
    }
    if (S_ISLNK(st.st_mode)) {
        ++skippedSymlinks;
        return;
    }
    if (st.st_dev != rootDev) {
        ++skippedMounts;
        return;
    }
    const DevIno key{st.st_dev, st.st_ino};
    if (seen.contains(key))
        return;
    seen.insert(key);
    if (entries >= maxEntries)
        return;
    ++entries;

    if (S_ISDIR(st.st_mode)) {
        ++dirs;
        if (includeStats)
            allocated += qint64(st.st_blocks) * 512;
        DIR *dp = ::opendir(native.constData());
        if (!dp) {
            ++inaccessible;
            if (firstError.isEmpty())
                firstError = QString::fromLocal8Bit(std::strerror(errno));
        } else {
            QStringList children;
            while (struct dirent *ent = ::readdir(dp)) {
                if (cancel && cancel->load())
                    break;
                if (std::strcmp(ent->d_name, ".") == 0 || std::strcmp(ent->d_name, "..") == 0)
                    continue;
                children.append(root + QLatin1Char('/') + QFile::decodeName(ent->d_name));
            }
            ::closedir(dp);
            for (const QString &child : children) {
                if (cancel && cancel->load() || entries >= maxEntries)
                    break;
                walkTree(child, rootDev, includeStats, applyMode, newMode, seen, entries, maxEntries,
                         logical, allocated, files, dirs, inaccessible, skippedSymlinks, skippedMounts,
                         changed, failed, firstError, cancel);
            }
        }
        if (applyMode) {
            if (::chmod(native.constData(), newMode) == 0)
                ++changed;
            else {
                ++failed;
                if (firstError.isEmpty())
                    firstError = QString::fromLocal8Bit(std::strerror(errno));
            }
        }
    } else {
        ++files;
        if (includeStats) {
            logical += qint64(st.st_size);
            allocated += qint64(st.st_blocks) * 512;
        }
        if (applyMode) {
            if (::chmod(native.constData(), newMode) == 0)
                ++changed;
            else {
                ++failed;
                if (firstError.isEmpty())
                    firstError = QString::fromLocal8Bit(std::strerror(errno));
            }
        }
    }
}

QVariantMap quickMediaInfo(const QString &path, const QString &mimeName) {
    return Previewer::inspectMediaMetadata(path, mimeName);
}

} // namespace

FileProperties::FileProperties(QObject *parent) : QObject(parent) {}

FileProperties::~FileProperties() {
    m_cancel->store(true);
}

QString FileProperties::modeToString(unsigned int mode) {
    auto bit = [&](unsigned int m, char c) { return (mode & m) ? QLatin1Char(c) : QLatin1Char('-'); };
    QString s;
    s.reserve(9);
    s += bit(S_IRUSR, 'r');
    s += bit(S_IWUSR, 'w');
    s += (mode & S_ISUID) ? ((mode & S_IXUSR) ? QLatin1Char('s') : QLatin1Char('S')) : bit(S_IXUSR, 'x');
    s += bit(S_IRGRP, 'r');
    s += bit(S_IWGRP, 'w');
    s += (mode & S_ISGID) ? ((mode & S_IXGRP) ? QLatin1Char('s') : QLatin1Char('S')) : bit(S_IXGRP, 'x');
    s += bit(S_IROTH, 'r');
    s += bit(S_IWOTH, 'w');
    s += (mode & S_ISVTX) ? ((mode & S_IXOTH) ? QLatin1Char('t') : QLatin1Char('T')) : bit(S_IXOTH, 'x');
    return s;
}

QString FileProperties::modeToOctal(unsigned int mode) {
    return QStringLiteral("%1").arg(mode & 07777, 4, 8, QLatin1Char('0'));
}

QVariantMap FileProperties::inspect(const QStringList &paths) const {
    QVariantMap out;
    if (paths.isEmpty()) {
        out.insert(QStringLiteral("count"), 0);
        return out;
    }
    const bool multi = paths.size() > 1;
    out.insert(QStringLiteral("count"), paths.size());
    out.insert(QStringLiteral("multi"), multi);
    out.insert(QStringLiteral("paths"), paths);

    const QString first = QDir::cleanPath(paths.first());
    const QFileInfo fi(first);
    const QByteArray nativeFirst = QFile::encodeName(first);
    struct stat st {};
    const bool haveStat = (::lstat(nativeFirst.constData(), &st) == 0);
    const bool isLink = haveStat && S_ISLNK(st.st_mode);
    const bool isDir = haveStat ? S_ISDIR(st.st_mode) : fi.isDir();

    QMimeDatabase mimeDb;
    const QMimeType mt = mimeDb.mimeTypeForFile(first, QMimeDatabase::MatchContent);
    const QString mimeName = isLink ? QStringLiteral("inode/symlink") : mt.name();
    const QString typeLabel = isLink ? tr("Symbolic Link") : (mt.comment().isEmpty() ? mt.name() : mt.comment());

    out.insert(QStringLiteral("name"), multi ? tr("%1 items selected").arg(paths.size()) : fi.fileName());
    out.insert(QStringLiteral("location"), fi.absolutePath());
    out.insert(QStringLiteral("isDir"), isDir);
    out.insert(QStringLiteral("isSymlink"), isLink);
    out.insert(QStringLiteral("symlinkTarget"), isLink ? fi.symLinkTarget() : QString());
    out.insert(QStringLiteral("isHidden"), fi.isHidden());
    out.insert(QStringLiteral("mimeType"), mimeName);
    out.insert(QStringLiteral("type"), typeLabel);
    out.insert(QStringLiteral("defaultApp"), multi ? QString() : defaultAppForMime(mimeName));
    out.insert(QStringLiteral("logicalSize"), haveStat && !isDir ? qint64(st.st_size) : qint64(0));
    out.insert(QStringLiteral("allocatedSize"), haveStat ? qint64(st.st_blocks) * 512 : qint64(0));
    out.insert(QStringLiteral("created"), formatTime(fi.birthTime()));
    out.insert(QStringLiteral("modified"), formatTime(fi.lastModified()));
    out.insert(QStringLiteral("accessed"), formatTime(fi.lastRead()));

    if (haveStat) {
        const QString owner = userNameFor(st.st_uid);
        const QString group = groupNameFor(st.st_gid);
        out.insert(QStringLiteral("owner"), owner);
        out.insert(QStringLiteral("group"), group);
        out.insert(QStringLiteral("uid"), qint64(st.st_uid));
        out.insert(QStringLiteral("gid"), qint64(st.st_gid));
        out.insert(QStringLiteral("modeOctal"), modeToOctal(st.st_mode));
        out.insert(QStringLiteral("modeString"), modeToString(st.st_mode));
        out.insert(QStringLiteral("effectiveRead"), ::access(nativeFirst.constData(), R_OK) == 0);
        out.insert(QStringLiteral("effectiveWrite"), ::access(nativeFirst.constData(), W_OK) == 0);
        out.insert(QStringLiteral("effectiveExecute"), ::access(nativeFirst.constData(), X_OK) == 0);
        out.insert(QStringLiteral("canEditPermissions"), !isLink && (::geteuid() == 0 || ::geteuid() == st.st_uid));
    } else {
        out.insert(QStringLiteral("owner"), QString());
        out.insert(QStringLiteral("group"), QString());
        out.insert(QStringLiteral("modeOctal"), QString());
        out.insert(QStringLiteral("modeString"), QString());
        out.insert(QStringLiteral("canEditPermissions"), false);
    }

    // Detect mixed metadata across multi-selection (14.3).
    QVariantMap mixed;
    if (multi) {
        bool mixedType = false, mixedOwner = false, mixedGroup = false, mixedMode = false;
        qint64 sumLogical = 0, sumAlloc = 0;
        int fileCount = 0, dirCount = 0;
        for (const QString &p : paths) {
            struct stat s {};
            if (::lstat(QFile::encodeName(p).constData(), &s) != 0)
                continue;
            if (S_ISDIR(s.st_mode))
                ++dirCount;
            else {
                ++fileCount;
                sumLogical += qint64(s.st_size);
            }
            sumAlloc += qint64(s.st_blocks) * 512;
            const QString pm = mimeDb.mimeTypeForFile(p, QMimeDatabase::MatchExtension).name();
            if (pm != mimeName) mixedType = true;
            if (haveStat && s.st_uid != st.st_uid) mixedOwner = true;
            if (haveStat && s.st_gid != st.st_gid) mixedGroup = true;
            if (haveStat && (s.st_mode & 07777) != (st.st_mode & 07777)) mixedMode = true;
        }
        mixed.insert(QStringLiteral("type"), mixedType);
        mixed.insert(QStringLiteral("owner"), mixedOwner);
        mixed.insert(QStringLiteral("group"), mixedGroup);
        mixed.insert(QStringLiteral("mode"), mixedMode);
        out.insert(QStringLiteral("logicalSize"), sumLogical);
        out.insert(QStringLiteral("allocatedSize"), sumAlloc);
        out.insert(QStringLiteral("fileCount"), fileCount);
        out.insert(QStringLiteral("dirCount"), dirCount);
    } else {
        out.insert(QStringLiteral("xattrs"), readXattrs(first));
        out.insert(QStringLiteral("acl"), readAclText(first));
        out.insert(QStringLiteral("media"), quickMediaInfo(first, mimeName));
    }
    out.insert(QStringLiteral("mixed"), mixed);
    return out;
}

QVariantMap FileProperties::scanTotalsSync(const QStringList &paths, const std::atomic<bool> *cancel, int maxEntries) {
    // Deduplicate overlapping directory trees by sorting clean paths and sharing a (dev, ino) set.
    QStringList sorted = paths;
    for (QString &p : sorted)
        p = QDir::cleanPath(p);
    sorted.removeDuplicates();
    std::sort(sorted.begin(), sorted.end(), [](const QString &a, const QString &b) {
        return a.size() < b.size();
    });

    QSet<DevIno> seen;
    int entries = 0, files = 0, dirs = 0, inaccessible = 0, skippedSymlinks = 0, skippedMounts = 0;
    int dummyChanged = 0, dummyFailed = 0;
    qint64 logical = 0, allocated = 0;
    QString firstError;

    for (const QString &p : sorted) {
        if (cancel && cancel->load())
            break;
        struct stat st {};
        if (::lstat(QFile::encodeName(p).constData(), &st) != 0) {
            ++inaccessible;
            continue;
        }
        walkTree(p, st.st_dev, true, false, 0, seen, entries, maxEntries,
                 logical, allocated, files, dirs, inaccessible, skippedSymlinks, skippedMounts,
                 dummyChanged, dummyFailed, firstError, cancel);
    }
    const bool cancelled = cancel && cancel->load();
    const bool hitLimit = entries >= maxEntries;
    return {
        {QStringLiteral("logicalSize"), logical},
        {QStringLiteral("allocatedSize"), allocated},
        {QStringLiteral("fileCount"), files},
        {QStringLiteral("dirCount"), dirs},
        {QStringLiteral("inaccessibleCount"), inaccessible},
        {QStringLiteral("skippedSymlinks"), skippedSymlinks},
        {QStringLiteral("skippedMountBoundaries"), skippedMounts},
        {QStringLiteral("cancelled"), cancelled},
        {QStringLiteral("partial"), cancelled || hitLimit || inaccessible > 0},
        {QStringLiteral("hitLimit"), hitLimit},
    };
}

void FileProperties::startSizeScan(const QStringList &paths) {
    cancelSizeScan();
    m_cancel = std::make_shared<std::atomic<bool>>(false);
    m_scanning = true;
    emit scanChanged();
    auto cancel = m_cancel;
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, cancel] {
        watcher->deleteLater();
        if (cancel != m_cancel)
            return;
        m_scanning = false;
        m_scanResult = watcher->result();
        emit scanChanged();
    });
    watcher->setFuture(QtConcurrent::run([paths, cancel] {
        return scanTotalsSync(paths, cancel.get());
    }));
}

void FileProperties::cancelSizeScan() {
    if (m_scanning) {
        m_cancel->store(true);
        m_scanning = false;
        emit scanChanged();
    }
}

QVariantMap FileProperties::previewChmodScope(const QString &path, bool recursive, int maxEntries) const {
    const QString clean = QDir::cleanPath(path);
    struct stat st {};
    if (::lstat(QFile::encodeName(clean).constData(), &st) != 0)
        return {{QStringLiteral("error"), QString::fromLocal8Bit(std::strerror(errno))}};
    if (S_ISLNK(st.st_mode))
        return {{QStringLiteral("error"), tr("Refusing to change permissions on a symbolic link.")}};
    if (!recursive || !S_ISDIR(st.st_mode)) {
        return {
            {QStringLiteral("files"), S_ISDIR(st.st_mode) ? 0 : 1},
            {QStringLiteral("dirs"), S_ISDIR(st.st_mode) ? 1 : 0},
            {QStringLiteral("skippedSymlinks"), 0},
            {QStringLiteral("skippedMountBoundaries"), 0},
            {QStringLiteral("inaccessible"), 0},
        };
    }
    QSet<DevIno> seen;
    int entries = 0, files = 0, dirs = 0, inaccessible = 0, skippedSymlinks = 0, skippedMounts = 0;
    int dummyChanged = 0, dummyFailed = 0;
    qint64 dummyL = 0, dummyA = 0;
    QString firstError;
    walkTree(clean, st.st_dev, false, false, 0, seen, entries, maxEntries,
             dummyL, dummyA, files, dirs, inaccessible, skippedSymlinks, skippedMounts,
             dummyChanged, dummyFailed, firstError, nullptr);
    return {
        {QStringLiteral("files"), files},
        {QStringLiteral("dirs"), dirs},
        {QStringLiteral("skippedSymlinks"), skippedSymlinks},
        {QStringLiteral("skippedMountBoundaries"), skippedMounts},
        {QStringLiteral("inaccessible"), inaccessible},
        {QStringLiteral("hitLimit"), entries >= maxEntries},
    };
}

QVariantMap FileProperties::applyPermissions(const QString &path, const QString &modeOctal, bool recursive) const {
    const QString trimmed = modeOctal.trimmed();
    bool ok = false;
    const uint modeVal = trimmed.toUInt(&ok, 8);
    if (!ok || trimmed.isEmpty() || trimmed.size() > 4 || modeVal > 07777)
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), tr("Enter a valid octal mode (for example 0644 or 0755).")}};

    const QString clean = QDir::cleanPath(path);
    const QByteArray native = QFile::encodeName(clean);
    struct stat st {};
    if (::lstat(native.constData(), &st) != 0)
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), QString::fromLocal8Bit(std::strerror(errno))}};
    if (S_ISLNK(st.st_mode))
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), tr("Refusing to change permissions on a symbolic link.")}};

    if (!recursive || !S_ISDIR(st.st_mode)) {
        if (::chmod(native.constData(), mode_t(modeVal)) != 0)
            return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), QString::fromLocal8Bit(std::strerror(errno))}};
        return {{QStringLiteral("ok"), true}, {QStringLiteral("changed"), 1}, {QStringLiteral("failed"), 0}};
    }

    QSet<DevIno> seen;
    int entries = 0, files = 0, dirs = 0, inaccessible = 0, skippedSymlinks = 0, skippedMounts = 0;
    int changed = 0, failed = 0;
    qint64 dummyL = 0, dummyA = 0;
    QString firstError;
    walkTree(clean, st.st_dev, false, true, mode_t(modeVal), seen, entries, 200000,
             dummyL, dummyA, files, dirs, inaccessible, skippedSymlinks, skippedMounts,
             changed, failed, firstError, nullptr);
    return {
        {QStringLiteral("ok"), failed == 0 && inaccessible == 0},
        {QStringLiteral("changed"), changed},
        {QStringLiteral("failed"), failed},
        {QStringLiteral("skippedSymlinks"), skippedSymlinks},
        {QStringLiteral("skippedMountBoundaries"), skippedMounts},
        {QStringLiteral("error"), firstError},
    };
}

QVariantMap FileProperties::setOwnership(const QString &path, const QString &owner, const QString &group) const {
    const QString clean = QDir::cleanPath(path);
    const QByteArray native = QFile::encodeName(clean);
    uid_t uid = uid_t(-1);
    gid_t gid = gid_t(-1);
    if (!owner.trimmed().isEmpty()) {
        if (const struct passwd *pw = ::getpwnam(owner.trimmed().toLocal8Bit().constData()))
            uid = pw->pw_uid;
        else
            return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), tr("Unknown user: %1").arg(owner)}};
    }
    if (!group.trimmed().isEmpty()) {
        if (const struct group *gr = ::getgrnam(group.trimmed().toLocal8Bit().constData()))
            gid = gr->gr_gid;
        else
            return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), tr("Unknown group: %1").arg(group)}};
    }
    if (uid == uid_t(-1) && gid == gid_t(-1))
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), tr("Specify an owner or group.")}};
    if (::lchown(native.constData(), uid, gid) != 0)
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), QString::fromLocal8Bit(std::strerror(errno))}};
    return {{QStringLiteral("ok"), true}};
}

QVariantMap FileProperties::setUserXattr(const QString &path, const QString &name, const QString &value) const {
    const QString attr = name.trimmed();
    if (!attr.startsWith(QLatin1String("user.")) || attr.size() <= 5 || attr.contains(QChar::Null))
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), tr("Only user.* extended attributes can be edited.")}};
    const QByteArray native = QFile::encodeName(QDir::cleanPath(path));
    const QByteArray nBytes = attr.toUtf8();
    const QByteArray vBytes = value.toUtf8();
    if (::lsetxattr(native.constData(), nBytes.constData(), vBytes.constData(), size_t(vBytes.size()), 0) != 0)
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), QString::fromLocal8Bit(std::strerror(errno))}};
    return {{QStringLiteral("ok"), true}};
}

QVariantMap FileProperties::removeUserXattr(const QString &path, const QString &name) const {
    const QString attr = name.trimmed();
    if (!attr.startsWith(QLatin1String("user.")) || attr.size() <= 5)
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), tr("Only user.* extended attributes can be removed.")}};
    const QByteArray native = QFile::encodeName(QDir::cleanPath(path));
    if (::lremovexattr(native.constData(), attr.toUtf8().constData()) != 0)
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), QString::fromLocal8Bit(std::strerror(errno))}};
    return {{QStringLiteral("ok"), true}};
}

QString FileProperties::computeChecksum(const QString &path, const QString &algorithm) const {
    return OperationsCenter::computeChecksum(path, algorithm);
}
