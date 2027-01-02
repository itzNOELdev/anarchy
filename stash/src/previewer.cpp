#include "previewer.h"
#include "docpreview.h"
#include <QTemporaryFile>

#include "fileops.h"
#include <QDeadlineTimer>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QImageReader>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QStringDecoder>
#include <algorithm>
#include <cstring>
#include <QKeyEvent>
#include <QKeySequence>
#include <QQuickItem>
#include <QQuickWindow>
#include <QMimeDatabase>
#include <QProcess>
#include <QTimer>
#include <QUrl>
#include <QtConcurrent>
#include <csignal>
#include <cstdio>
#include <unistd.h>

Previewer::Previewer(QObject *parent) : Previewer(FileOps::openInDefaultApp, parent) {}

Previewer::Previewer(Opener opener, QObject *parent) : QObject(parent), m_opener(std::move(opener)) {
    Q_INIT_RESOURCE(qmlcache_stash_core);
}

Previewer::~Previewer() {
    *m_listing = 0;
    *m_reading = 0;
    if (!m_archiveTempDir.isEmpty())
        QDir(m_archiveTempDir).removeRecursively();
}

QString Previewer::viewerFor(const QString &mime, bool isDir, const QString &extension) {
    if (isDir)
        return "folder";
    if (mime == "application/pdf")
        return "pdf";
    if (mime.startsWith("video/"))
        return "video";
    if (mime.startsWith("audio/"))
        return "audio";
    if (mime.startsWith("image/")) {
        // Formats that can move are drawn by AnimatedImage, which shows the
        // still ones just as well.
        if (mime == "image/gif" || mime == "image/webp" || mime == "image/apng")
            return "animated";
        // Qt decodes the common formats at full size; the rest (HEIC, JPEG
        // XL, raw camera files) go through the installed thumbnailers at the
        // largest size the cache spec has.
        static const QSet<QByteArray> supported = [] {
            const auto list = QImageReader::supportedMimeTypes();
            return QSet<QByteArray>(list.cbegin(), list.cend());
        }();
        if (supported.contains(mime.toLatin1()))
            return "image";
        return "thumbnail";
    }
    if (mime.startsWith("font/") || mime.startsWith("application/font-") || mime.startsWith("application/x-font-"))
        return "font";
    if (DocPreview::isMeshExtension(extension))
        return "mesh";
    if (DocPreview::isOfficeExtension(extension))
        return "office";
    if (listsArchive(mime))
        return "archive";
    if (mime == "text/markdown")
        return "markdown";
    if (readsAsText(FolderModel::kindForMime(mime, extension), mime))
        return "text";
    return "other";
}

QString Previewer::textSubKind() const {
    if (m_index < 0 || m_index >= m_entries.size())
        return QStringLiteral("plain");
    const FolderModel::Entry &e = m_entries.at(m_index);
    const QString mime = (m_readType.isEmpty() ? e.mime : m_readType).toLower();
    const QString ext = e.extension.toLower();
    if (mime == QLatin1String("text/csv") || mime == QLatin1String("text/tab-separated-values")
        || ext == QLatin1String("csv") || ext == QLatin1String("tsv"))
        return QStringLiteral("csv");
    if (mime == QLatin1String("application/json") || mime.endsWith(QLatin1String("+json"))
        || ext == QLatin1String("json"))
        return QStringLiteral("json");
    if (mime == QLatin1String("text/html") || mime == QLatin1String("application/xhtml+xml")
        || ext == QLatin1String("html") || ext == QLatin1String("htm"))
        return QStringLiteral("html");
    if (FolderModel::kindForMime(mime, ext) == QLatin1String("code"))
        return QStringLiteral("code");
    return QStringLiteral("plain");
}

bool Previewer::readsAsText(const QString &kind, const QString &mime) {
    return kind == "text" || kind == "code" || mime == "text/csv" || mime == "text/tab-separated-values";
}

bool Previewer::listsArchive(const QString &mime) {
    // Whatever Stash calls an archive (every compressed tar among them) and
    // ISO 9660 images, but not a lone compressed file (notes.txt.gz), which
    // bsdtar can't list.
    static const QStringList single{"application/gzip", "application/x-xz", "application/x-bzip2",
                                    "application/zstd", "application/x-lz4", "application/x-lzip",
                                    "application/x-lzma"};
    if (mime == "application/x-iso9660-image" || mime == "application/x-cd-image" || mime == "application/vnd.efi.iso")
        return true;
    return FolderModel::kindForMime(mime) == "archive" && !single.contains(mime);
}

// A line of `bsdtar -t` back to the name it escapes: `\\` is a backslash
// and `\303` a byte, so `caf\303\251 \\ two` reads `café \ two`.
static QString unescaped(QByteArrayView line) {
    const auto octal = [&](qsizetype at) { return at < line.size() && line[at] >= '0' && line[at] <= '7'; };
    QByteArray name;
    for (qsizetype i = 0; i < line.size(); ++i) {
        if (line[i] == '\\' && i + 1 < line.size() && line[i + 1] == '\\') {
            name += '\\';
            ++i;
        } else if (line[i] == '\\' && octal(i + 1) && octal(i + 2) && octal(i + 3)) {
            name += char((line[i + 1] - '0') * 64 + (line[i + 2] - '0') * 8 + (line[i + 3] - '0'));
            i += 3;
        } else {
            name += line[i];
        }
    }
    return QString::fromUtf8(name);
}

