#include "terminalsession.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QSysInfo>
#include <QUrl>
#include <cerrno>
#include <csignal>
#include <cstdlib>
#include <fcntl.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

namespace {

constexpr int kMaxOutputChars = 64 * 1024;

} // namespace

TerminalSession::TerminalSession(QObject *parent) : QObject(parent) {
    loadConfig();
}

TerminalSession::~TerminalSession() {
    for (auto it = m_sessions.begin(); it != m_sessions.end(); ++it)
        closeSession(it.value());
    m_sessions.clear();
}

QString TerminalSession::configPath() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/stash/terminal.json");
}

void TerminalSession::loadConfig() {
    QFile f(configPath());
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject obj = QJsonDocument::fromJson(f.readAll()).object();
    m_enabled = obj.value(QStringLiteral("enabled")).toBool(false);
    m_followFolder = obj.value(QStringLiteral("followFolder")).toBool(false);
    m_syncFromShell = obj.value(QStringLiteral("syncFromShell")).toBool(false);
}

void TerminalSession::saveConfig() const {
    const QString path = configPath();
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile f(path);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        const QJsonObject obj{
            {QStringLiteral("enabled"), m_enabled},
            {QStringLiteral("followFolder"), m_followFolder},
            {QStringLiteral("syncFromShell"), m_syncFromShell},
        };
        f.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
        f.commit();
    }
}

void TerminalSession::setEnabled(bool on) {
    if (m_enabled == on)
        return;
    m_enabled = on;
    if (!on)
        m_open = false;
    saveConfig();
    emit enabledChanged();
    emit openChanged();
}

void TerminalSession::setOpen(bool on) {
    if (m_open == on)
        return;
    m_open = on && m_enabled;
    emit openChanged();
}

void TerminalSession::setFollowFolder(bool on) {
    if (m_followFolder == on)
        return;
    m_followFolder = on;
    saveConfig();
    emit syncChanged();
}

void TerminalSession::setSyncFromShell(bool on) {
    if (m_syncFromShell == on)
        return;
    m_syncFromShell = on;
    saveConfig();
    emit syncChanged();
}

QString TerminalSession::quotePath(const QString &path) {
    QString escaped = path;
    escaped.replace(QLatin1Char('\''), QStringLiteral("'\\''"));
    return QLatin1Char('\'') + escaped + QLatin1Char('\'');
}

QString TerminalSession::stripAnsi(const QString &raw) {
    static const QRegularExpression dcsRe(QStringLiteral("\\x1b[P_^X].*?(?:\\x07|\\x1b\\\\)"), QRegularExpression::DotMatchesEverythingOption);
    static const QRegularExpression oscRe(QStringLiteral("\\x1b\\][^\\x07\\x1b]*(?:\\x07|\\x1b\\\\)"));
    static const QRegularExpression csiRe(QStringLiteral("\\x1b\\[[0-9;?><=!]*[ -/]*[@-~]"));
    static const QRegularExpression escRe(QStringLiteral("\\x1b[@-Z\\\\-_]"));
    QString s = raw;
    s.remove(dcsRe);
    s.remove(oscRe);
    s.remove(csiRe);
    s.remove(escRe);
    // Apply CR (\r) and CSI erase-line (\x1b[K / \x1b[2K) cleanly before HTML conversion
    // so Fish/Readline prompt redraws don't repeat endlessly on the same line.
    QString lineBuf = s;
    static const QRegularExpression elRe(QStringLiteral("\\x1b\\[(?:0|1|2)?K"));
    lineBuf.remove(elRe);
    QStringList lines = lineBuf.split(QLatin1Char('\n'));
    for (QString &ln : lines) {
        const int cr = ln.lastIndexOf(QLatin1Char('\r'));
        if (cr >= 0 && cr + 1 < ln.size())
            ln = ln.mid(cr + 1);
        else
            ln.remove(QLatin1Char('\r'));
    }
    s = lines.join(QLatin1Char('\n'));
    return s;
}

QString TerminalSession::parseOsc7Directory(const QByteArray &raw) {
    const int idx = raw.lastIndexOf("\x1b]7;");
    if (idx < 0)
        return {};
    int end = raw.indexOf('\x07', idx + 4);
    const int st = raw.indexOf("\x1b\\", idx + 4);
    if (end < 0 || (st >= 0 && st < end))
        end = st;
    if (end < 0)
        return {};
    const QString uriStr = QString::fromUtf8(raw.mid(idx + 4, end - (idx + 4)));
    const QUrl url(uriStr);
    if (!url.isValid() || url.scheme() != QLatin1String("file"))
        return {};
    const QString host = url.host();
    if (!host.isEmpty() && host != QLatin1String("localhost") && host.compare(QSysInfo::machineHostName(), Qt::CaseInsensitive) != 0)
        return {};
    const QString local = QDir::cleanPath(url.path());
    // Treat shell-reported paths as untrusted: must exist as a local directory.
    if (local.isEmpty() || !local.startsWith(QLatin1Char('/')) || !QFileInfo(local).isDir())
        return {};
    return local;
}

