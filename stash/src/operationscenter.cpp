#include "operationscenter.h"
#include "fileops.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QHash>
#include <QMutex>
#include <QMutexLocker>
#include <QUuid>
#include <QtConcurrent>
#include <algorithm>
#include <sys/stat.h>
#include <unistd.h>

static QMutex &dupMutex() {
    static QMutex m;
    return m;
}

OperationsCenter::OperationsCenter(QObject *parent) : QObject(parent) {}

OperationsCenter::~OperationsCenter() {
    m_dupCancel->store(true);
}

int OperationsCenter::indexOfJob(const QString &id) const {
    for (int i = 0; i < m_jobs.size(); ++i)
        if (m_jobs.at(i).id == id)
            return i;
    return -1;
}

QVariantList OperationsCenter::jobs() const {
    QVariantList out;
    for (const auto &j : m_jobs) {
        out.append(QVariantMap{
            {QStringLiteral("id"), j.id},
            {QStringLiteral("kind"), j.kind},
            {QStringLiteral("label"), j.label},
            {QStringLiteral("destination"), j.destination},
            {QStringLiteral("state"), j.state},
            {QStringLiteral("progress"), j.progress},
            {QStringLiteral("done"), j.done},
            {QStringLiteral("total"), j.total},
            {QStringLiteral("bytes"), j.bytes},
            {QStringLiteral("totalBytes"), j.totalBytes},
            {QStringLiteral("rateBps"), j.rateBps},
            {QStringLiteral("etaSeconds"), j.etaSeconds},
            {QStringLiteral("error"), j.error},
            {QStringLiteral("sourcePaths"), j.sourcePaths},
            {QStringLiteral("verificationFailures"), j.verificationFailures},
            {QStringLiteral("startedMs"), j.startedMs},
            {QStringLiteral("finishedMs"), j.finishedMs},
        });
    }
    return out;
}

int OperationsCenter::activeCount() const {
    int n = 0;
    for (const auto &j : m_jobs)
        if (j.state == QLatin1String("running") || j.state == QLatin1String("preparing") || j.state == QLatin1String("queued"))
            ++n;
    return n;
}

int OperationsCenter::attentionCount() const {
    int n = 0;
    for (const auto &j : m_jobs)
        if (j.state == QLatin1String("attention"))
            ++n;
    return n;
}

int OperationsCenter::failedCount() const {
    int n = 0;
    for (const auto &j : m_jobs)
        if (j.state == QLatin1String("failed") || j.state == QLatin1String("partial"))
            ++n;
    return n;
}

QString OperationsCenter::recordJob(const QString &kind, const QString &label,
                                    const QString &destination, const QString &state) {
    JobRecord j;
    j.id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    j.kind = kind;
    j.label = label;
    j.destination = destination;
    j.state = state;
    j.startedMs = QDateTime::currentMSecsSinceEpoch();
    m_jobs.prepend(j);
    if (m_jobs.size() > 100)
        m_jobs.removeLast();
    if (!destination.isEmpty() && destination.startsWith('/'))
        rememberDestination(destination);
    emit jobsChanged();
    return j.id;
}

void OperationsCenter::updateJob(const QString &id, const QString &state,
                                 qreal progress, qint64 done, qint64 total,
                                 qint64 bytes, qint64 totalBytes, const QString &error) {
    const int idx = indexOfJob(id);
    if (idx < 0)
        return;
    JobRecord &j = m_jobs[idx];
    if (!state.isEmpty()) j.state = state;
    if (progress >= -1.0) j.progress = progress;
    if (done >= 0) j.done = done;
    if (total >= 0) j.total = total;
    if (bytes >= 0) j.bytes = bytes;
    if (totalBytes >= 0) j.totalBytes = totalBytes;
    if (!error.isEmpty()) j.error = error;

    const qint64 elapsedMs = QDateTime::currentMSecsSinceEpoch() - j.startedMs;
    if (elapsedMs > 250 && j.bytes > 0) {
        const qreal inst = qreal(j.bytes) * 1000.0 / qreal(elapsedMs);
        j.rateBps = j.rateBps > 0 ? (j.rateBps * 0.7 + inst * 0.3) : inst;
        if (j.totalBytes > j.bytes && j.rateBps > 1.0)
            j.etaSeconds = qint64((j.totalBytes - j.bytes) / j.rateBps);
        else
            j.etaSeconds = -1;
    }
    emit jobsChanged();
    if (elapsedMs > 2500 && j.state == QLatin1String("running"))
        emit jobProgressNotice(j.id, j.label, j.progress);
}