QString Previewer::archiveNames(const QString &path, int shown, bool *ok,
                                const std::function<bool()> &stop) {
    if (stop && stop()) {
        if (ok)
            *ok = false;
        return {};
    }
    QProcess bsdtar;
    // UTF-8 names print as they are, whatever Stash's language.
    QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    environment.insert("LC_ALL", "C.UTF-8");
    bsdtar.setProcessEnvironment(environment);
    // No terminal or input to ask for a passphrase on, and stderr isn't read
    // (leaving it piped risks unbounded buffering or pipe backpressure/deadlock
    // when bsdtar emits large warnings).
    bsdtar.setStandardInputFile(QProcess::nullDevice());
    bsdtar.setStandardErrorFile(QProcess::nullDevice());
    bsdtar.setChildProcessModifier([] { ::setpgid(0, 0); });
    // Pass a dummy passphrase so encrypted archives fail instead of opening
    // /dev/tty; an absolute path is never read as an option or "-" for stdin.
    bsdtar.start("bsdtar", {"--passphrase", "stash", "-tf", QFileInfo(path).absoluteFilePath()});
    // Read as it comes, and stopped once there's enough to show: a huge
    // listing is never held whole, nor waited out.
    const QDeadlineTimer deadline(5000);
    QStringList names;
    qint64 bytes = 0;
    bool full = false, done = false, cancelled = false;
    const auto take = [&](const QByteArray &line) {
        QString name = unescaped(QByteArrayView(line).chopped(line.endsWith('\n')));
        // The "./" a tar made with `-C folder .` starts with, or an ISO's ".", is the archive itself.
        if (name.startsWith("./"))
            name.remove(0, 2);
        if (name.isEmpty() || name == ".")
            return;
        full = names.size() == shown || (bytes += line.size()) > 256 * 1024;
        names << (full ? QString("…") : name);
    };
    while (!done) {
        if (stop && stop()) {
            cancelled = true;
            break;
        }
        while (!full && bsdtar.canReadLine())
            take(bsdtar.readLine());
        if (full)
            break;
        if (bsdtar.state() == QProcess::NotRunning) {
            take(bsdtar.readAll());
            done = true;
        } else if (deadline.hasExpired()) {
            break;
        } else {
            bsdtar.waitForReadyRead(int(qBound(qint64(0), deadline.remainingTime(), qint64(50))));
        }
    }
    const bool listed = !cancelled && (full || (done && bsdtar.exitStatus() == QProcess::NormalExit && bsdtar.exitCode() == 0));
    if (bsdtar.state() != QProcess::NotRunning) {
        if (const qint64 pid = bsdtar.processId(); pid > 0)
            ::kill(-pid_t(pid), SIGKILL);
        bsdtar.kill();
        bsdtar.waitForFinished(1000);
    }
    if (cancelled) {
        if (ok)
            *ok = false;
        return {};
    }
    const bool succeeded = listed && !names.isEmpty();
    if (ok)
        *ok = succeeded;
    return succeeded ? names.join('\n') : tr("Couldn't list this archive.");
}

QString Previewer::readText(const QString &path, qint64 limit, QString *encodingOut) {
    if (encodingOut)
        *encodingOut = QStringLiteral("UTF-8");
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    QByteArray data = file.read(limit + 1);
    if (data.left(8192).contains('\0'))
        return {};
    // Cut where a line ends, not inside one; with no line end to cut at,
    // at least not inside a character.
    if (data.size() > limit) {
        data.truncate(limit);
        if (const qsizetype end = data.lastIndexOf('\n'); end >= 0) {
            data.truncate(end + 1);
        } else {
            // Back to the start of the last character, then keep it only
            // if all of its bytes made it in.
            qsizetype start = data.size() - 1;
            while (start > 0 && start > data.size() - 4 && (uchar(data.at(start)) & 0xC0) == 0x80)
                --start;
            const uchar lead = uchar(data.at(start));
            const int length = lead < 0x80 ? 1 : lead >= 0xF0 ? 4 : lead >= 0xE0 ? 3 : lead >= 0xC0 ? 2 : 1;
            if (data.size() - start < length)
                data.truncate(start);
        }
    }
    QStringDecoder utf8(QStringDecoder::Utf8, QStringConverter::Flag::Stateless);
    const QString decoded = utf8(data);
    if (!utf8.hasError())
        return decoded;
    // Safe fallback for legacy Latin-1 files (Phase 12.3).
    if (encodingOut)
        *encodingOut = QStringLiteral("ISO-8859-1");
    return QString::fromLatin1(data);
}

QString Previewer::markdownOpening(const QString &text, int cells) {
    // A table cell is counted by its | (a row has one more than its cells,
    // which errs on the safe side). Code in fences is shown as it is, never
    // laid out as a table, so its | don't count. As Markdown reads them, a
    // fence is three or more ` or ~, indented less than four spaces (more is
    // indented code), and only a run of the same mark at least as long, with
    // nothing after it, closes it.
    qsizetype at = 0;
    QChar fence;
    qsizetype fenceLength = 0;
    while (at < text.size()) {
        qsizetype end = text.indexOf('\n', at);
        end = end < 0 ? text.size() : end + 1;
        const QStringView line = QStringView(text).mid(at, end - at);
        qsizetype indent = 0;
        while (indent < 4 && indent < line.size() && line.at(indent) == ' ')
            ++indent;
        const QChar mark = indent < line.size() ? line.at(indent) : QChar();
        qsizetype run = 0;
        while (indent < 4 && indent + run < line.size() && line.at(indent + run) == mark && (mark == '`' || mark == '~'))
            ++run;
        const QStringView rest = line.mid(indent + run).trimmed();
        if (fence.isNull() && run >= 3 && !(mark == '`' && rest.contains('`'))) {
            fence = mark;
            fenceLength = run;
        } else if (!fence.isNull() && mark == fence && run >= fenceLength && rest.isEmpty()) {
            fence = QChar();
        } else if (fence.isNull()) {
            cells -= line.count('|');
        }
        // One line is a paragraph, however many | it has.
        if (cells < 0)
            return text.left(at > 0 ? at : end);
        at = end;
    }
    return text;
}

