#include "gitprovider.h"

#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcessEnvironment>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <algorithm>

namespace {

constexpr int kMaxStatusBytes = 512 * 1024;
constexpr int kMaxDiffBytes = 256 * 1024;

QProcessEnvironment safeGitEnv() {
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("GIT_OPTIONAL_LOCKS"), QStringLiteral("0"));
    env.insert(QStringLiteral("GIT_TERMINAL_PROMPT"), QStringLiteral("0"));
    env.insert(QStringLiteral("GIT_PAGER"), QStringLiteral("cat"));
    return env;
}

QStringList safeGitBaseArgs(const QString &repoRoot) {
    return {
        QStringLiteral("--no-optional-locks"),
        QStringLiteral("-c"), QStringLiteral("core.fsmonitor=false"),
        QStringLiteral("-c"), QStringLiteral("core.hooksPath=/dev/null"),
        QStringLiteral("-c"), QStringLiteral("protocol.file.allow=never"),
        QStringLiteral("-C"), repoRoot,
    };
}

QString classifyXY(char x, char y) {
    if (x == '?' && y == '?') return QStringLiteral("untracked");
    if (x == '!' && y == '!') return QStringLiteral("ignored");
    if (x == 'U' || y == 'U' || (x == 'A' && y == 'A') || (x == 'D' && y == 'D'))
        return QStringLiteral("conflict");
    if (x == 'D' || y == 'D') return QStringLiteral("deleted");
    if (x == 'A') return QStringLiteral("added");
    if (x == 'M' || y == 'M' || x == 'R' || x == 'C' || x == 'T' || y == 'T')
        return QStringLiteral("modified");
    return {};
}

} // namespace

GitProvider::GitProvider(QObject *parent)
    : QObject(parent),
      m_gitExe(QStandardPaths::findExecutable(QStringLiteral("git"))) {
    loadConfig();
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(120);
    connect(&m_debounce, &QTimer::timeout, this, [this] {
        if (!m_pendingFolder.isEmpty())
            runQuery(m_pendingFolder);
    });
    // Event-driven watcher on .git/HEAD and .git/index (only attached when enabled, 15.2).
    connect(&m_repoWatcher, &QFileSystemWatcher::fileChanged, this, [this](const QString &) {
        if (m_enabled && !m_pendingFolder.isEmpty())
            m_debounce.start();
    });
}

GitProvider::~GitProvider() {
    cancelPending();
}

QString GitProvider::configPath() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/stash/git.json");
}

void GitProvider::loadConfig() {
    QFile f(configPath());
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject obj = QJsonDocument::fromJson(f.readAll()).object();
    m_enabled = obj.value(QStringLiteral("enabled")).toBool(false);
}

void GitProvider::saveConfig() const {
    const QString path = configPath();
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile f(path);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        const QJsonObject obj{{QStringLiteral("enabled"), m_enabled}};
        f.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
        f.commit();
    }
}

void GitProvider::setEnabled(bool on) {
    if (m_enabled == on)
        return;
    m_enabled = on;
    saveConfig();
    if (!on) {
        cancelPending();
        updateRepoWatcher({});
        m_currentRepo = {};
        m_cache.clear();
        m_diffText.clear();
        m_diffTruncated = false;
        ++m_revision;
        emit statusChanged();
        emit diffChanged();
    } else if (!m_pendingFolder.isEmpty()) {
        refreshNow(m_pendingFolder);
    }
    emit enabledChanged();
}

bool GitProvider::isRemoteFsPath(const QString &path) {
    if (path.isEmpty() || !path.startsWith(QLatin1Char('/')))
        return true;
    return path.contains(QLatin1String("/gvfs/"))
           || path.startsWith(QLatin1String("/net/"))
           || path.startsWith(QLatin1String("/mnt/ssh"))
           || path.startsWith(QLatin1String("/run/user/")) && path.contains(QLatin1String("/gvfs"));
}

QString GitProvider::findRepoRoot(const QString &path, bool *isWorktree) {
    if (isWorktree)
        *isWorktree = false;
    if (isRemoteFsPath(path))
        return {};
    QDir dir(QDir::cleanPath(path));
    if (!dir.exists())
        return {};
    for (int depth = 0; depth < 64; ++depth) {
        const QString dotGit = dir.filePath(QStringLiteral(".git"));
        QFileInfo fi(dotGit);
        if (fi.exists()) {
            if (isWorktree)
                *isWorktree = fi.isFile(); // Linked worktrees/submodules use a `.git` file.
            return QDir::cleanPath(dir.absolutePath());
        }
        if (!dir.cdUp())
            break;
    }
    return {};
}