QString TerminalSession::ansiToHtml(const QString &raw) {
    static const QRegularExpression dcsRe(QStringLiteral("\\x1b[P_^X].*?(?:\\x07|\\x1b\\\\)"), QRegularExpression::DotMatchesEverythingOption);
    static const QRegularExpression oscRe(QStringLiteral("\\x1b\\][^\\x07\\x1b]*(?:\\x07|\\x1b\\\\)"));
    static const QRegularExpression nonSgrCsiRe(QStringLiteral("\\x1b\\[[0-9;?><=!]*[ -/]*[@-ln-zA-Z~]"));
    static const QRegularExpression sgrRe(QStringLiteral("\\x1b\\[([0-9;]*)m"));
    static const QRegularExpression escRe(QStringLiteral("\\x1b[@-Z\\\\-_]"));
    QString s = raw;
    s.remove(dcsRe);
    s.remove(oscRe);
    s.remove(nonSgrCsiRe);
    s.remove(escRe);
    // Apply CR (\r) and CSI erase-line (\x1b[K / \x1b[2K) cleanly before HTML conversion
    // so Fish/Readline prompt redraws don't repeat endlessly on the same line.
    QString lineBuf = s;
    static const QRegularExpression elRe(QStringLiteral("\\x1b\\[(?:0|1|2)?K"));
    lineBuf.remove(elRe);
    QStringList lines = lineBuf.split(QLatin1Char('\n'));
    for (QString &ln : lines) {
        const int cr = ln.lastIndexOf(QLatin1Char('\r'));
        if (cr >= 0 && cr + 1 < ln.size())
            ln = ln.mid(cr + 1);
        else
            ln.remove(QLatin1Char('\r'));
    }
    s = lines.join(QLatin1Char('\n'));

    auto fgColor = [](int code) -> QString {
        switch (code) {
        case 30: return QStringLiteral("#3b3b3b");
        case 31: return QStringLiteral("#e06c75");
        case 32: return QStringLiteral("#98c379");
        case 33: return QStringLiteral("#e5c07b");
        case 34: return QStringLiteral("#61afef");
        case 35: return QStringLiteral("#c678dd");
        case 36: return QStringLiteral("#56b6c2");
        case 37: return QStringLiteral("#d0d0d0");
        case 90: return QStringLiteral("#7a7a7a");
        case 91: return QStringLiteral("#ff7b86");
        case 92: return QStringLiteral("#b5e890");
        case 93: return QStringLiteral("#ffd866");
        case 94: return QStringLiteral("#7dcfff");
        case 95: return QStringLiteral("#e0aaff");
        case 96: return QStringLiteral("#73daca");
        case 97: return QStringLiteral("#ffffff");
        default: return {};
        }
    };

    QString html;
    html.reserve(s.size() + 64);
    bool openSpan = false;
    QString color;
    bool bold = false;
    int pos = 0;
    for (auto it = sgrRe.globalMatch(s); it.hasNext();) {
        const auto m = it.next();
        html.append(s.mid(pos, m.capturedStart() - pos).toHtmlEscaped().replace(QLatin1Char('\n'), QStringLiteral("<br>")));
        pos = int(m.capturedEnd());
        const QStringList codes = m.captured(1).split(';', Qt::SkipEmptyParts);
        if (codes.isEmpty()) { color.clear(); bold = false; }
        for (const QString &cs : codes) {
            const int c = cs.toInt();
            if (c == 0) { color.clear(); bold = false; }
            else if (c == 1) bold = true;
            else if (c == 22) bold = false;
            else if (c == 39) color.clear();
            else {
                const QString mapped = fgColor(c);
                if (!mapped.isEmpty()) color = mapped;
            }
        }
        if (openSpan) { html.append(QStringLiteral("</span>")); openSpan = false; }
        if (!color.isEmpty() || bold) {
            html.append(QStringLiteral("<span style=\""));
            if (!color.isEmpty()) html.append(QStringLiteral("color:%1;").arg(color));
            if (bold) html.append(QStringLiteral("font-weight:bold;"));
            html.append(QStringLiteral("\">"));
            openSpan = true;
        }
    }
    html.append(s.mid(pos).toHtmlEscaped().replace(QLatin1Char('\n'), QStringLiteral("<br>")));
    if (openSpan) html.append(QStringLiteral("</span>"));
    return html;
}