void Previewer::start(const QString &path, bool showHidden, const QString &sort, bool foldersFirst) {
    m_showHidden = showHidden;
    m_sort = sort;
    m_foldersFirst = foldersFirst;
    show(path);
}

void Previewer::show(const QString &path) {
    const QString absolute = QFileInfo(path).absoluteFilePath();
    if (const auto it = m_pathIndex.constFind(absolute); it != m_pathIndex.cend()) {
        if (*it != m_index)
            setIndex(*it, false);
        return;
    }

    // A file from another folder: show it alone, then fill in its siblings.
    m_entries = {FolderModel::entryFor(QFileInfo(absolute), QMimeDatabase())};
    m_pathIndex = {{absolute, 0}};
    setIndex(0, false);
    relist();
}

void Previewer::relist() {
    if (m_index < 0 || m_index >= m_entries.size())
        return;
    const quint64 generation = ++m_generation;
    *m_listing = generation;
    const QString folder = QFileInfo(m_entries.at(m_index).path).absolutePath();
    const bool showHidden = m_showHidden;
    const QString sort = m_sort;
    const bool foldersFirst = m_foldersFirst;
    const QLocale locale;
    const auto latest = m_listing;
    auto *watcher = new QFutureWatcher<QVector<FolderModel::Entry>>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, generation] {
        watcher->deleteLater();
        if (generation != m_generation)
            return;
        const auto entries = watcher->result();
        const QString current = m_entries.at(m_index).path;
        QHash<QString, int> indexByPath;
        indexByPath.reserve(entries.size());
        int found = -1;
        for (int i = 0; i < entries.size(); ++i) {
            indexByPath.insert(entries[i].path, i);
            if (entries[i].path == current)
                found = i;
        }
        if (found >= 0) {
            // Keep the entry already shown: it has the folder summary.
            const FolderModel::Entry shown = m_entries.at(m_index);
            m_entries = entries;
            m_entries[found] = shown;
            m_pathIndex = std::move(indexByPath);
            m_index = found;
            emit listed();
        }
    });
    watcher->setFuture(QtConcurrent::run(&FolderModel::listingPool(), [folder, showHidden, sort, foldersFirst, locale, latest, generation] {
        return FolderModel::list(folder, showHidden, sort, nullptr, [&] { return *latest != generation; }, locale, foldersFirst);
    }));
}

static bool isInvalidLink(const FolderModel::Entry &entry) {
    return entry.mime == "inode/symlink" || FolderModel::isInvalidLinkKind(entry.kind);
}

bool Previewer::canPreview(const QString &path) {
    if (path.isEmpty())
        return false;
    const QFileInfo info(path);
    return info.exists() || info.isSymLink();
}

QString Previewer::home() const {
    return QDir::homePath();
}

QVariantMap Previewer::item() const {
    if (m_index < 0 || m_index >= m_entries.size())
        return {};
    // Only the preview fills in a folder's first pictures (in setIndex), so
    // only its items carry them; the folder model's would always be empty.
    const FolderModel::Entry &e = m_entries.at(m_index);
    QVariantMap map = FolderModel::toMap(e);
    map.insert("peek", e.peek);
    map.insert("invalidLink", isInvalidLink(e));
    if (!m_linkTarget.isEmpty())
        map.insert("linkTarget", m_linkTarget);
    if (!m_readType.isEmpty()) {
        map.insert("mime", m_readType);
        map.insert("kind", FolderModel::refinedKind(e.kind, m_readType, e.isDir ? QString() : e.extension));
    }
    return map;
}

QString Previewer::url() const {
    if (m_index < 0 || m_index >= m_entries.size())
        return {};
    return QUrl::fromLocalFile(m_entries.at(m_index).path).toString();
}

QString Previewer::type() const {
    if (m_index < 0 || m_index >= m_entries.size())
        return {};
    return FolderModel::typeName(m_readType.isEmpty() ? m_entries.at(m_index).mime : m_readType);
}

void Previewer::next() { move(Move::Next); }
void Previewer::previous() { move(Move::Previous); }
void Previewer::stepRow(int direction) { move(direction < 0 ? Move::Up : Move::Down); }

void Previewer::move(Move move) {
    // Stash answers within milliseconds, sooner than a key repeats.
    if (m_awaitingStep)
        return;
    // On its own, the preview has no rows: ↑ and ↓ go to the previous and
    // next file.
    if (!m_reporting && (move == Move::Up || move == Move::Down))
        move = move == Move::Up ? Move::Previous : Move::Next;
    switch (move) {
    case Move::Previous:
        if (m_index > 0)
            setIndex(m_index - 1, true);
        break;
    case Move::Next:
        if (m_index + 1 < m_entries.size())
            setIndex(m_index + 1, true);
        break;
    case Move::Up:
    case Move::Down: {
        m_awaitingStep = true;
        // A reply that never comes (a Stash too old to send it, or stuck)
        // stills the arrows for a second, not for good.
        const quint64 step = ++m_step;
        QTimer::singleShot(1000, this, [this, step] {
            if (step == m_step)
                stepped();
        });
        report(move == Move::Up ? "step -1" : "step 1");
        break;
    }
    }
}

void Previewer::stepped() {
    m_awaitingStep = false;
    ++m_step;
}

void Previewer::receive(const QString &line) {
    if (line == "stepped") {
        stepped();
    } else if (line == "folders-first 1" || line == "folders-first 0") {
        const bool foldersFirst = line.endsWith('1');
        if (foldersFirst != m_foldersFirst) {
            m_foldersFirst = foldersFirst;
            relist();
        }
    } else if (!line.isEmpty()) {
        show(line);
    }
}

