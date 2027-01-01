#include "archivebrowser.h"

#include <QDeadlineTimer>
#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QProcessEnvironment>
#include <QRegularExpression>
#include <QSet>
#include <csignal>
#include <unistd.h>

static QString unescapeBsdtar(QByteArrayView line) {
    const auto octal = [&](qsizetype at) { return at < line.size() && line[at] >= '0' && line[at] <= '7'; };
    QByteArray out;
    out.reserve(line.size());
    for (qsizetype i = 0; i < line.size(); ++i) {
        if (line[i] == '\\' && i + 1 < line.size() && line[i + 1] == '\\') {
            out += '\\';
            ++i;
        } else if (line[i] == '\\' && octal(i + 1) && octal(i + 2) && octal(i + 3)) {
            out += char((line[i + 1] - '0') * 64 + (line[i + 2] - '0') * 8 + (line[i + 3] - '0'));
            i += 3;
        } else {
            out += line[i];
        }
    }
    return QString::fromUtf8(out);
}

bool ArchiveBrowser::isSafeMemberPath(const QString &rawPath, QString *reasonOut) {
    const auto fail = [&](const QString &why) {
        if (reasonOut)
            *reasonOut = why;
        return false;
    };
    if (rawPath.isEmpty())
        return fail(QStringLiteral("Empty path"));
    if (rawPath.contains(QChar('\0')))
        return fail(QStringLiteral("Contains null byte"));
    if (rawPath.contains(QLatin1Char('\\')))
        return fail(QStringLiteral("Contains backslash separator"));
    if (rawPath.startsWith(QLatin1Char('/')))
        return fail(QStringLiteral("Absolute path rejected"));
    if (rawPath.size() >= 2 && rawPath.at(1) == QLatin1Char(':') && rawPath.at(0).isLetter())
        return fail(QStringLiteral("Drive-prefixed path rejected"));
    QString norm = rawPath;
    while (norm.startsWith(QStringLiteral("./")))
        norm.remove(0, 2);
    while (norm.endsWith(QLatin1Char('/')))
        norm.chop(1);
    if (norm.isEmpty() || norm == QStringLiteral("."))
        return fail(QStringLiteral("Archive root entry"));
    const QStringList parts = norm.split(QLatin1Char('/'));
    for (const QString &seg : parts) {
        if (seg == QStringLiteral(".."))
            return fail(QStringLiteral("Path traversal (..) rejected"));
    }
    if (parts.size() > 32)
        return fail(QStringLiteral("Nesting depth exceeds safe limit"));
    return true;
}

static QString cleanRelPath(QString raw) {
    while (raw.startsWith(QStringLiteral("./")))
        raw.remove(0, 2);
    while (raw.endsWith(QLatin1Char('/')))
        raw.chop(1);
    return raw;
}

