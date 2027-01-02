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

#ifdef STASH_HAVE_LIBVTERM
#include <vterm.h>
#endif

namespace {

constexpr int kMaxOutputChars = 64 * 1024;

QString cleanCrEl(const QString &raw) {
    static const QRegularExpression elRe(QStringLiteral("\\x1b\\[(?:0|1|2)?K"));
    QString lineBuf = raw;
    lineBuf.remove(elRe);
    QStringList lines = lineBuf.split(QLatin1Char('\n'));
    for (QString &ln : lines) {
        const int cr = ln.lastIndexOf(QLatin1Char('\r'));
        if (cr >= 0 && cr + 1 < ln.size())
            ln = ln.mid(cr + 1);
        else
            ln.remove(QLatin1Char('\r'));
    }
    return lines.join(QLatin1Char('\n'));
}

#ifdef STASH_HAVE_LIBVTERM
static int vtDamage(VTermRect, void *) { return 0; }
static int vtMoveCursor(VTermPos, VTermPos, int, void *) { return 0; }
static int vtSetTermProp(VTermProp, VTermValue *, void *) { return 0; }
static int vtBell(void *) { return 0; }
static int vtResize(int, int, void *) { return 0; }
static int vtPushLine(int, const VTermScreenCell *, void *) { return 0; }
static int vtPopLine(int, VTermScreenCell *, void *) { return 0; }

static const VTermScreenCallbacks kVtCallbacks = {
    vtDamage,
    nullptr,
    vtMoveCursor,
    vtSetTermProp,
    vtBell,
    vtResize,
    vtPushLine,
    vtPopLine,
};

QString colorToHex(VTermScreen *screen, VTermColor c) {
    if (VTERM_COLOR_IS_DEFAULT_FG(&c) || VTERM_COLOR_IS_DEFAULT_BG(&c))
        return {};
    if (VTERM_COLOR_IS_INDEXED(&c))
        vterm_screen_convert_color_to_rgb(screen, &c);
    if (VTERM_COLOR_IS_RGB(&c)) {
        return QStringLiteral("#%1%2%3")
            .arg(c.rgb.red, 2, 16, QLatin1Char('0'))
            .arg(c.rgb.green, 2, 16, QLatin1Char('0'))
            .arg(c.rgb.blue, 2, 16, QLatin1Char('0'));
    }
    return {};
}
#endif

} // namespace

TerminalSession::TerminalSession(QObject *parent) : QObject(parent) {
    loadConfig();
}

TerminalSession::~TerminalSession() {
    for (auto it = m_sessions.begin(); it != m_sessions.end(); ++it)
        closeSession(it.value());
    m_sessions.clear();
}

bool TerminalSession::usingVterm() const {
#ifdef STASH_HAVE_LIBVTERM
    return true;
#else
    return false;
#endif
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
    return cleanCrEl(s);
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
    s = cleanCrEl(s);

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
    if (local.isEmpty() || !local.startsWith(QLatin1Char('/')) || !QFileInfo(local).isDir())
        return {};
    return local;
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
    return fg > 0 && fg != it->shellPid;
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
#ifdef STASH_HAVE_LIBVTERM
    if (s.vterm) {
        vterm_free(s.vterm);
        s.vterm = nullptr;
        s.screen = nullptr;
    }
#endif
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
#ifdef STASH_HAVE_LIBVTERM
        ::setenv("TERM", "xterm-256color", 1);
#else
        ::setenv("TERM", "dumb", 1);
#endif
        char *argv[] = {const_cast<char *>(shell.constData()), nullptr};
        ::execvp(shell.constData(), argv);
        _exit(127);
    }

    ::fcntl(master, F_SETFL, ::fcntl(master, F_GETFL) | O_NONBLOCK);
    Session s;
    s.masterFd = master;
    s.shellPid = pid;
    s.rows = 12;
    s.cols = 100;
    s.lastSentDir = startDir;
    s.lastSentAt = QDateTime::currentDateTime();
    struct winsize ws {};
    ws.ws_row = static_cast<unsigned short>(s.rows);
    ws.ws_col = static_cast<unsigned short>(s.cols);
    ::ioctl(master, TIOCSWINSZ, &ws);
#ifdef STASH_HAVE_LIBVTERM
    s.vterm = vterm_new(s.rows, s.cols);
    vterm_set_utf8(s.vterm, 1);
    s.screen = vterm_obtain_screen(s.vterm);
    vterm_screen_set_callbacks(s.screen, &kVtCallbacks, nullptr);
    vterm_screen_enable_altscreen(s.screen, 1);
    vterm_screen_reset(s.screen, 1);