void OperationsCenter::finishJob(const QString &id, const QString &state, const QString &error) {
    const int idx = indexOfJob(id);
    if (idx < 0)
        return;
    JobRecord &j = m_jobs[idx];
    j.state = state;
    j.finishedMs = QDateTime::currentMSecsSinceEpoch();
    if (state == QLatin1String("completed"))
        j.progress = 1.0;
    j.etaSeconds = -1;
    if (!error.isEmpty())
        j.error = error;
    emit jobsChanged();
    if (state == QLatin1String("failed") || state == QLatin1String("partial"))
        emit jobFailed(j.id, j.label, j.error);
    else if (state == QLatin1String("completed") || state == QLatin1String("cancelled"))
        emit jobRetired(j.id);
}

bool OperationsCenter::dismissJob(const QString &id) {
    const int idx = indexOfJob(id);
    if (idx < 0)
        return false;
    m_jobs.removeAt(idx);
    emit jobRetired(id);
    emit jobsChanged();
    return true;
}

void OperationsCenter::setJobSources(const QString &id, const QStringList &sourcePaths) {
    const int idx = indexOfJob(id);
    if (idx < 0)
        return;
    m_jobs[idx].sourcePaths = sourcePaths;
    emit jobsChanged();
}

void OperationsCenter::addVerificationFailure(const QString &id, const QString &path, const QString &reason) {
    const int idx = indexOfJob(id);
    if (idx < 0)
        return;
    m_jobs[idx].verificationFailures.append(QVariantMap{
        {QStringLiteral("path"), path},
        {QStringLiteral("reason"), reason},
    });
    emit jobsChanged();
}

bool OperationsCenter::retryJob(const QString &id) {
    const int idx = indexOfJob(id);
    if (idx < 0)
        return false;
    JobRecord &j = m_jobs[idx];
    if (j.state != QLatin1String("failed") && j.state != QLatin1String("partial"))
        return false;
    // Replay only source items whose destination is missing or failed verification (13.3).
    QStringList remaining;
    if (!j.verificationFailures.isEmpty()) {
        for (const QVariant &v : j.verificationFailures)
            remaining.append(v.toMap().value(QStringLiteral("path")).toString());
    } else if (!j.sourcePaths.isEmpty()) {
        for (const QString &src : j.sourcePaths) {
            if (!j.destination.isEmpty()) {
                const QString dst = QDir(j.destination).filePath(QFileInfo(src).fileName());
                if (QFileInfo::exists(dst))
                    continue; // Already committed; skip duplicate work.
            }
            remaining.append(src);
        }
    }
    j.state = QStringLiteral("queued");
    j.error.clear();
    j.verificationFailures.clear();
    j.progress = -1.0;
    j.finishedMs = 0;
    emit jobRetired(j.id);
    emit jobsChanged();
    emit retryRequested(j.id, j.kind, j.destination);
    if (!remaining.isEmpty())
        emit retryReplay(j.id, j.kind, remaining, j.destination);
    return true;
}

void OperationsCenter::clearCompleted() {
    const qsizetype before = m_jobs.size();
    m_jobs.removeIf([](const JobRecord &j) {
        return j.state == QLatin1String("completed") || j.state == QLatin1String("cancelled");
    });
    if (m_jobs.size() != before)
        emit jobsChanged();
}

QString OperationsCenter::errorDetails(const QString &id) const {
    const int idx = indexOfJob(id);
    if (idx < 0)
        return {};
    const JobRecord &j = m_jobs.at(idx);
    return QStringLiteral("%1 (%2)\nState: %3\nDestination: %4\nError: %5")
        .arg(j.label, j.kind, j.state, j.destination, j.error.isEmpty() ? QStringLiteral("None") : j.error);
}

void OperationsCenter::rememberDestination(const QString &folder) {
    const QString clean = QDir::cleanPath(folder);
    if (clean.isEmpty() || !clean.startsWith('/'))
        return;
    m_recentDests.removeAll(clean);
    m_recentDests.prepend(clean);
    while (m_recentDests.size() > 10)
        m_recentDests.removeLast();
    emit recentDestinationsChanged();
}