void Previewer::report(const QString &line) {
    emit reported(line);
    if (m_overStdio) {
        std::fprintf(stdout, "%s\n", line.toUtf8().constData());
        std::fflush(stdout);
    }
}

void Previewer::open() {
    if (m_index < 0 || m_index >= m_entries.size() || isInvalidLink(m_entries.at(m_index)))
        return;
    // The same lookup as opening from the folder: the type's default
    // app, or its parent type's.
    if (const QString problem = m_opener(m_entries.at(m_index).path); !problem.isEmpty())
        qWarning("%s", qPrintable(problem));
    else
        emit opened();
}

namespace {
class CopyReleaseGuard : public QObject {
public:
    explicit CopyReleaseGuard(QQuickWindow *window) : QObject(window), m_window(window) {
        setObjectName("stashCopyReleaseGuard");
        m_window->installEventFilter(this);
    }

protected:
    bool eventFilter(QObject *watched, QEvent *event) override {
        if (watched != m_window)
            return false;
        const auto finish = [&] {
            setObjectName({});
            m_window->removeEventFilter(this);
            deleteLater();
        };
        if (event->type() == QEvent::KeyRelease) {
            if (static_cast<QKeyEvent *>(event)->matches(QKeySequence::Copy)) {
                auto *focused = m_window->activeFocusItem();
                finish();
                return focused && focused->metaObject()->indexOfMethod("copyToClipboard()") >= 0;
            }
        } else if (event->type() == QEvent::WindowDeactivate) {
            finish();
        }
        return false;
    }

private:
    QQuickWindow *m_window;
};
} // namespace

void Previewer::suppressCopyRelease(QObject *window) {
    auto *quickWindow = qobject_cast<QQuickWindow *>(window);
    if (quickWindow && !quickWindow->findChild<QObject *>("stashCopyReleaseGuard", Qt::FindDirectChildrenOnly))
        new CopyReleaseGuard(quickWindow);
}

void Previewer::setArchiveFilter(const QString &filter) {
    if (m_archiveFilter == filter)
        return;
    m_archiveFilter = filter;
    emit archiveChanged();
}

QVariantList Previewer::archiveEntries() const {
    return ArchiveBrowser::childrenAt(m_archiveMembers, m_archiveFolder, m_archiveFilter);
}

void Previewer::enterArchiveFolder(const QString &path) {
    if (m_archiveFolder == path)
        return;
    m_archiveFolder = path;
    emit archiveChanged();
}

void Previewer::upArchiveFolder() {
    if (m_archiveFolder.isEmpty())
        return;
    const int slash = m_archiveFolder.lastIndexOf(QLatin1Char('/'));
    m_archiveFolder = slash >= 0 ? m_archiveFolder.left(slash) : QString();
    emit archiveChanged();
}

bool Previewer::extractArchiveSelection(const QStringList &memberPaths, const QString &destinationDir) {
    if (m_index < 0 || m_index >= m_entries.size())
        return false;
    const QString dest = destinationDir.startsWith(QStringLiteral("file://"))
        ? QUrl(destinationDir).toLocalFile() : destinationDir;
    const auto res = ArchiveBrowser::extractSelected(m_entries.at(m_index).path, m_archiveMembers, memberPaths, dest);
    if (res.ok) {
        m_archiveStatus = tr("Extracted %1 item(s) (skipped %2, rejected %3 unsafe).")
            .arg(res.extracted).arg(res.skipped).arg(res.rejected);
    } else {
        m_archiveStatus = res.error;
    }
    emit archiveChanged();
    return res.ok;
}

QString Previewer::previewArchiveMemberText(const QString &memberPath) {
    if (m_index < 0 || m_index >= m_entries.size())
        return {};
    QTemporaryDir tmp;
    if (!tmp.isValid())
        return {};
    const QString extracted = ArchiveBrowser::extractMemberToTemp(
        m_entries.at(m_index).path, m_archiveMembers, memberPath, tmp.path(), 512 * 1024);
    if (extracted.isEmpty())
        return {};
    return readText(extracted, 64 * 1024);
}

void Previewer::setGpsRevealed(bool reveal) {
    if (m_gpsRevealed == reveal)
        return;
    m_gpsRevealed = reveal;
    emit changed();
}

void Previewer::detach() {
    if (m_detached)
        return;
    m_detached = true;
    m_reporting = false;
    m_overStdio = false;
    if (m_stdin) {
        m_stdin->setEnabled(false);
        m_stdin->deleteLater();
        m_stdin = nullptr;
    }
    emit detachedChanged();
}

void Previewer::openAtPosition(qint64 seconds) {
    if (m_index < 0 || m_index >= m_entries.size() || isInvalidLink(m_entries.at(m_index)))
        return;
    const QString path = m_entries.at(m_index).path;
    if (seconds > 0) {
        const QString mpv = QStandardPaths::findExecutable(QStringLiteral("mpv"));
        if (!mpv.isEmpty()) {
            if (QProcess::startDetached(mpv, {QStringLiteral("--start=%1").arg(seconds), QStringLiteral("--"), path})) {
                emit opened();
                return;
            }
        }
        const QString vlc = QStandardPaths::findExecutable(QStringLiteral("vlc"));
        if (!vlc.isEmpty()) {
            if (QProcess::startDetached(vlc, {QStringLiteral("--start-time=%1").arg(seconds), path})) {
                emit opened();
                return;
            }
        }
    }
    open();
}