QString GitProvider::sanitizeRemoteUrl(const QString &raw) {
    QString s = raw.trimmed();
    if (s.isEmpty())
        return {};
    // Convert SCP-style SSH URL: git@host:owner/repo.git -> https://host/owner/repo
    if (!s.contains(QLatin1String("://"))) {
        const int at = s.indexOf(QLatin1Char('@'));
        const int colon = s.indexOf(QLatin1Char(':'), at + 1);
        if (at >= 0 && colon > at + 1) {
            const QString host = s.mid(at + 1, colon - at - 1);
            QString path = s.mid(colon + 1);
            if (path.endsWith(QLatin1String(".git")))
                path.chop(4);
            s = QStringLiteral("https://%1/%2").arg(host, path);
        } else {
            return {};
        }
    }
    QUrl url(s);
    if (!url.isValid())
        return {};
    const QString scheme = url.scheme().toLower();
    if (scheme == QLatin1String("ssh") || scheme == QLatin1String("git")) {
        url.setScheme(QStringLiteral("https"));
        url.setPort(-1);
    } else if (scheme != QLatin1String("http") && scheme != QLatin1String("https")) {
        return {};
    }
    // Strip embedded credentials (user:pass@).
    url.setUserInfo({});
    QString path = url.path();
    if (path.endsWith(QLatin1String(".git")))
        path.chop(4);
    url.setPath(path);
    return url.toString();
}

GitProvider::ParsedStatus GitProvider::parsePorcelainZ(const QByteArray &data) {
    ParsedStatus out;
    const QList<QByteArray> records = data.split('\0');
    for (const QByteArray &rec : records) {
        if (rec.size() < 3)
            continue;
        if (rec.startsWith("## ")) {
            const QString header = QString::fromUtf8(rec.mid(3));
            if (header.startsWith(QLatin1String("No commits yet on "))) {
                out.unborn = true;
                out.branch = header.mid(QStringLiteral("No commits yet on ").size()).section(QStringLiteral("..."), 0, 0);
            } else if (header.startsWith(QLatin1String("HEAD (no branch)"))) {
                out.detached = true;
                out.branch = QStringLiteral("HEAD (detached)");
            } else {
                out.branch = header.section(QStringLiteral("..."), 0, 0).section(QLatin1Char(' '), 0, 0);
            }
            continue;
        }
        if (rec.size() < 4 || rec[2] != ' ')
            continue;
        const QString state = classifyXY(rec[0], rec[1]);
        if (state.isEmpty())
            continue;
        QString relPath = QString::fromUtf8(rec.mid(3));
        if (relPath.endsWith(QLatin1Char('/')))
            relPath.chop(1);
        out.states.insert(relPath, state);
    }
    return out;
}

void GitProvider::cancelPending() {
    m_debounce.stop();
    ++m_generation;
    for (QPointer<QProcess> *p : {&m_statusProc, &m_diffProc, &m_remoteProc}) {
        if (*p) {
            (*p)->disconnect(this);
            (*p)->kill();
            (*p)->waitForFinished(200);
            (*p)->deleteLater();
            *p = nullptr;
        }
    }
    if (m_loading) {
        m_loading = false;
        emit loadingChanged();
    }
}

void GitProvider::watchFolder(const QString &folder) {
    m_pendingFolder = folder;
    if (!m_enabled || m_gitExe.isEmpty())
        return;
    m_debounce.start();
}

void GitProvider::refreshNow(const QString &folder) {
    m_pendingFolder = folder;
    if (!m_enabled || m_gitExe.isEmpty())
        return;
    m_debounce.stop();
    runQuery(folder);
}