QString OperationsCenter::createHardLink(const QString &targetPath, const QString &destFolder) {
    const QFileInfo src(targetPath);
    if (!src.exists())
        return tr("Source item does not exist.");
    if (src.isDir())
        return tr("Hard links cannot point to folders.");
    const QFileInfo destDir(destFolder);
    if (!destDir.isDir())
        return tr("Destination folder does not exist.");
    struct stat sst{}, dst{};
    if (::lstat(QFile::encodeName(targetPath).constData(), &sst) != 0
        || ::stat(QFile::encodeName(destFolder).constData(), &dst) != 0)
        return tr("Could not inspect source or destination.");
    if (sst.st_dev != dst.st_dev)
        return tr("Hard links must stay on the same drive. Use a symbolic link instead.");
    const QString outPath = destDir.absoluteFilePath() + QLatin1Char('/') + FileOps::freeName(destFolder, src.fileName());
    if (::link(QFile::encodeName(targetPath).constData(), QFile::encodeName(outPath).constData()) != 0)
        return tr("Could not create hard link (check permissions or filesystem support).");
    return {};
}

QString OperationsCenter::createSymlink(const QString &targetPath, const QString &destFolder) {
    const QFileInfo src(targetPath);
    if (!src.exists() && !src.isSymLink())
        return tr("Source item does not exist.");
    const QFileInfo destDir(destFolder);
    if (!destDir.isDir())
        return tr("Destination folder does not exist.");
    const QString outPath = destDir.absoluteFilePath() + QLatin1Char('/') + FileOps::freeName(destFolder, src.fileName() + QStringLiteral(" (link)"));
    if (::symlink(QFile::encodeName(targetPath).constData(), QFile::encodeName(outPath).constData()) != 0)
        return tr("Could not create symbolic link.");
    return {};
}

QVariantMap OperationsCenter::copyDirectoryStructure(const QString &sourceDir, const QString &destParent) {
    const QFileInfo src(sourceDir);
    if (!src.isDir())
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), tr("Source is not a folder.")}};
    if (!QFileInfo(destParent).isDir())
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), tr("Destination is not a folder.")}};
    const QString rootName = FileOps::freeName(destParent, src.fileName());
    const QString targetRoot = QDir(destParent).filePath(rootName);
    if (!QDir().mkpath(targetRoot))
        return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), tr("Could not create target folder.")}};
    int created = 1;
    const QString cleanSrc = QDir::cleanPath(src.absoluteFilePath());
    QDirIterator it(cleanSrc, QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        const QString sub = it.next();
        const QString rel = QDir(cleanSrc).relativeFilePath(sub);
        if (QDir().mkpath(QDir(targetRoot).filePath(rel)))
            ++created;
    }
    return {{QStringLiteral("ok"), true}, {QStringLiteral("path"), targetRoot}, {QStringLiteral("foldersCreated"), created}};
}

QString OperationsCenter::computeChecksum(const QString &path, const QString &algorithm,
                                          const std::atomic<bool> *cancel) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    QCryptographicHash::Algorithm algo = QCryptographicHash::Sha256;
    const QString lower = algorithm.toLower();
    if (lower == QLatin1String("md5")) algo = QCryptographicHash::Md5;
    else if (lower == QLatin1String("sha512")) algo = QCryptographicHash::Sha512;
    else if (lower == QLatin1String("sha1")) algo = QCryptographicHash::Sha1;
    QCryptographicHash hash(algo);
    char buf[64 * 1024];
    while (!file.atEnd()) {
        if (cancel && cancel->load())
            return {};
        const qint64 n = file.read(buf, sizeof(buf));
        if (n < 0)
            return {};
        if (n > 0)
            hash.addData(QByteArrayView(buf, n));
    }
    return QString::fromLatin1(hash.result().toHex());
}

void OperationsCenter::computeChecksumAsync(const QString &path, const QString &algorithm) {
    const QString jid = recordJob(QStringLiteral("checksum"), tr("Checksum %1").arg(QFileInfo(path).fileName()), path, QStringLiteral("running"));
    auto *watcher = new QFutureWatcher<QString>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, jid, path, algorithm] {
        watcher->deleteLater();
        const QString digest = watcher->result();
        if (digest.isEmpty()) {
            finishJob(jid, QStringLiteral("failed"), tr("Could not read file for checksum."));
        } else {
            m_lastChecksum = digest;
            finishJob(jid, QStringLiteral("completed"));
            emit checksumChanged(path, algorithm, digest);
        }
    });
    watcher->setFuture(QtConcurrent::run([path, algorithm] { return computeChecksum(path, algorithm); }));
}