void Previewer::unlockArchive(const QString &passphrase) {
    if (m_index < 0 || m_index >= m_entries.size() || passphrase.isEmpty())
        return;
    const QString archivePath = m_entries.at(m_index).path;
    const quint64 generation = ++*m_reading;
    auto *watcher = new QFutureWatcher<ArchiveBrowser::ListResult>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, generation] {
        watcher->deleteLater();
        if (generation != *m_reading)
            return;
        const auto res = watcher->result();
        m_archiveMembers = res.members;
        m_archiveTruncated = res.truncated;
        m_archiveEncrypted = res.encrypted;
        m_archiveError = res.error;
        m_archiveStatus = res.ok ? tr("Unlocked (password kept in memory only).") : QString();
        emit archiveChanged();
    });
    // Passphrase is used once in memory and never stored to disk or member fields.
    watcher->setFuture(QtConcurrent::run([archivePath, passphrase, latest = m_reading, generation] {
        return ArchiveBrowser::listMembers(archivePath, 2000, [&] { return *latest != generation; }, passphrase);
    }));
}

QString Previewer::stageArchiveMemberForDrag(const QString &memberPath) {
    if (m_index < 0 || m_index >= m_entries.size())
        return {};
    if (m_archiveTempDir.isEmpty()) {
        const QString base = QDir::temp().filePath(QStringLiteral("stash-arc-%1").arg(QCoreApplication::applicationPid()));
        if (!QDir().mkpath(base))
            return {};
        m_archiveTempDir = base;
    }
    return ArchiveBrowser::extractMemberToTemp(m_entries.at(m_index).path, m_archiveMembers, memberPath, m_archiveTempDir);
}

static QVariantMap parseElfHeader(const QString &path) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return {};
    const QByteArray hdr = f.read(64);
    if (hdr.size() < 20 || hdr[0] != 0x7f || hdr[1] != 'E' || hdr[2] != 'L' || hdr[3] != 'F')
        return {};
    const uchar cls = uchar(hdr[4]);
    const uchar data = uchar(hdr[5]);
    const bool le = (data == 1);
    const auto u16 = [&](int off) -> quint16 {
        const uchar a = uchar(hdr[off]);
        const uchar b = uchar(hdr[off + 1]);
        return le ? quint16(a | (b << 8)) : quint16((a << 8) | b);
    };
    const quint16 machine = u16(18);
    QString arch = QStringLiteral("Unknown (%1)").arg(machine);
    if (machine == 0x3E) arch = QStringLiteral("x86_64");
    else if (machine == 0x03) arch = QStringLiteral("x86");
    else if (machine == 0xB7) arch = QStringLiteral("aarch64");
    else if (machine == 0x28) arch = QStringLiteral("ARM");
    else if (machine == 0xF3) arch = QStringLiteral("RISC-V");
    return {
        {QStringLiteral("elfClass"), cls == 2 ? QStringLiteral("64-bit ELF") : cls == 1 ? QStringLiteral("32-bit ELF") : QStringLiteral("ELF")},
        {QStringLiteral("elfArch"), arch},
    };
}

// Lightweight read-only EXIF scanner for JPEG APP1 segments. Never modifies files
// and detects GPS IFD presence separately so coordinates stay hidden by default.
static QVariantMap parseJpegExif(const QString &path) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return {};
    const QByteArray buf = f.read(65536);
    if (buf.size() < 16 || uchar(buf[0]) != 0xFF || uchar(buf[1]) != 0xD8)
        return {};
    int pos = 2;
    while (pos + 4 < buf.size() && uchar(buf[pos]) == 0xFF) {
        const uchar marker = uchar(buf[pos + 1]);
        const int segLen = (uchar(buf[pos + 2]) << 8) | uchar(buf[pos + 3]);
        if (segLen < 2 || pos + 2 + segLen > buf.size())
            break;
        if (marker == 0xE1 && segLen > 14 && buf.mid(pos + 4, 6) == QByteArray("Exif\0\0", 6)) {
            const QByteArray tiff = buf.mid(pos + 10, segLen - 8);
            if (tiff.size() < 8)
                return {};
            const bool le = (tiff[0] == 'I' && tiff[1] == 'I');
            if (!le && !(tiff[0] == 'M' && tiff[1] == 'M'))
                return {};
            const auto u16 = [&](int o) -> quint16 {
                if (o + 2 > tiff.size()) return 0;
                return le ? quint16(uchar(tiff[o]) | (uchar(tiff[o + 1]) << 8))
                          : quint16((uchar(tiff[o]) << 8) | uchar(tiff[o + 1]));
            };
            const auto u32 = [&](int o) -> quint32 {
                if (o + 4 > tiff.size()) return 0;
                return le ? (quint32(uchar(tiff[o])) | (quint32(uchar(tiff[o + 1])) << 8)
                             | (quint32(uchar(tiff[o + 2])) << 16) | (quint32(uchar(tiff[o + 3])) << 24))
                          : ((quint32(uchar(tiff[o])) << 24) | (quint32(uchar(tiff[o + 1])) << 16)
                             | (quint32(uchar(tiff[o + 2])) << 8) | quint32(uchar(tiff[o + 3])));
            };
            const quint32 ifdOff = u32(4);
            const quint16 count = u16(int(ifdOff));
            QVariantMap exif;
            for (int i = 0; i < count && i < 128; ++i) {
                const int eOff = int(ifdOff) + 2 + i * 12;
                if (eOff + 12 > tiff.size())
                    break;
                const quint16 tag = u16(eOff);
                const quint16 type = u16(eOff + 2);
                const quint32 valCount = u32(eOff + 4);
                const quint32 valOff = u32(eOff + 8);
                auto readAscii = [&]() -> QString {
                    if (type != 2 || valCount == 0 || valCount > 256)
                        return {};
                    if (valCount <= 4)
                        return QString::fromLatin1(tiff.mid(eOff + 8, int(valCount))).trimmed().remove(QChar('\0'));
                    if (int(valOff) + int(valCount) > tiff.size())
                        return {};
                    return QString::fromLatin1(tiff.mid(int(valOff), int(valCount))).trimmed().remove(QChar('\0'));
                };
                if (tag == 0x010F) exif.insert(QStringLiteral("cameraMake"), readAscii());
                else if (tag == 0x0110) exif.insert(QStringLiteral("cameraModel"), readAscii());
                else if (tag == 0x0132) exif.insert(QStringLiteral("exifDate"), readAscii());
                else if (tag == 0x8825) exif.insert(QStringLiteral("hasGps"), true);
            }
            return exif;
        }
        pos += 2 + segLen;
    }
    return {};
}