QString TerminalSession::outputText() const {
    return m_sessions.value(m_activePageId).output;
}

QString TerminalSession::outputHtml() const {
    return m_sessions.value(m_activePageId).outputHtml;
}

bool TerminalSession::sessionRunning() const {
    const auto it = m_sessions.constFind(m_activePageId);
    return it != m_sessions.cend() && it->masterFd >= 0 && it->shellPid > 0;
}

bool TerminalSession::foregroundBusy() const {
    return hasForegroundProcess(m_activePageId);
}

bool TerminalSession::hasForegroundProcess(quint64 pageId) const {
    const auto it = m_sessions.constFind(pageId);
    if (it == m_sessions.cend() || it->masterFd < 0 || it->shellPid <= 0)
        return false;
    const pid_t fg = ::tcgetpgrp(it->masterFd);
    if (fg <= 0)
        return false;
    return fg != it->shellPid;
}

void TerminalSession::closeSession(Session &s) {
    if (s.notifier) {
        s.notifier->setEnabled(false);
        s.notifier->deleteLater();
        s.notifier = nullptr;
    }
    if (s.masterFd >= 0) {
        ::close(s.masterFd);
        s.masterFd = -1;
    }
    if (s.shellPid > 0) {
        ::kill(s.shellPid, SIGHUP);
        ::waitpid(s.shellPid, nullptr, WNOHANG);
        s.shellPid = -1;
    }
}

void TerminalSession::activateForPage(quint64 pageId, const QString &cwd) {
    m_activePageId = pageId;
    if (m_enabled && m_open && !m_sessions.contains(pageId))
        startForPage(pageId, cwd);
    emit activeChanged();
    emit outputChanged();
}

void TerminalSession::startForPage(quint64 pageId, const QString &cwd) {
    if (!m_enabled || pageId == 0)
        return;
    if (m_sessions.contains(pageId) && m_sessions[pageId].masterFd >= 0) {
        m_activePageId = pageId;
        emit activeChanged();
        emit outputChanged();
        return;
    }
    const QString startDir = (!cwd.isEmpty() && QFileInfo(cwd).isDir()) ? cwd : QDir::homePath();
    const int master = ::posix_openpt(O_RDWR | O_NOCTTY | O_CLOEXEC);
    if (master < 0 || ::grantpt(master) != 0 || ::unlockpt(master) != 0) {
        if (master >= 0)
            ::close(master);
        return;
    }
    char *slaveName = ::ptsname(master);
    if (!slaveName) {
        ::close(master);
        return;
    }
    const QByteArray slavePath(slaveName);
    const QByteArray shell = qEnvironmentVariable("SHELL", QStringLiteral("/bin/bash")).toLocal8Bit();
    const QByteArray dirBytes = QFile::encodeName(startDir);

    const pid_t pid = ::fork();
    if (pid < 0) {
        ::close(master);
        return;
    }
    if (pid == 0) {
        ::setsid();
        const int slave = ::open(slavePath.constData(), O_RDWR);
        if (slave < 0)
            _exit(127);
        ::ioctl(slave, TIOCSCTTY, 0);
        ::dup2(slave, STDIN_FILENO);
        ::dup2(slave, STDOUT_FILENO);
        ::dup2(slave, STDERR_FILENO);
        if (slave > STDERR_FILENO)
            ::close(slave);
        ::close(master);
        if (::chdir(dirBytes.constData()) != 0)
            (void)::chdir("/");
        ::setenv("TERM", "dumb", 1);
        char *argv[] = {const_cast<char *>(shell.constData()), nullptr};
        ::execvp(shell.constData(), argv);
        _exit(127);
    }

    ::fcntl(master, F_SETFL, ::fcntl(master, F_GETFL) | O_NONBLOCK);
    struct winsize ws {};
    ws.ws_row = 20;
    ws.ws_col = 100;
    ::ioctl(master, TIOCSWINSZ, &ws);

    Session s;
    s.masterFd = master;
    s.shellPid = pid;
    s.lastSentDir = startDir;
    s.lastSentAt = QDateTime::currentDateTime();
    s.notifier = new QSocketNotifier(master, QSocketNotifier::Read, this);
    connect(s.notifier, &QSocketNotifier::activated, this, [this, pageId] { handleReadable(pageId); });
    m_sessions.insert(pageId, s);
    m_activePageId = pageId;
    emit activeChanged();
    emit outputChanged();
}

