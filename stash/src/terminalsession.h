#pragma once

#include <QDateTime>
#include <QHash>
#include <QObject>
#include <QSocketNotifier>
#include <QStringList>

#ifdef STASH_HAVE_LIBVTERM
struct VTerm;
struct VTermScreen;
#endif

// Separately enabled, PTY-backed terminal drawer sessions keyed by stable tab
// pageId (Phase 15.3-15.4). Uses libvterm cell-grid emulation (when built with
// libvterm-devel) with event-driven QSocketNotifier (zero polling), real
// interactive key forwarding (Tab, arrows, Ctrl combos, alt-screen TUIs),
// POSIX single-quoting for dragged paths (never executes), tcgetpgrp idle-shell
// detection, and opt-in untrusted OSC-7 directory sync with a loop guard.
class TerminalSession : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(bool open READ open WRITE setOpen NOTIFY openChanged)
    Q_PROPERTY(bool followFolder READ followFolder WRITE setFollowFolder NOTIFY syncChanged)
    Q_PROPERTY(bool syncFromShell READ syncFromShell WRITE setSyncFromShell NOTIFY syncChanged)
    Q_PROPERTY(bool usingVterm READ usingVterm CONSTANT)
    Q_PROPERTY(quint64 activePageId READ activePageId NOTIFY activeChanged)
    Q_PROPERTY(QString outputText READ outputText NOTIFY outputChanged)
    Q_PROPERTY(QString outputHtml READ outputHtml NOTIFY outputChanged)
    Q_PROPERTY(bool sessionRunning READ sessionRunning NOTIFY activeChanged)
    Q_PROPERTY(bool foregroundBusy READ foregroundBusy NOTIFY activeChanged)

public:
    explicit TerminalSession(QObject *parent = nullptr);
    ~TerminalSession() override;

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    bool open() const { return m_open; }
    void setOpen(bool on);
    bool followFolder() const { return m_followFolder; }
    void setFollowFolder(bool on);
    bool syncFromShell() const { return m_syncFromShell; }
    void setSyncFromShell(bool on);
    bool usingVterm() const;
    quint64 activePageId() const { return m_activePageId; }
    QString outputText() const;
    QString outputHtml() const;
    bool sessionRunning() const;
    bool foregroundBusy() const;

    Q_INVOKABLE void activateForPage(quint64 pageId, const QString &cwd);
    Q_INVOKABLE void startForPage(quint64 pageId, const QString &cwd);
    Q_INVOKABLE void stopForPage(quint64 pageId);
    Q_INVOKABLE void sendInput(const QString &text);
    Q_INVOKABLE void sendLine(const QString &line);
    Q_INVOKABLE void sendKey(int qtKey, int qtModifiers, const QString &text);
    Q_INVOKABLE void resizeTerminal(int rows, int cols);
    Q_INVOKABLE void sendInterrupt();
    Q_INVOKABLE void insertQuotedPaths(const QStringList &paths);
    Q_INVOKABLE void followDirectory(quint64 pageId, const QString &dir);
    Q_INVOKABLE bool hasForegroundProcess(quint64 pageId) const;
    Q_INVOKABLE void clearOutput();

    // Pure helpers exercised directly by tests.
    static QString quotePath(const QString &path);
    static QString stripAnsi(const QString &raw);
    static QString ansiToHtml(const QString &raw);
    static QString parseOsc7Directory(const QByteArray &raw);

signals:
    void enabledChanged();
    void openChanged();
    void syncChanged();
    void activeChanged();
    void outputChanged();
    void shellDirectoryChanged(quint64 pageId, const QString &path);

private:
    struct Session {
        int masterFd = -1;
        pid_t shellPid = -1;
        int rows = 12;
        int cols = 100;
        QSocketNotifier *notifier = nullptr;
        QString output;
        QString outputHtml;
        QString lastSentDir;
        QDateTime lastSentAt;
#ifdef STASH_HAVE_LIBVTERM
        VTerm *vterm = nullptr;
        VTermScreen *screen = nullptr;
#endif
    };

    static QString configPath();
    void loadConfig();
    void saveConfig() const;
    void handleReadable(quint64 pageId);
    void renderVterm(Session &s);
    void flushVtermOutput(Session &s);
    void writeRaw(quint64 pageId, const QByteArray &bytes);
    void closeSession(Session &s);

    bool m_enabled = false;
    bool m_open = false;
    bool m_followFolder = false;
    bool m_syncFromShell = false;
    quint64 m_activePageId = 0;
    QHash<quint64, Session> m_sessions;
};