static QVariantList computeFolderBreakdown(const QString &dirPath, const std::function<bool()> &stop) {
    QDir dir(dirPath);
    if (!dir.isReadable())
        return {};
    struct Row { QString name; qint64 bytes; bool isDir; };
    QList<Row> rows;
    const auto entries = dir.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot, QDir::Name);
    int walked = 0;
    for (const QFileInfo &fi : entries) {
        if (stop && stop())
            return {};
        if (fi.isSymLink())
            continue;
        qint64 total = 0;
        if (fi.isDir()) {
            QDirIterator it(fi.absoluteFilePath(), QDir::Files | QDir::NoSymLinks, QDirIterator::Subdirectories);
            while (it.hasNext()) {
                if ((stop && stop()) || ++walked > 5000)
                    break;
                it.next();
                total += it.fileInfo().size();
            }
        } else {
            total = fi.size();
        }
        rows.append({fi.fileName(), total, fi.isDir()});
        if (walked > 5000)
            break;
    }
    std::sort(rows.begin(), rows.end(), [](const Row &a, const Row &b) { return a.bytes > b.bytes; });
    const qint64 maxBytes = rows.isEmpty() ? 1 : qMax<qint64>(1, rows.first().bytes);
    QVariantList out;
    for (int i = 0; i < qMin(12, int(rows.size())); ++i) {
        out.append(QVariantMap{
            {QStringLiteral("name"), rows.at(i).name},
            {QStringLiteral("bytes"), rows.at(i).bytes},
            {QStringLiteral("isDir"), rows.at(i).isDir},
            {QStringLiteral("ratio"), double(rows.at(i).bytes) / double(maxBytes)},
        });
    }
    return out;
}

static QVariantMap buildMetadata(const FolderModel::Entry &e, const QString &effectiveMime) {
    const QFileInfo fi(e.path);
    const auto perms = fi.permissions();
    QString permStr;
    permStr += (perms & QFileDevice::ReadOwner) ? 'r' : '-';
    permStr += (perms & QFileDevice::WriteOwner) ? 'w' : '-';
    permStr += (perms & QFileDevice::ExeOwner) ? 'x' : '-';
    permStr += (perms & QFileDevice::ReadGroup) ? 'r' : '-';
    permStr += (perms & QFileDevice::WriteGroup) ? 'w' : '-';
    permStr += (perms & QFileDevice::ExeGroup) ? 'x' : '-';
    permStr += (perms & QFileDevice::ReadOther) ? 'r' : '-';
    permStr += (perms & QFileDevice::WriteOther) ? 'w' : '-';
    permStr += (perms & QFileDevice::ExeOther) ? 'x' : '-';
    QVariantMap meta{
        {QStringLiteral("name"), e.name},
        {QStringLiteral("path"), e.path},
        {QStringLiteral("mime"), effectiveMime},
        {QStringLiteral("kind"), e.kind},
        {QStringLiteral("size"), e.size},
        {QStringLiteral("modified"), e.modified},
        {QStringLiteral("permissions"), permStr},
        {QStringLiteral("gpsHidden"), true},
    };
    if (effectiveMime.startsWith(QStringLiteral("image/")) && !e.isDir) {
        QImageReader reader(e.path);
        const QSize sz = reader.size();
        if (sz.isValid()) {
            meta.insert(QStringLiteral("width"), sz.width());
            meta.insert(QStringLiteral("height"), sz.height());
        }
        if (effectiveMime == QLatin1String("image/jpeg")) {
            const QVariantMap exif = parseJpegExif(e.path);
            for (auto it = exif.cbegin(); it != exif.cend(); ++it)
                meta.insert(it.key(), it.value());
        }
    } else if (!e.isDir && (e.kind == QLatin1String("executable") || effectiveMime.contains(QStringLiteral("executable"))
                            || effectiveMime.contains(QStringLiteral("sharedlib")))) {
        const QVariantMap elf = parseElfHeader(e.path);
        for (auto it = elf.cbegin(); it != elf.cend(); ++it)
            meta.insert(it.key(), it.value());
    }
    return meta;
}