ArchiveBrowser::ListResult ArchiveBrowser::listMembers(const QString &archivePath, int maxEntries,
                                                       const std::function<bool()> &stop,
                                                       const QString &passphrase) {
    ListResult res;
    if (stop && stop()) {
        res.error = QStringLiteral("Cancelled");
        return res;
    }
    const QFileInfo fi(archivePath);
    if (!fi.isFile()) {
        res.error = QStringLiteral("Archive not found");
        return res;
    }

    QProcess bsdtar;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8"));
    bsdtar.setProcessEnvironment(env);
    bsdtar.setStandardInputFile(QProcess::nullDevice());
    bsdtar.setChildProcessModifier([] { ::setpgid(0, 0); });
    const QString pass = passphrase.isEmpty() ? QStringLiteral("stash") : passphrase;
    bsdtar.start(QStringLiteral("bsdtar"),
                 {QStringLiteral("--passphrase"), pass,
                  QStringLiteral("-tvf"), fi.absoluteFilePath()});

    const QDeadlineTimer deadline(5000);
    // `bsdtar -tvf` lines: mode links user group size month day time/year name
    static const QRegularExpression re(
        QStringLiteral("^([bcdlps-])[rwxstST-]{9}\\s+\\d+\\s+\\S+\\s+\\S+\\s+(\\d+)\\s+\\S+\\s+\\S+\\s+\\S+\\s+(.+)$"));
    QByteArray stderrBuf;
    const auto parseLine = [&](const QByteArray &rawLine) {
        if (res.members.size() >= maxEntries) {
            res.truncated = true;
            return;
        }
        const QByteArray trimmed = rawLine.endsWith('\n') ? rawLine.chopped(1) : rawLine;
        const QString line = unescapeBsdtar(trimmed);
        if (line.isEmpty())
            return;
        const auto m = re.match(line);
        if (!m.hasMatch())
            return;
        const QChar typeChar = m.captured(1).at(0);
        const qint64 size = m.captured(2).toLongLong();
        QString entryPath = m.captured(3);
        const bool isLink = (typeChar == QLatin1Char('l'));
        const bool isDir = (typeChar == QLatin1Char('d'));
        const bool isSpecial = (typeChar == QLatin1Char('b') || typeChar == QLatin1Char('c')
                                || typeChar == QLatin1Char('p') || typeChar == QLatin1Char('s'));
        if (isLink) {
            const int arrow = entryPath.indexOf(QStringLiteral(" -> "));
            if (arrow > 0)
                entryPath = entryPath.left(arrow);
        }
        const QString cleaned = cleanRelPath(entryPath);
        if (cleaned.isEmpty() || cleaned == QStringLiteral("."))
            return;
        Member mem;
        mem.path = cleaned;
        const int slash = cleaned.lastIndexOf(QLatin1Char('/'));
        mem.parent = slash >= 0 ? cleaned.left(slash) : QString();
        mem.name = slash >= 0 ? cleaned.mid(slash + 1) : cleaned;
        mem.isDir = isDir;
        mem.isLink = isLink;
        mem.isSpecial = isSpecial;
        mem.size = size;
        if (isLink) {
            mem.safe = false;
            mem.unsafeReason = QStringLiteral("Symbolic or hard link skipped for safety");
        } else if (isSpecial) {
            mem.safe = false;
            mem.unsafeReason = QStringLiteral("Special device entry rejected");
        } else {
            mem.safe = isSafeMemberPath(entryPath, &mem.unsafeReason);
        }
        res.members.append(mem);
    };

    bool done = false;
    while (!done) {
        if (stop && stop()) {
            res.error = QStringLiteral("Cancelled");
            break;
        }
        while (!res.truncated && bsdtar.canReadLine())
            parseLine(bsdtar.readLine());
        if (stderrBuf.size() < 4096)
            stderrBuf.append(bsdtar.readAllStandardError());
        if (res.truncated)
            break;
        if (bsdtar.state() == QProcess::NotRunning) {
            while (bsdtar.canReadLine())
                parseLine(bsdtar.readLine());
            const QByteArray rest = bsdtar.readAll();
            for (const QByteArray &l : rest.split('\n'))
                if (!l.isEmpty())
                    parseLine(l);
            done = true;
        } else if (deadline.hasExpired()) {
            res.error = QStringLiteral("Timed out listing archive");
            break;
        } else {
            bsdtar.waitForReadyRead(int(qBound(qint64(0), deadline.remainingTime(), qint64(50))));
        }
    }

    if (bsdtar.state() != QProcess::NotRunning) {
        if (const qint64 pid = bsdtar.processId(); pid > 0)
            ::kill(-pid, SIGKILL);
        bsdtar.waitForFinished(500);
    }

    const QString errLower = QString::fromUtf8(stderrBuf).toLower();
    if (errLower.contains(QStringLiteral("passphrase")) || errLower.contains(QStringLiteral("encrypted"))) {
        res.encrypted = true;
        res.error = QStringLiteral("This archive is encrypted. Extract it with a password-capable tool.");
        res.ok = false;
        return res;
    }
    res.ok = res.truncated || (done && bsdtar.exitStatus() == QProcess::NormalExit && bsdtar.exitCode() == 0);
    if (!res.ok && res.error.isEmpty())
        res.error = QStringLiteral("Could not list this archive.");
    return res;
}

