#pragma once

#include <QFileSystemWatcher>
#include <QHash>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

// Optional, asynchronous, read-only Git repository integration (Phase 15.1-15.2).
// Disabled by default so browsing never spawns git unexpectedly. Uses
// GIT_OPTIONAL_LOCKS=0, core.fsmonitor=false, core.hooksPath=/dev/null,
// --no-ext-diff and --no-textconv, NUL-delimited lossless filename parsing,
// per-repo caching, debounced coalescing, bounded output, and cancellation.
class GitProvider : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(int revision READ revision NOTIFY statusChanged)
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(QString currentRepoRoot READ currentRepoRoot NOTIFY statusChanged)
    Q_PROPERTY(QString currentBranch READ currentBranch NOTIFY statusChanged)
    Q_PROPERTY(bool currentDetached READ currentDetached NOTIFY statusChanged)
    Q_PROPERTY(bool currentUnborn READ currentUnborn NOTIFY statusChanged)
    Q_PROPERTY(bool currentWorktree READ currentWorktree NOTIFY statusChanged)
    Q_PROPERTY(QString currentRemoteUrl READ currentRemoteUrl NOTIFY statusChanged)
    Q_PROPERTY(QString diffText READ diffText NOTIFY diffChanged)
    Q_PROPERTY(bool diffTruncated READ diffTruncated NOTIFY diffChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY statusChanged)

public:
    explicit GitProvider(QObject *parent = nullptr);
    ~GitProvider() override;

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    int revision() const { return m_revision; }
    bool available() const { return !m_gitExe.isEmpty(); }
    bool loading() const { return m_loading; }

    QString currentRepoRoot() const { return m_currentRepo.root; }
    QString currentBranch() const { return m_currentRepo.branch; }
    bool currentDetached() const { return m_currentRepo.detached; }
    bool currentUnborn() const { return m_currentRepo.unborn; }
    bool currentWorktree() const { return m_currentRepo.worktree; }
    QString currentRemoteUrl() const { return m_currentRepo.remoteUrl; }
    QString diffText() const { return m_diffText; }
    bool diffTruncated() const { return m_diffTruncated; }
    QString lastError() const { return m_lastError; }

    Q_INVOKABLE void watchFolder(const QString &folder);
    Q_INVOKABLE void refreshNow(const QString &folder);
    Q_INVOKABLE void cancelPending();

    // Returns state string: "", "modified", "added", "deleted", "untracked", "ignored", "conflict".
    Q_INVOKABLE QString statusFor(const QString &path) const;
    // Sorted changed-files list ({path, relPath, state}) for sortable Git status view (15.1).
    Q_INVOKABLE QVariantList statusEntries(bool includeIgnored = false) const;
    Q_INVOKABLE QString repoRelativePath(const QString &path) const;
    Q_INVOKABLE void loadDiff(const QString &path);
    Q_INVOKABLE void initRepo(const QString &folder);
    Q_INVOKABLE bool openInEditor(const QString &path) const;
    Q_INVOKABLE bool openRemoteUrl() const;

    // Pure helpers also exercised directly by tests.
    static QString sanitizeRemoteUrl(const QString &raw);
    static bool isRemoteFsPath(const QString &path);
    static QString findRepoRoot(const QString &path, bool *isWorktree = nullptr);
    struct ParsedStatus {
        QString branch;
        bool detached = false;
        bool unborn = false;
        QHash<QString, QString> states; // repo-relative path -> state
    };
    static ParsedStatus parsePorcelainZ(const QByteArray &data);

signals:
    void enabledChanged();
    void statusChanged();
    void loadingChanged();
    void diffChanged();
    void repoInitialized(const QString &folder);

private:
    struct RepoCache {
        QString root;
        QString branch;
        bool detached = false;
        bool unborn = false;
        bool worktree = false;
        QString remoteUrl;
        QHash<QString, QString> states;
    };

    static QString configPath();
    void loadConfig();
    void saveConfig() const;
    void runQuery(const QString &folder);
    void queryRemote(const QString &repoRoot, quint64 gen);
    void updateRepoWatcher(const QString &repoRoot);

    QString m_gitExe;
    bool m_enabled = false;
    int m_revision = 0;
    bool m_loading = false;
    QString m_pendingFolder;
    QTimer m_debounce;
    QFileSystemWatcher m_repoWatcher;
    QString m_watchedRepo;
    quint64 m_generation = 0;
    QPointer<QProcess> m_statusProc;
    QPointer<QProcess> m_diffProc;
    QPointer<QProcess> m_remoteProc;
    QHash<QString, RepoCache> m_cache;
    RepoCache m_currentRepo;
    QString m_diffText;
    bool m_diffTruncated = false;
    QString m_lastError;
};