void TerminalSession::stopForPage(quint64 pageId) {
    auto it = m_sessions.find(pageId);
    if (it == m_sessions.end())
        return;
    closeSession(it.value());
    m_sessions.erase(it);
    if (m_activePageId == pageId) {
        emit activeChanged();
        emit outputChanged();
    }
}

void TerminalSession::handleReadable(quint64 pageId) {
    auto it = m_sessions.find(pageId);
    if (it == m_sessions.end() || it->masterFd < 0)
        return;
    char buf[4096];
    QByteArray chunk;
    for (;;) {
        const ssize_t n = ::read(it->masterFd, buf, sizeof(buf));
        if (n > 0)
            chunk.append(buf, int(n));
        else if (n == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR)) {
            if (n == 0 || errno == EIO) {
                closeSession(it.value());
                if (pageId == m_activePageId)
                    emit activeChanged();
                return;
            }
            break;
        } else {
            break;
        }
    }
    if (chunk.isEmpty())
        return;

    if (m_syncFromShell) {
        const QString reported = parseOsc7Directory(chunk);
        if (!reported.isEmpty()) {
            const bool loopGuard = (reported == it->lastSentDir)
                                   && it->lastSentAt.isValid()
                                   && it->lastSentAt.msecsTo(QDateTime::currentDateTime()) < 1500;
            if (!loopGuard)
                emit shellDirectoryChanged(pageId, reported);
        }
    }

    const QString rawChunk = QString::fromUtf8(chunk);
    it->output.append(stripAnsi(rawChunk));
    it->outputHtml.append(ansiToHtml(rawChunk));
    if (it->output.size() > kMaxOutputChars)
        it->output = it->output.right(kMaxOutputChars);
    if (it->outputHtml.size() > kMaxOutputChars * 2)
        it->outputHtml = it->outputHtml.right(kMaxOutputChars * 2);
    if (pageId == m_activePageId)
        emit outputChanged();
}

void TerminalSession::writeRaw(quint64 pageId, const QByteArray &bytes) {
    auto it = m_sessions.find(pageId);
    if (it == m_sessions.end() || it->masterFd < 0 || bytes.isEmpty())
        return;
    const char *ptr = bytes.constData();
    ssize_t left = bytes.size();
    while (left > 0) {
        const ssize_t n = ::write(it->masterFd, ptr, size_t(left));
        if (n > 0) {
            ptr += n;
            left -= n;
        } else if (n < 0 && errno == EINTR) {
            continue;
        } else {
            break;
        }
    }
}

void TerminalSession::sendInput(const QString &text) {
    writeRaw(m_activePageId, text.toUtf8());
}

void TerminalSession::sendLine(const QString &line) {
    writeRaw(m_activePageId, (line + QLatin1Char('\n')).toUtf8());
}

void TerminalSession::sendInterrupt() {
    writeRaw(m_activePageId, QByteArray("\x03"));
}

void TerminalSession::insertQuotedPaths(const QStringList &paths) {
    if (paths.isEmpty())
        return;
    QStringList quoted;
    quoted.reserve(paths.size());
    for (const QString &p : paths)
        quoted.append(quotePath(p));
    // Intentionally NO trailing newline: inserts quoted paths without executing.
    writeRaw(m_activePageId, (quoted.join(QLatin1Char(' ')) + QLatin1Char(' ')).toUtf8());
}

void TerminalSession::followDirectory(quint64 pageId, const QString &dir) {
    if (!m_followFolder || dir.isEmpty() || !dir.startsWith(QLatin1Char('/')) || !QFileInfo(dir).isDir())
        return;
    auto it = m_sessions.find(pageId);
    if (it == m_sessions.end() || it->masterFd < 0)
        return;
    // Never inject a cd command into an active foreground program.
    if (hasForegroundProcess(pageId))
        return;
    const QString clean = QDir::cleanPath(dir);
    if (it->lastSentDir == clean)
        return;
    it->lastSentDir = clean;
    it->lastSentAt = QDateTime::currentDateTime();
    writeRaw(pageId, QStringLiteral("cd -- %1\n").arg(quotePath(clean)).toUtf8());
}

void TerminalSession::clearOutput() {
    auto it = m_sessions.find(m_activePageId);
    if (it == m_sessions.end())
        return;
    it->output.clear();
    it->outputHtml.clear();
    emit outputChanged();
}