QVariantList ArchiveBrowser::childrenAt(const QList<Member> &members, const QString &folder,
                                        const QString &query) {
    QVariantList out;
    const QString cleanFolder = cleanRelPath(folder);
    const QString needle = query.trimmed().toLower();
    QSet<QString> seenDirs;

    for (const Member &m : members) {
        if (!needle.isEmpty()) {
            if (!m.path.toLower().contains(needle))
                continue;
            out.append(QVariantMap{
                {QStringLiteral("path"), m.path},
                {QStringLiteral("name"), m.path},
                {QStringLiteral("isDir"), m.isDir},
                {QStringLiteral("size"), m.size},
                {QStringLiteral("safe"), m.safe},
                {QStringLiteral("unsafeReason"), m.unsafeReason},
            });
            continue;
        }
        if (m.parent == cleanFolder) {
            if (m.isDir)
                seenDirs.insert(m.path);
            out.append(QVariantMap{
                {QStringLiteral("path"), m.path},
                {QStringLiteral("name"), m.name},
                {QStringLiteral("isDir"), m.isDir},
                {QStringLiteral("size"), m.size},
                {QStringLiteral("safe"), m.safe},
                {QStringLiteral("unsafeReason"), m.unsafeReason},
            });
        } else if (cleanFolder.isEmpty() || m.path.startsWith(cleanFolder + QLatin1Char('/'))) {
            // Synthesize implicit parent directory entries for archives without explicit dir records.
            const QString rest = cleanFolder.isEmpty() ? m.path : m.path.mid(cleanFolder.size() + 1);
            const int slash = rest.indexOf(QLatin1Char('/'));
            if (slash > 0) {
                const QString dirName = rest.left(slash);
                const QString dirPath = cleanFolder.isEmpty() ? dirName : (cleanFolder + QLatin1Char('/') + dirName);
                if (!seenDirs.contains(dirPath)) {
                    seenDirs.insert(dirPath);
                    out.append(QVariantMap{
                        {QStringLiteral("path"), dirPath},
                        {QStringLiteral("name"), dirName},
                        {QStringLiteral("isDir"), true},
                        {QStringLiteral("size"), 0},
                        {QStringLiteral("safe"), true},
                        {QStringLiteral("unsafeReason"), QString()},
                    });
                }
            }
        }
    }
    return out;
}