QVariantMap Previewer::inspectMediaMetadata(const QString &path, const QString &mimeName) {
    QVariantMap meta;
    if (path.isEmpty() || QFileInfo(path).isDir())
        return meta;
    if (mimeName.startsWith(QLatin1String("image/"))) {
        QImageReader reader(path);
        const QSize sz = reader.size();
        if (sz.isValid())
            meta.insert(QStringLiteral("Dimensions"), QStringLiteral("%1 × %2").arg(sz.width()).arg(sz.height()));
        const QByteArray fmt = reader.format();
        if (!fmt.isEmpty())
            meta.insert(QStringLiteral("Format"), QString::fromLatin1(fmt).toUpper());
        if (mimeName == QLatin1String("image/jpeg")) {
            const QVariantMap exif = parseJpegExif(path);
            if (exif.contains(QStringLiteral("cameraMake")))
                meta.insert(QStringLiteral("Camera Make"), exif.value(QStringLiteral("cameraMake")));
            if (exif.contains(QStringLiteral("cameraModel")))
                meta.insert(QStringLiteral("Camera Model"), exif.value(QStringLiteral("cameraModel")));
            if (exif.contains(QStringLiteral("exifDate")))
                meta.insert(QStringLiteral("Taken"), exif.value(QStringLiteral("exifDate")));
            if (exif.value(QStringLiteral("hasGps")).toBool())
                meta.insert(QStringLiteral("GPS"), QObject::tr("Present (hidden by default)"));
        }
    } else if (mimeName.contains(QLatin1String("executable")) || mimeName.contains(QLatin1String("sharedlib"))) {
        const QVariantMap elf = parseElfHeader(path);
        for (auto it = elf.cbegin(); it != elf.cend(); ++it)
            meta.insert(it.key(), it.value());
    } else if (mimeName.startsWith(QLatin1String("audio/")) || mimeName.startsWith(QLatin1String("video/"))) {
        const QString ffprobe = QStandardPaths::findExecutable(QStringLiteral("ffprobe"));
        if (!ffprobe.isEmpty()) {
            QProcess p;
            p.start(ffprobe, {QStringLiteral("-v"), QStringLiteral("error"),
                              QStringLiteral("-show_entries"), QStringLiteral("format=duration:stream=codec_name,width,height"),
                              QStringLiteral("-of"), QStringLiteral("default=noprint_wrappers=1"),
                              path});
            if (p.waitForFinished(1500) && p.exitStatus() == QProcess::NormalExit && p.exitCode() == 0) {
                const QStringList lines = QString::fromUtf8(p.readAllStandardOutput()).split('\n', Qt::SkipEmptyParts);
                QStringList codecs;
                QString w, h;
                for (const QString &ln : lines) {
                    const QString k = ln.section('=', 0, 0);
                    const QString v = ln.section('=', 1);
                    if (k == QLatin1String("duration") && !v.isEmpty()) {
                        bool ok = false;
                        const double secs = v.toDouble(&ok);
                        if (ok && secs >= 0)
                            meta.insert(QStringLiteral("Duration"), QStringLiteral("%1 s").arg(QString::number(secs, 'f', 1)));
                    } else if (k == QLatin1String("codec_name") && !v.isEmpty() && !codecs.contains(v)) {
                        codecs << v;
                    } else if (k == QLatin1String("width") && !v.isEmpty()) {
                        w = v;
                    } else if (k == QLatin1String("height") && !v.isEmpty()) {
                        h = v;
                    }
                }
                if (!w.isEmpty() && !h.isEmpty())
                    meta.insert(QStringLiteral("Resolution"), w + QStringLiteral(" × ") + h);
                if (!codecs.isEmpty())
                    meta.insert(QStringLiteral("Codecs"), codecs.join(QStringLiteral(", ")));
            }
        }
    }
    return meta;
}