QVariantMap OperationsCenter::verifyCopy(const QString &sourcePath, const QString &destPath) {
    const QFileInfo s(sourcePath), d(destPath);
    if (!s.isFile() || !d.isFile())
        return {{QStringLiteral("ok"), false}, {QStringLiteral("match"), false}, {QStringLiteral("error"), tr("Both items must be regular files.")}};
    if (s.size() != d.size())
        return {{QStringLiteral("ok"), true}, {QStringLiteral("match"), false}, {QStringLiteral("reason"), tr("File sizes differ.")}};
    const QString hs = computeChecksum(sourcePath, QStringLiteral("sha256"));
    const QString hd = computeChecksum(destPath, QStringLiteral("sha256"));
    const bool match = !hs.isEmpty() && hs == hd;
    return {
        {QStringLiteral("ok"), !hs.isEmpty() && !hd.isEmpty()},
        {QStringLiteral("match"), match},
        {QStringLiteral("sourceHash"), hs},
        {QStringLiteral("destHash"), hd},
        {QStringLiteral("reason"), match ? tr("Verified identical (SHA-256).") : tr("Content checksum mismatch.")},
    };
}

QVariantMap OperationsCenter::compareRecursive(const QString &leftRoot, const QString &rightRoot,
                                               bool verifyContent, int maxEntries,
                                               const std::atomic<bool> *cancel) {
    const QDir lDir(leftRoot), rDir(rightRoot);
    if (!lDir.exists() || !rDir.exists())
        return {{QStringLiteral("error"), tr("Both folders must exist.")}, {QStringLiteral("rows"), QVariantList{}}};
    struct Entry { QString rel; bool isDir; qint64 size; qint64 mtime; QString full; };
    auto scan = [&](const QString &root) {
        QHash<QString, Entry> map;
        const QString clean = QDir::cleanPath(root);
        QDirIterator it(clean, QDir::AllEntries | QDir::NoDotAndDotDot | QDir::NoSymLinks, QDirIterator::Subdirectories);
        int count = 0;
        while (it.hasNext() && count < maxEntries) {
            if (cancel && cancel->load())
                return QHash<QString, Entry>{};
            const QString full = it.next();
            const QFileInfo fi = it.fileInfo();
            const QString rel = QDir(clean).relativeFilePath(full);
            map.insert(rel, {rel, fi.isDir(), fi.isDir() ? 0 : fi.size(), fi.lastModified().toSecsSinceEpoch(), full});
            ++count;
        }
        return map;
    };
    const auto leftMap = scan(leftRoot);
    if (cancel && cancel->load())
        return {{QStringLiteral("cancelled"), true}, {QStringLiteral("rows"), QVariantList{}}};
    const auto rightMap = scan(rightRoot);
    if (cancel && cancel->load())
        return {{QStringLiteral("cancelled"), true}, {QStringLiteral("rows"), QVariantList{}}};
    QSet<QString> allKeys;
    for (auto it = leftMap.cbegin(); it != leftMap.cend(); ++it) allKeys.insert(it.key());
    for (auto it = rightMap.cbegin(); it != rightMap.cend(); ++it) allKeys.insert(it.key());
    QStringList sorted = allKeys.values();
    sorted.sort();

    int leftOnly = 0, rightOnly = 0, changed = 0, equal = 0, uncertain = 0;
    QVariantList rows;
    for (const QString &rel : sorted) {
        if (cancel && cancel->load())
            return {{QStringLiteral("cancelled"), true}, {QStringLiteral("rows"), QVariantList{}}};
        const bool inL = leftMap.contains(rel);
        const bool inR = rightMap.contains(rel);
        QString status, note;
        if (inL && !inR) {
            status = QStringLiteral("left-only");
            ++leftOnly;
        } else if (!inL && inR) {
            status = QStringLiteral("right-only");
            ++rightOnly;
        } else {
            const Entry &l = leftMap.value(rel);
            const Entry &r = rightMap.value(rel);
            if (l.isDir != r.isDir) {
                status = QStringLiteral("changed");
                note = tr("Type differs");
                ++changed;
            } else if (l.isDir) {
                status = QStringLiteral("equal");
                ++equal;
            } else if (l.size != r.size) {
                status = QStringLiteral("changed");
                note = tr("Size differs");
                ++changed;
            } else if (verifyContent) {
                const QString hl = computeChecksum(l.full, QStringLiteral("sha256"), cancel);
                const QString hr = computeChecksum(r.full, QStringLiteral("sha256"), cancel);
                if (!hl.isEmpty() && hl == hr) {
                    status = QStringLiteral("equal");
                    note = tr("SHA-256 match");
                    ++equal;
                } else {
                    status = QStringLiteral("changed");
                    note = tr("Content differs (SHA-256)");
                    ++changed;
                }
            } else if (l.mtime != r.mtime) {
                status = QStringLiteral("uncertain");
                note = tr("Same size, different time");
                ++uncertain;
            } else {
                status = QStringLiteral("equal");
                ++equal;
            }
        }
        rows.append(QVariantMap{{QStringLiteral("name"), rel}, {QStringLiteral("status"), status}, {QStringLiteral("note"), note}});
    }
    return {
        {QStringLiteral("rows"), rows},
        {QStringLiteral("leftOnly"), leftOnly},
        {QStringLiteral("rightOnly"), rightOnly},
        {QStringLiteral("changed"), changed},
        {QStringLiteral("equal"), equal},
        {QStringLiteral("uncertain"), uncertain},
        {QStringLiteral("error"), QString()},
    };
}