ArchiveBrowser::ExtractResult ArchiveBrowser::extractSelected(const QString &archivePath,
                                                              const QList<Member> &members,
                                                              const QStringList &memberPaths,
                                                              const QString &destinationDir,
                                                              qint64 maxTotalBytes,
                                                              const QString &passphrase) {
    ExtractResult res;
    const QFileInfo archiveInfo(archivePath);
    if (!archiveInfo.isFile()) {
        res.error = QStringLiteral("Archive not found.");
        return res;
    }
    QDir destDir(destinationDir);
    if (!destDir.exists() && !destDir.mkpath(QStringLiteral("."))) {
        res.error = QStringLiteral("Destination folder is not writable.");
        return res;
    }
    const QString canonicalDest = destDir.canonicalPath();
    if (canonicalDest.isEmpty()) {
        res.error = QStringLiteral("Could not resolve destination folder.");
        return res;
    }

    QStringList safeTargets;
    qint64 totalBytes = 0;
    for (const QString &raw : memberPaths) {
        const QString cleaned = cleanRelPath(raw);
        if (!isSafeMemberPath(cleaned)) {
            ++res.rejected;
            continue;
        }
        bool matched = false;
        for (const Member &m : members) {
            if (m.path == cleaned) {
                matched = true;
                if (!m.safe || m.isLink || m.isSpecial) {
                    ++res.rejected;
                } else if (totalBytes + m.size > maxTotalBytes) {
                    res.error = QStringLiteral("Selected files exceed the extraction safety limit.");
                    return res;
                } else {
                    const QString target = canonicalDest + QLatin1Char('/') + m.path;
                    // Symlink-race guard (12.5): reject any existing symlink parent component under destination.
                    bool parentEscapes = false;
                    QString checkDir = canonicalDest;
                    const QStringList parts = m.path.split(QLatin1Char('/'));
                    for (int pi = 0; pi + 1 < parts.size(); ++pi) {
                        checkDir += QLatin1Char('/') + parts.at(pi);
                        const QFileInfo pInfo(checkDir);
                        if (pInfo.isSymLink()) {
                            parentEscapes = true;
                            break;
                        }
                    }
                    if (parentEscapes) {
                        ++res.rejected;
                    } else if (QFileInfo::exists(target)) {
                        ++res.skipped;
                    } else {
                        safeTargets.append(m.path);
                        totalBytes += m.size;
                    }
                }
                break;
            }
        }
        if (!matched) {
            // Allow extracting a synthesized directory prefix if all children under it are safe.
            const QString prefix = cleaned + QLatin1Char('/');
            bool anyUnsafe = false;
            bool anyFound = false;
            for (const Member &m : members) {
                if (m.path.startsWith(prefix)) {
                    anyFound = true;
                    if (!m.safe || m.isLink || m.isSpecial)
                        anyUnsafe = true;
                }
            }
            if (anyFound && !anyUnsafe)
                safeTargets.append(cleaned);
            else
                ++res.rejected;
        }
    }

    if (safeTargets.isEmpty()) {
        res.ok = (res.rejected == 0);
        if (res.rejected > 0)
            res.error = QStringLiteral("Refused unsafe archive member(s).");
        return res;
    }

    QProcess bsdtar;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8"));
    bsdtar.setProcessEnvironment(env);
    bsdtar.setStandardInputFile(QProcess::nullDevice());
    const QString pass = passphrase.isEmpty() ? QStringLiteral("stash") : passphrase;
    QStringList args{QStringLiteral("--passphrase"), pass,
                     QStringLiteral("-xkp"),
                     QStringLiteral("--no-same-owner"),
                     QStringLiteral("-C"), canonicalDest,
                     QStringLiteral("-f"), archiveInfo.absoluteFilePath(),
                     QStringLiteral("--")};
    args.append(safeTargets);
    bsdtar.start(QStringLiteral("bsdtar"), args);
    if (!bsdtar.waitForFinished(30000) || bsdtar.exitStatus() != QProcess::NormalExit || bsdtar.exitCode() != 0) {
        res.error = QStringLiteral("Extraction failed.");
        return res;
    }
    res.extracted = safeTargets.size();
    res.ok = true;
    return res;
}

QString ArchiveBrowser::extractMemberToTemp(const QString &archivePath, const QList<Member> &members,
                                            const QString &memberPath, const QString &tempDir,
                                            qint64 maxBytes) {
    const QString cleaned = cleanRelPath(memberPath);
    if (!isSafeMemberPath(cleaned))
        return {};
    bool okMember = false;
    for (const Member &m : members) {
        if (m.path == cleaned && m.safe && !m.isDir && !m.isLink && !m.isSpecial && m.size <= maxBytes) {
            okMember = true;
            break;
        }
    }
    if (!okMember)
        return {};
    const ExtractResult res = extractSelected(archivePath, members, {cleaned}, tempDir, maxBytes);
    if (!res.ok || res.extracted == 0)
        return {};
    const QString out = QDir(tempDir).canonicalPath() + QLatin1Char('/') + cleaned;
    const QFileInfo fi(out);
    if (!fi.isFile() || fi.isSymLink() || !fi.canonicalFilePath().startsWith(QDir(tempDir).canonicalPath() + QLatin1Char('/')))
        return {};
    return fi.canonicalFilePath();
}