#endif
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

void TerminalSession::flushVtermOutput(Session &s) {
#ifdef STASH_HAVE_LIBVTERM
    if (!s.vterm || s.masterFd < 0)
        return;
    char outBuf[512];
    size_t n = 0;
    while ((n = vterm_output_read(s.vterm, outBuf, sizeof(outBuf))) > 0) {
        size_t off = 0;
        while (off < n) {
            const ssize_t w = ::write(s.masterFd, outBuf + off, n - off);
            if (w > 0) off += size_t(w);
            else if (w < 0 && errno == EINTR) continue;
            else break;
        }
    }
#else
    Q_UNUSED(s);
#endif
}

void TerminalSession::renderVterm(Session &s) {
#ifdef STASH_HAVE_LIBVTERM
    if (!s.vterm || !s.screen)
        return;
    VTermPos cursorPos{};
    vterm_state_get_cursorpos(vterm_obtain_state(s.vterm), &cursorPos);

    QString plain;
    QString html;
    html.reserve(s.rows * s.cols * 2);
    plain.reserve(s.rows * s.cols);
    int lastNonEmptyRow = 0;
    QStringList plainRows;
    QStringList htmlRows;
    for (int r = 0; r < s.rows; ++r) {
        QString pRow;
        QString hRow;
        QString curStyle;
        bool openSpan = false;
        int rowLast = -1;
        for (int c = 0; c < s.cols; ++c) {
            VTermScreenCell cell{};
            VTermPos pos{r, c};
            vterm_screen_get_cell(s.screen, pos, &cell);
            const bool isCursor = (r == cursorPos.row && c == cursorPos.col);
            QString ch;
            if (cell.chars[0] == 0) {
                ch = QLatin1Char(' ');
            } else {
                for (int k = 0; k < VTERM_MAX_CHARS_PER_CELL && cell.chars[k] != 0; ++k)
                    ch.append(QString::fromUcs4(reinterpret_cast<const char32_t *>(&cell.chars[k]), 1));
                rowLast = c;
            }
            if (isCursor)
                rowLast = qMax(rowLast, c);
            pRow.append(ch);

            QString fg = colorToHex(s.screen, cell.fg);
            QString bg = colorToHex(s.screen, cell.bg);
            if (cell.attrs.reverse || isCursor) {
                if (isCursor) {
                    fg = QStringLiteral("#111111");
                    bg = QStringLiteral("#f5c542");
                } else {
                    std::swap(fg, bg);
                }
            }
            QString style;
            if (!fg.isEmpty()) style += QStringLiteral("color:%1;").arg(fg);
            if (!bg.isEmpty()) style += QStringLiteral("background-color:%1;").arg(bg);
            if (cell.attrs.bold) style += QStringLiteral("font-weight:bold;");
            if (cell.attrs.underline) style += QStringLiteral("text-decoration:underline;");
            if (style != curStyle) {
                if (openSpan) { hRow.append(QStringLiteral("</span>")); openSpan = false; }
                if (!style.isEmpty()) {
                    hRow.append(QStringLiteral("<span style=\"%1\">").arg(style));
                    openSpan = true;
                }
                curStyle = style;
            }
            const QString esc = ch.toHtmlEscaped();
            hRow.append(esc == QLatin1String(" ") ? QStringLiteral("&nbsp;") : esc);
            if (cell.width > 1)
                c += cell.width - 1;
        }
        if (openSpan)
            hRow.append(QStringLiteral("</span>"));
        if (rowLast >= 0)
            lastNonEmptyRow = r;
        plainRows.append(pRow.trimmed());
        htmlRows.append(hRow);
    }
    plainRows = plainRows.mid(0, lastNonEmptyRow + 1);
    htmlRows = htmlRows.mid(0, lastNonEmptyRow + 1);
    s.output = plainRows.join(QLatin1Char('\n'));
    s.outputHtml = htmlRows.join(QStringLiteral("<br>"));
#else
    Q_UNUSED(s);
#endif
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

#ifdef STASH_HAVE_LIBVTERM
    if (it->vterm) {
        vterm_input_write(it->vterm, chunk.constData(), size_t(chunk.size()));
        vterm_screen_flush_damage(it->screen);
        flushVtermOutput(it.value());
        renderVterm(it.value());
        if (pageId == m_activePageId)
            emit outputChanged();
        return;
    }
#endif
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

void TerminalSession::sendKey(int qtKey, int qtModifiers, const QString &text) {
#ifdef STASH_HAVE_LIBVTERM
    auto it = m_sessions.find(m_activePageId);
    if (it == m_sessions.end() || !it->vterm || it->masterFd < 0)
        return;
    VTermModifier mod = VTERM_MOD_NONE;
    if (qtModifiers & Qt::ShiftModifier) mod = VTermModifier(mod | VTERM_MOD_SHIFT);
    if (qtModifiers & Qt::AltModifier) mod = VTermModifier(mod | VTERM_MOD_ALT);
    if (qtModifiers & Qt::ControlModifier) mod = VTermModifier(mod | VTERM_MOD_CTRL);

    switch (qtKey) {
    case Qt::Key_Return:
    case Qt::Key_Enter: vterm_keyboard_key(it->vterm, VTERM_KEY_ENTER, mod); break;
    case Qt::Key_Backspace: vterm_keyboard_key(it->vterm, VTERM_KEY_BACKSPACE, mod); break;
    case Qt::Key_Tab:
    case Qt::Key_Backtab: vterm_keyboard_key(it->vterm, VTERM_KEY_TAB, mod); break;
    case Qt::Key_Escape: vterm_keyboard_key(it->vterm, VTERM_KEY_ESCAPE, mod); break;
    case Qt::Key_Up: vterm_keyboard_key(it->vterm, VTERM_KEY_UP, mod); break;
    case Qt::Key_Down: vterm_keyboard_key(it->vterm, VTERM_KEY_DOWN, mod); break;
    case Qt::Key_Left: vterm_keyboard_key(it->vterm, VTERM_KEY_LEFT, mod); break;
    case Qt::Key_Right: vterm_keyboard_key(it->vterm, VTERM_KEY_RIGHT, mod); break;
    case Qt::Key_Home: vterm_keyboard_key(it->vterm, VTERM_KEY_HOME, mod); break;
    case Qt::Key_End: vterm_keyboard_key(it->vterm, VTERM_KEY_END, mod); break;
    case Qt::Key_PageUp: vterm_keyboard_key(it->vterm, VTERM_KEY_PAGEUP, mod); break;
    case Qt::Key_PageDown: vterm_keyboard_key(it->vterm, VTERM_KEY_PAGEDOWN, mod); break;
    case Qt::Key_Delete: vterm_keyboard_key(it->vterm, VTERM_KEY_DEL, mod); break;
    case Qt::Key_Insert: vterm_keyboard_key(it->vterm, VTERM_KEY_INS, mod); break;
    default:
        if ((qtModifiers & Qt::ControlModifier) && qtKey >= Qt::Key_A && qtKey <= Qt::Key_Z) {
            vterm_keyboard_unichar(it->vterm, uint32_t('a' + (qtKey - Qt::Key_A)), mod);
        } else if (!text.isEmpty()) {
            const auto ucs = text.toUcs4();
            for (char32_t cp : ucs)
                vterm_keyboard_unichar(it->vterm, cp, VTERM_MOD_NONE);
        } else {
            return;
        }
        break;
    }
    flushVtermOutput(it.value());
#else
    Q_UNUSED(qtKey); Q_UNUSED(qtModifiers);
    if (!text.isEmpty())
        writeRaw(m_activePageId, text.toUtf8());
#endif
}

void TerminalSession::resizeTerminal(int rows, int cols) {
    const int r = qBound(4, rows, 120);
    const int c = qBound(20, cols, 300);
    auto it = m_sessions.find(m_activePageId);
    if (it == m_sessions.end() || it->masterFd < 0)
        return;
    if (it->rows == r && it->cols == c)
        return;
    it->rows = r;
    it->cols = c;
    struct winsize ws {};
    ws.ws_row = static_cast<unsigned short>(r);
    ws.ws_col = static_cast<unsigned short>(c);
    ::ioctl(it->masterFd, TIOCSWINSZ, &ws);
#ifdef STASH_HAVE_LIBVTERM
    if (it->vterm) {
        vterm_set_size(it->vterm, r, c);
        renderVterm(it.value());
        emit outputChanged();
    }
#endif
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
    writeRaw(m_activePageId, (quoted.join(QLatin1Char(' ')) + QLatin1Char(' ')).toUtf8());
}

void TerminalSession::followDirectory(quint64 pageId, const QString &dir) {
    if (!m_followFolder || dir.isEmpty() || !dir.startsWith(QLatin1Char('/')) || !QFileInfo(dir).isDir())
        return;
    auto it = m_sessions.find(pageId);
    if (it == m_sessions.end() || it->masterFd < 0)
        return;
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
#ifdef STASH_HAVE_LIBVTERM
    if (it->vterm)
        vterm_screen_reset(it->screen, 1);
#endif
    emit outputChanged();
}