void OperationsCenter::startCompareRecursive(const QString &leftRoot, const QString &rightRoot, bool verifyContent) {
    cancelCompare();
    m_cmpCancel = std::make_shared<std::atomic<bool>>(false);
    m_comparing = true;
    emit compareChanged();
    auto cancel = m_cmpCancel;
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, cancel] {
        watcher->deleteLater();
        if (cancel != m_cmpCancel)
            return;
        m_comparing = false;
        const QVariantMap res = watcher->result();
        if (!res.value(QStringLiteral("cancelled")).toBool())
            m_compareResult = res;
        emit compareChanged();
    });
    watcher->setFuture(QtConcurrent::run([leftRoot, rightRoot, verifyContent, cancel] {
        return compareRecursive(leftRoot, rightRoot, verifyContent, 2000, cancel.get());
    }));
}

void OperationsCenter::cancelCompare() {
    if (m_comparing) {
        m_cmpCancel->store(true);
        m_comparing = false;
        emit compareChanged();
    }
}

static QByteArray quickFingerprint(const QString &path, qint64 size) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return {};
    QCryptographicHash h(QCryptographicHash::Sha256);
    constexpr qint64 chunk = 65536;
    h.addData(f.read(chunk));
    if (size > chunk) {
        f.seek(qMax<qint64>(0, size - chunk));
        h.addData(f.read(chunk));
    }
    return h.result();
}

