#pragma once

#include <QDateTime>
#include <QList>
#include <QObject>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <atomic>
#include <memory>

// Process-wide Operations Center ledger and advanced file utilities (Phase 13):
// job tracking across all windows, recent Copy To / Move To destinations,
// hard-link & symlink creation, directory-structure-only copy, SHA-256/SHA-512/MD5
// checksums, copy verification, recursive folder comparison, and 3-stage
// confirmed duplicate detection (distinguishing hard links from separate copies).
class OperationsCenter : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY jobsChanged)
    Q_PROPERTY(int activeCount READ activeCount NOTIFY jobsChanged)
    Q_PROPERTY(int attentionCount READ attentionCount NOTIFY jobsChanged)
    Q_PROPERTY(int failedCount READ failedCount NOTIFY jobsChanged)
    Q_PROPERTY(QStringList recentDestinations READ recentDestinations NOTIFY recentDestinationsChanged)
    Q_PROPERTY(bool scanningDuplicates READ scanningDuplicates NOTIFY duplicatesChanged)
    Q_PROPERTY(bool comparing READ comparing NOTIFY compareChanged)
    Q_PROPERTY(QVariantMap compareResult READ compareResult NOTIFY compareChanged)
    Q_PROPERTY(QVariantList duplicateGroups READ duplicateGroups NOTIFY duplicatesChanged)
    Q_PROPERTY(qint64 duplicateWastedBytes READ duplicateWastedBytes NOTIFY duplicatesChanged)
    Q_PROPERTY(QString duplicateStatus READ duplicateStatus NOTIFY duplicatesChanged)
    Q_PROPERTY(QString lastChecksum READ lastChecksum NOTIFY checksumChanged)

public:
    explicit OperationsCenter(QObject *parent = nullptr);
    ~OperationsCenter() override;

    QVariantList jobs() const;
    int activeCount() const;
    int attentionCount() const;
    int failedCount() const;
    QStringList recentDestinations() const { return m_recentDests; }
    bool scanningDuplicates() const { return m_scanningDups; }
    bool comparing() const { return m_comparing; }
    QVariantMap compareResult() const { return m_compareResult; }
    QVariantList duplicateGroups() const { return m_dupGroups; }
    qint64 duplicateWastedBytes() const { return m_dupWasted; }
    QString duplicateStatus() const { return m_dupStatus; }
    QString lastChecksum() const { return m_lastChecksum; }

    // Job ledger (session-local completed history by default, 13.1–13.3).
    Q_INVOKABLE QString recordJob(const QString &kind, const QString &label,
                                  const QString &destination = {}, const QString &state = QStringLiteral("running"));
    Q_INVOKABLE void setJobSources(const QString &id, const QStringList &sourcePaths);
    Q_INVOKABLE void addVerificationFailure(const QString &id, const QString &path, const QString &reason);
    Q_INVOKABLE void updateJob(const QString &id, const QString &state,
                               qreal progress = -1.0, qint64 done = -1, qint64 total = -1,
                               qint64 bytes = -1, qint64 totalBytes = -1, const QString &error = {});
    Q_INVOKABLE void finishJob(const QString &id, const QString &state, const QString &error = {});
    Q_INVOKABLE bool dismissJob(const QString &id);
    Q_INVOKABLE bool retryJob(const QString &id);
    Q_INVOKABLE void clearCompleted();
    Q_INVOKABLE QString errorDetails(const QString &id) const;
    Q_INVOKABLE void rememberDestination(const QString &folder);

    // Advanced actions (13.6).
    Q_INVOKABLE static QString createHardLink(const QString &targetPath, const QString &destFolder);
    Q_INVOKABLE static QString createSymlink(const QString &targetPath, const QString &destFolder);
    Q_INVOKABLE static QVariantMap copyDirectoryStructure(const QString &sourceDir, const QString &destParent);
    Q_INVOKABLE static QString computeChecksum(const QString &path, const QString &algorithm = QStringLiteral("sha256"),
                                               const std::atomic<bool> *cancel = nullptr);
    Q_INVOKABLE static QVariantMap verifyCopy(const QString &sourcePath, const QString &destPath);
    Q_INVOKABLE void computeChecksumAsync(const QString &path, const QString &algorithm = QStringLiteral("sha256"));

    // Recursive folder comparison with optional SHA-256 content verification (13.8).
    Q_INVOKABLE static QVariantMap compareRecursive(const QString &leftRoot, const QString &rightRoot,
                                                    bool verifyContent = false, int maxEntries = 2000,
                                                    const std::atomic<bool> *cancel = nullptr);
    Q_INVOKABLE void startCompareRecursive(const QString &leftRoot, const QString &rightRoot, bool verifyContent = false);
    Q_INVOKABLE void cancelCompare();

    // 3-stage duplicate finder (size -> 64 KiB head/tail fingerprint -> full SHA-256).
    // Distinguishes hard links (same dev+ino) from separately allocated copies.
    static QVariantMap findDuplicatesSync(const QStringList &roots,
                                          const std::atomic<bool> *cancel = nullptr,
                                          int maxFiles = 20000);
    Q_INVOKABLE void startDuplicateScan(const QStringList &roots);
    Q_INVOKABLE void cancelDuplicateScan();
    Q_INVOKABLE void clearDuplicates();
    // Used by SearchQuery `is:duplicate` (Phase 10 cross-link).
    static bool isConfirmedDuplicate(const QString &path);
    static void setConfirmedDuplicates(const QSet<QString> &paths);

signals:
    void jobsChanged();
    void recentDestinationsChanged();
    void duplicatesChanged();
    void compareChanged();
    void checksumChanged(const QString &path, const QString &algorithm, const QString &digest);
    void jobFailed(const QString &jobId, const QString &label, const QString &error);
    void jobRetired(const QString &jobId);
    void jobProgressNotice(const QString &jobId, const QString &label, qreal progress);
    void retryRequested(const QString &jobId, const QString &kind, const QString &destination);
    void retryReplay(const QString &jobId, const QString &kind, const QStringList &remainingPaths, const QString &destination);

private:
    struct JobRecord {
        QString id;
        QString kind;
        QString label;
        QString destination;
        QString state; // queued, preparing, running, attention, paused, completed, partial, failed, cancelled
        qreal progress = -1.0;
        qint64 done = 0;
        qint64 total = 0;
        qint64 bytes = 0;
        qint64 totalBytes = 0;
        qreal rateBps = 0.0;
        qint64 etaSeconds = -1;
        QString error;
        QStringList sourcePaths;
        QVariantList verificationFailures;
        qint64 startedMs = 0;
        qint64 finishedMs = 0;
    };

    int indexOfJob(const QString &id) const;
    QList<JobRecord> m_jobs;
    QStringList m_recentDests;
    bool m_scanningDups = false;
    bool m_comparing = false;
    QVariantMap m_compareResult;
    std::shared_ptr<std::atomic<bool>> m_cmpCancel = std::make_shared<std::atomic<bool>>(false);
    QVariantList m_dupGroups;
    qint64 m_dupWasted = 0;
    QString m_dupStatus;
    QString m_lastChecksum;
    std::shared_ptr<std::atomic<bool>> m_dupCancel = std::make_shared<std::atomic<bool>>(false);
    static inline QSet<QString> s_confirmedDuplicates;
};