void Previewer::setIndex(int index, bool report) {
    m_index = index;
    const FolderModel::Entry e = m_entries.at(index);
    m_viewer = viewerFor(e.mime, e.isDir, e.extension);
    m_text.clear();
    m_encodingUsed.clear();
    m_readType.clear();
    m_archiveMembers.clear();
    m_archiveFolder.clear();
    m_archiveFilter.clear();
    m_archiveTruncated = false;
    m_archiveEncrypted = false;
    m_archiveError.clear();
    m_archiveStatus.clear();
    m_folderBreakdown.clear();
    m_meshData.clear();
    m_waveform.clear();
    m_videoThumbnails.clear();
    m_diskImageSummary.clear();
    if (!m_rawTempPath.isEmpty()) {
        QFile::remove(m_rawTempPath);
        m_rawTempPath.clear();
    }
    m_gpsRevealed = false;
    if (!m_archiveTempDir.isEmpty()) {
        QDir(m_archiveTempDir).removeRecursively();
        m_archiveTempDir.clear();
    }
    m_metadata = buildMetadata(e, e.mime);
    m_linkTarget = isInvalidLink(e) ? QFileInfo(e.path).readSymLink() : QString();
    m_readingText = false;
    emit archiveChanged();

    // A folder's count and first pictures, a text's opening part and an
    // archive's names are read off the UI thread: a big folder, or any file
    // on a slow mount, would hold up the window until they were in.
    const quint64 generation = ++*m_reading;
    const bool count = e.isDir && e.itemCount < 0;
    const bool isMesh = m_viewer == "mesh";
    const bool isOffice = m_viewer == "office";
    const bool isRaw = DocPreview::isRawExtension(e.extension);
    const bool isAudio = m_viewer == "audio";
    const bool isVideo = m_viewer == "video";
    const bool isIso = e.extension.compare(QLatin1String("iso"), Qt::CaseInsensitive) == 0
                       || e.mime == QLatin1String("application/x-cd-image")
                       || e.mime == QLatin1String("application/vnd.efi.iso");
    const bool text = m_viewer == "text" || m_viewer == "markdown" || m_viewer == "archive" || isOffice;
    // A file its extension could not name is named by what it holds, read with the rest and kept apart from the listing.
    const bool unnamed = e.mime == "application/octet-stream";
    if (count || text || unnamed || isMesh || isRaw || isAudio || isVideo || isIso) {
        // A file its name gave no type may turn out to be a long text.
        m_readingText = text || unnamed;
        struct LoadOut {
            FolderModel::Entry entry;
            QString read;
            QString encoding;
            ArchiveBrowser::ListResult archive;
            QVariantList breakdown;
            QVariantMap mesh;
            QVariantList waveform;
            QVariantList videoThumbs;
            QByteArray rawJpeg;
            QString isoSummary;
        };
        auto *watcher = new QFutureWatcher<LoadOut>(this);
        connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, generation, unnamed] {
            watcher->deleteLater();
            if (generation != *m_reading)
                return; // Stepped on to another item while this was read.
            const LoadOut out = watcher->result();
            if (unnamed)
                m_readType = out.entry.mime;
            else
                m_entries[m_index] = out.entry;
            m_text = out.read;
            m_encodingUsed = out.encoding;
            m_viewer = viewerFor(out.entry.mime, out.entry.isDir, out.entry.extension);
            m_metadata = buildMetadata(out.entry, out.entry.mime);
            if (!out.breakdown.isEmpty())
                m_folderBreakdown = out.breakdown;
            if (!out.mesh.isEmpty())
                m_meshData = out.mesh;
            if (!out.waveform.isEmpty())
                m_waveform = out.waveform;
            if (!out.videoThumbs.isEmpty())
                m_videoThumbnails = out.videoThumbs;
            if (!out.isoSummary.isEmpty()) {
                m_diskImageSummary = out.isoSummary;
                m_metadata.insert(QStringLiteral("diskImageSummary"), out.isoSummary);
            }
            if (!out.rawJpeg.isEmpty()) {
                QTemporaryFile tf(QDir::tempPath() + QStringLiteral("/stash-raw-XXXXXX.jpg"));
                tf.setAutoRemove(false);
                if (tf.open()) {
                    tf.write(out.rawJpeg);
                    m_rawTempPath = tf.fileName();
                    m_viewer = QStringLiteral("image");
                }
            }
            if (m_viewer == "archive") {
                m_archiveMembers = out.archive.members;
                m_archiveTruncated = out.archive.truncated;
                m_archiveEncrypted = out.archive.encrypted;
                m_archiveError = out.archive.error;
                emit archiveChanged();
            }
            m_readingText = false;
            // A ".txt" that turns out to be binary is shown as a plain file.
            if ((m_viewer == "text" || m_viewer == "markdown") && m_text.isEmpty() && out.entry.size > 0)
                m_viewer = "other";
            emit changed();
        });
        const bool showHidden = m_showHidden;
        watcher->setFuture(QtConcurrent::run([entry = e, showHidden, count,
                                              latest = m_reading, generation]() mutable {
            LoadOut out;
            out.entry = entry;
            const auto cancelled = [&] { return *latest != generation; };
            if (cancelled())
                return out;
            if (count) {
                FolderModel::summarize(out.entry, showHidden);
                out.breakdown = computeFolderBreakdown(out.entry.path, cancelled);
            }
            if (cancelled())
                return out;
            out.entry.mime = FolderModel::typeByContent(out.entry.path, out.entry.mime);
            if (cancelled())
                return out;
            const QString viewer = viewerFor(out.entry.mime, out.entry.isDir, out.entry.extension);
            if (viewer == "archive") {
                out.archive = ArchiveBrowser::listMembers(out.entry.path, 2000, cancelled);
                out.read = archiveNames(out.entry.path, 500, nullptr, cancelled);
                if (out.entry.extension.compare(QLatin1String("iso"), Qt::CaseInsensitive) == 0
                    || out.entry.mime == QLatin1String("application/x-cd-image")
                    || out.entry.mime == QLatin1String("application/vnd.efi.iso")) {
                    out.isoSummary = DocPreview::extractDiskImageSummary(out.entry.path);
                }
            } else if (viewer == "mesh") {
                out.mesh = DocPreview::parseMeshSummary(out.entry.path);
            } else if (viewer == "office") {
                out.read = DocPreview::extractOfficeText(out.entry.path, 128 * 1024);
                out.encoding = QStringLiteral("UTF-8");
            } else if (viewer == "audio") {
                out.waveform = DocPreview::extractAudioWaveform(out.entry.path, 64);
            } else if (viewer == "video") {
                out.videoThumbs = DocPreview::extractVideoThumbnails(out.entry.path, 4);
            } else if (viewer == "text" || viewer == "markdown") {
                const QString raw = readText(out.entry.path, 128 * 1024, &out.encoding);
                out.read = viewer == "markdown" ? markdownOpening(raw) : raw;
            }
            if (DocPreview::isRawExtension(out.entry.extension))
                out.rawJpeg = DocPreview::extractRawPreviewJpeg(out.entry.path);
            return out;
        }));
    }
    emit changed();
    emit listed();

    if (report && m_reporting)
        this->report(e.path);
}

QString Previewer::rawPreviewUrl() const {
    return m_rawTempPath.isEmpty() ? QString() : QUrl::fromLocalFile(m_rawTempPath).toString();
}

void Previewer::connectToStash(bool overStdio) {
    m_reporting = true;
    m_overStdio = overStdio;
    if (!overStdio)
        return;
    m_stdin = new QSocketNotifier(STDIN_FILENO, QSocketNotifier::Read, this);
    connect(m_stdin, &QSocketNotifier::activated, this, [this] {
        char buffer[4096];
        const ssize_t n = ::read(STDIN_FILENO, buffer, sizeof buffer);
        if (n <= 0) {
            // Stash went away; there's nothing left to follow.
            m_stdin->setEnabled(false);
            return;
        }
        m_pending.append(buffer, n);
        int newline;
        while ((newline = m_pending.indexOf('\n')) >= 0) {
            const QString line = QString::fromUtf8(m_pending.left(newline));
            m_pending.remove(0, newline + 1);
            receive(line);
        }
    });
}