void GitProvider::runQuery(const QString &folder) {
    cancelPending();
    bool isWorktree = false;
    const QString root = findRepoRoot(folder, &isWorktree);
    if (root.isEmpty()) {
        updateRepoWatcher({});
        m_currentRepo = {};
        m_lastError.clear();
        ++m_revision;
        emit statusChanged();
        return;
    }
    updateRepoWatcher(root);

    const quint64 gen = ++m_generation;
    m_loading = true;
    emit loadingChanged();

    auto *proc = new QProcess(this);
    m_statusProc = proc;
    proc->setProcessEnvironment(safeGitEnv());
    auto buf = std::make_shared<QByteArray>();
    auto truncated = std::make_shared<bool>(false);
    connect(proc, &QProcess::readyReadStandardOutput, this, [proc, buf, truncated] {
        if (buf->size() < kMaxStatusBytes) {
            const QByteArray chunk = proc->readAllStandardOutput();
            const int take = qMin(chunk.size(), kMaxStatusBytes - int(buf->size()));
            buf->append(chunk.left(take));
            if (take < chunk.size())
                *truncated = true;
        } else {
            proc->readAllStandardOutput();
            *truncated = true;
        }
    });
    connect(proc, qOverload<int, QProcess::ExitStatus>(&QProcess::finished), this,
            [this, proc, gen, root, isWorktree, buf](int code, QProcess::ExitStatus status) {
        proc->deleteLater();
        if (gen != m_generation)
            return;
        m_statusProc = nullptr;
        m_loading = false;
        emit loadingChanged();
        if (status != QProcess::NormalExit || code != 0) {
            m_lastError = QString::fromUtf8(proc->readAllStandardError()).trimmed();
            emit statusChanged();
            return;
        }
        const ParsedStatus parsed = parsePorcelainZ(*buf);
        RepoCache entry;
        entry.root = root;
        entry.branch = parsed.branch;
        entry.detached = parsed.detached;
        entry.unborn = parsed.unborn;
        entry.worktree = isWorktree;
        entry.states = parsed.states;
        entry.remoteUrl = m_cache.value(root).remoteUrl;
        m_cache.insert(root, entry);
        m_currentRepo = entry;
        m_lastError.clear();
        ++m_revision;
        emit statusChanged();
        queryRemote(root, gen);
    });
    QStringList args = safeGitBaseArgs(root);
    args << QStringLiteral("status")
         << QStringLiteral("--porcelain=v1")
         << QStringLiteral("-z")
         << QStringLiteral("-b")
         << QStringLiteral("--no-renames")
         << QStringLiteral("--ignore-submodules=all")
         << QStringLiteral("--untracked-files=normal")
         << QStringLiteral("--ignored=matching");
    proc->start(m_gitExe, args);
}

void GitProvider::queryRemote(const QString &repoRoot, quint64 gen) {
    auto *proc = new QProcess(this);
    m_remoteProc = proc;
    proc->setProcessEnvironment(safeGitEnv());
    connect(proc, qOverload<int, QProcess::ExitStatus>(&QProcess::finished), this,
            [this, proc, gen, repoRoot](int code, QProcess::ExitStatus status) {
        proc->deleteLater();
        if (gen != m_generation)
            return;
        m_remoteProc = nullptr;
        if (status == QProcess::NormalExit && code == 0) {
            const QString sanitized = sanitizeRemoteUrl(QString::fromUtf8(proc->readAllStandardOutput()));
            if (m_cache.contains(repoRoot)) {
                m_cache[repoRoot].remoteUrl = sanitized;
                if (m_currentRepo.root == repoRoot) {
                    m_currentRepo.remoteUrl = sanitized;
                    emit statusChanged();
                }
            }
        }
    });
    QStringList args = safeGitBaseArgs(repoRoot);
    args << QStringLiteral("config") << QStringLiteral("--get") << QStringLiteral("remote.origin.url");
    proc->start(m_gitExe, args);
}

void GitProvider::updateRepoWatcher(const QString &repoRoot) {
    if (m_watchedRepo == repoRoot)
        return;
    const QStringList existing = m_repoWatcher.files();
    if (!existing.isEmpty())
        m_repoWatcher.removePaths(existing);
    m_watchedRepo = repoRoot;
    if (!m_enabled || repoRoot.isEmpty() || isRemoteFsPath(repoRoot))
        return;
    QStringList watch;
    for (const QString &rel : {QStringLiteral(".git/HEAD"), QStringLiteral(".git/index")}) {
        const QString full = repoRoot + QLatin1Char('/') + rel;
        if (QFileInfo(full).isFile())
            watch << full;
    }
    if (!watch.isEmpty())
        m_repoWatcher.addPaths(watch);
}

QVariantList GitProvider::statusEntries(bool includeIgnored) const {
    QVariantList out;
    if (!m_enabled || m_currentRepo.root.isEmpty())
        return out;
    auto rank = [](const QString &st) {
        if (st == QLatin1String("conflict")) return 0;
        if (st == QLatin1String("modified")) return 1;
        if (st == QLatin1String("added")) return 2;
        if (st == QLatin1String("deleted")) return 3;
        if (st == QLatin1String("untracked")) return 4;
        return 5;
    };
    for (auto it = m_currentRepo.states.cbegin(); it != m_currentRepo.states.cend(); ++it) {
        if (!includeIgnored && it.value() == QLatin1String("ignored"))
            continue;
        out.append(QVariantMap{
            {QStringLiteral("relPath"), it.key()},
            {QStringLiteral("path"), m_currentRepo.root + QLatin1Char('/') + it.key()},
            {QStringLiteral("state"), it.value()},
            {QStringLiteral("rank"), rank(it.value())},
        });
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        const QVariantMap ma = a.toMap(), mb = b.toMap();
        const int ra = ma.value(QStringLiteral("rank")).toInt();
        const int rb = mb.value(QStringLiteral("rank")).toInt();
        if (ra != rb) return ra < rb;
        return ma.value(QStringLiteral("relPath")).toString() < mb.value(QStringLiteral("relPath")).toString();
    });
    return out;
}