QVariantMap OperationsCenter::findDuplicatesSync(const QStringList &roots,
                                                 const std::atomic<bool> *cancel,
                                                 int maxFiles) {
    struct FileRec { QString path; qint64 size; quint64 dev; quint64 ino; };
    QHash<qint64, QList<FileRec>> bySize;
    int scanned = 0;
    for (const QString &root : roots) {
        QDirIterator it(root, QDir::Files | QDir::NoSymLinks, QDirIterator::Subdirectories);
        while (it.hasNext() && scanned < maxFiles) {
            if (cancel && cancel->load())
                return {{QStringLiteral("cancelled"), true}};
            const QString path = it.next();
            struct stat st{};
            if (::lstat(QFile::encodeName(path).constData(), &st) != 0 || !S_ISREG(st.st_mode))
                continue;
            const qint64 size = qint64(st.st_size);
            if (size <= 0)
                continue;
            bySize[size].append({path, size, quint64(st.st_dev), quint64(st.st_ino)});
            ++scanned;
        }
    }

    QVariantList groups;
    qint64 wasted = 0;
    QSet<QString> confirmed;
    for (auto it = bySize.cbegin(); it != bySize.cend(); ++it) {
        if (it.value().size() < 2)
            continue;
        if (cancel && cancel->load())
            return {{QStringLiteral("cancelled"), true}};
        // Stage 2: 64 KiB head/tail fingerprint.
        QHash<QByteArray, QList<FileRec>> byQuick;
        for (const FileRec &r : it.value()) {
            const QByteArray fp = quickFingerprint(r.path, r.size);
            if (!fp.isEmpty())
                byQuick[fp].append(r);
        }
        // Stage 3: full SHA-256 confirmation.
        for (auto qit = byQuick.cbegin(); qit != byQuick.cend(); ++qit) {
            if (qit.value().size() < 2)
                continue;
            QHash<QString, QList<FileRec>> byFull;
            for (const FileRec &r : qit.value()) {
                const QString full = computeChecksum(r.path, QStringLiteral("sha256"), cancel);
                if (!full.isEmpty())
                    byFull[full].append(r);
            }
            for (auto fit = byFull.cbegin(); fit != byFull.cend(); ++fit) {
                if (fit.value().size() < 2)
                    continue;
                // Count unique (dev, ino) pairs so hard links aren't misreported as wasted copies!
                QSet<QString> uniqueInodes;
                QVariantList items;
                for (const FileRec &r : fit.value()) {
                    const QString inodeKey = QStringLiteral("%1:%2").arg(r.dev).arg(r.ino);
                    const bool isHardLink = uniqueInodes.contains(inodeKey);
                    uniqueInodes.insert(inodeKey);
                    items.append(QVariantMap{
                        {QStringLiteral("path"), r.path},
                        {QStringLiteral("name"), QFileInfo(r.path).fileName()},
                        {QStringLiteral("hardLink"), isHardLink},
                    });
                    confirmed.insert(r.path);
                }
                const int separateCopies = int(uniqueInodes.size());
                if (separateCopies > 1)
                    wasted += it.key() * (separateCopies - 1);
                groups.append(QVariantMap{
                    {QStringLiteral("hash"), fit.key()},
                    {QStringLiteral("size"), it.key()},
                    {QStringLiteral("separateCopies"), separateCopies},
                    {QStringLiteral("items"), items},
                });
            }
        }
    }
    return {
        {QStringLiteral("cancelled"), false},
        {QStringLiteral("scanned"), scanned},
        {QStringLiteral("groups"), groups},
        {QStringLiteral("wastedBytes"), wasted},
        {QStringLiteral("confirmedPaths"), QVariant::fromValue(confirmed.values())},
    };
}

void OperationsCenter::startDuplicateScan(const QStringList &roots) {
    if (m_scanningDups)
        return;
    m_dupCancel = std::make_shared<std::atomic<bool>>(false);
    m_scanningDups = true;
    m_dupStatus = tr("Scanning for duplicate files…");
    m_dupGroups.clear();
    m_dupWasted = 0;
    emit duplicatesChanged();
    const QString jid = recordJob(QStringLiteral("scan"), tr("Find Duplicates"), roots.value(0), QStringLiteral("running"));
    auto cancel = m_dupCancel;
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, jid] {
        watcher->deleteLater();
        m_scanningDups = false;
        const QVariantMap res = watcher->result();
        if (res.value(QStringLiteral("cancelled")).toBool()) {
            m_dupStatus = tr("Scan cancelled.");
            finishJob(jid, QStringLiteral("cancelled"));
        } else {
            m_dupGroups = res.value(QStringLiteral("groups")).toList();
            m_dupWasted = res.value(QStringLiteral("wastedBytes")).toLongLong();
            QSet<QString> confirmed;
            for (const QString &p : res.value(QStringLiteral("confirmedPaths")).toStringList())
                confirmed.insert(p);
            setConfirmedDuplicates(confirmed);
            m_dupStatus = tr("Scanned %1 files · %2 duplicate group(s).")
                .arg(res.value(QStringLiteral("scanned")).toInt())
                .arg(m_dupGroups.size());
            finishJob(jid, QStringLiteral("completed"));
        }
        emit duplicatesChanged();
    });
    watcher->setFuture(QtConcurrent::run([roots, cancel] { return findDuplicatesSync(roots, cancel.get()); }));
}

void OperationsCenter::cancelDuplicateScan() {
    if (m_scanningDups)
        m_dupCancel->store(true);
}

void OperationsCenter::clearDuplicates() {
    m_dupGroups.clear();
    m_dupWasted = 0;
    m_dupStatus.clear();
    setConfirmedDuplicates({});
    emit duplicatesChanged();
}

bool OperationsCenter::isConfirmedDuplicate(const QString &path) {
    QMutexLocker lk(&dupMutex());
    return s_confirmedDuplicates.contains(QDir::cleanPath(path));
}

void OperationsCenter::setConfirmedDuplicates(const QSet<QString> &paths) {
    QMutexLocker lk(&dupMutex());
    s_confirmedDuplicates.clear();
    for (const QString &p : paths)
        s_confirmedDuplicates.insert(QDir::cleanPath(p));
}