QString GitProvider::statusFor(const QString &path) const {
    if (!m_enabled || m_currentRepo.root.isEmpty() || path.isEmpty())
        return {};
    const QString rel = QDir(m_currentRepo.root).relativeFilePath(QDir::cleanPath(path));
    if (rel.startsWith(QLatin1String("..")))
        return {};
    return m_currentRepo.states.value(rel);
}

QString GitProvider::repoRelativePath(const QString &path) const {
    if (m_currentRepo.root.isEmpty() || path.isEmpty())
        return {};
    const QString rel = QDir(m_currentRepo.root).relativeFilePath(QDir::cleanPath(path));
    return rel.startsWith(QLatin1String("..")) ? QString() : rel;
}

void GitProvider::loadDiff(const QString &path) {
    if (m_diffProc) {
        m_diffProc->disconnect(this);
        m_diffProc->kill();
        m_diffProc->waitForFinished(150);
        m_diffProc->deleteLater();
        m_diffProc = nullptr;
    }
    m_diffText.clear();
    m_diffTruncated = false;
    emit diffChanged();
    if (m_gitExe.isEmpty() || m_currentRepo.root.isEmpty())
        return;
    const QString rel = path.isEmpty() ? QString() : repoRelativePath(path);
    auto *proc = new QProcess(this);
    m_diffProc = proc;
    proc->setProcessEnvironment(safeGitEnv());
    auto buf = std::make_shared<QByteArray>();
    auto trunc = std::make_shared<bool>(false);
    connect(proc, &QProcess::readyReadStandardOutput, this, [proc, buf, trunc] {
        const QByteArray chunk = proc->readAllStandardOutput();
        if (buf->size() < kMaxDiffBytes) {
            const int take = qMin(chunk.size(), kMaxDiffBytes - int(buf->size()));
            buf->append(chunk.left(take));
            if (take < chunk.size())
                *trunc = true;
        } else {
            *trunc = true;
        }
    });
    connect(proc, qOverload<int, QProcess::ExitStatus>(&QProcess::finished), this,
            [this, proc, buf, trunc](int, QProcess::ExitStatus) {
        proc->deleteLater();
        if (m_diffProc == proc)
            m_diffProc = nullptr;
        m_diffText = QString::fromUtf8(*buf);
        m_diffTruncated = *trunc;
        if (m_diffText.isEmpty())
            m_diffText = tr("No tracked diff output.");
        emit diffChanged();
    });
    QStringList args = safeGitBaseArgs(m_currentRepo.root);
    args << QStringLiteral("diff")
         << QStringLiteral("--no-ext-diff")
         << QStringLiteral("--no-textconv")
         << QStringLiteral("--no-color");
    if (!rel.isEmpty() && rel != QLatin1String("."))
        args << QStringLiteral("--") << rel;
    proc->start(m_gitExe, args);
}

void GitProvider::initRepo(const QString &folder) {
    if (m_gitExe.isEmpty() || folder.isEmpty() || isRemoteFsPath(folder))
        return;
    QProcess proc;
    proc.setProcessEnvironment(safeGitEnv());
    proc.start(m_gitExe, {QStringLiteral("init"), QStringLiteral("--"), folder});
    if (proc.waitForFinished(5000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0) {
        emit repoInitialized(folder);
        if (m_enabled)
            refreshNow(folder);
    } else {
        m_lastError = QString::fromUtf8(proc.readAllStandardError()).trimmed();
        emit statusChanged();
    }
}

bool GitProvider::openInEditor(const QString &path) const {
    if (path.isEmpty() || !QFileInfo::exists(path))
        return false;
    const QString ed = qEnvironmentVariable("VISUAL", qEnvironmentVariable("EDITOR"));
    if (!ed.isEmpty()) {
        const QString exe = QStandardPaths::findExecutable(ed.section(QLatin1Char(' '), 0, 0));
        if (!exe.isEmpty())
            return QProcess::startDetached(exe, {path});
    }
    return QDesktopServices::openUrl(QUrl::fromLocalFile(path));
}

bool GitProvider::openRemoteUrl() const {
    if (m_currentRepo.remoteUrl.isEmpty())
        return false;
    const QUrl url(m_currentRepo.remoteUrl);
    if (url.scheme() != QLatin1String("http") && url.scheme() != QLatin1String("https"))
        return false;
    return QDesktopServices::openUrl(url);
}
