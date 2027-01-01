#pragma once

#include <QHash>
#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <atomic>
#include <memory>

// Storage, devices, encrypted unlock, ISO mounting, busy-blocker inspection,
// app-local drive display labels and on-demand disk usage breakdown (Phase 14.4-14.6).
// Never stores unlock passphrases, never relabels filesystems, never kills apps.
class StorageManager : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList drives READ drives NOTIFY drivesChanged)
    Q_PROPERTY(QVariantList externalDevices READ externalDevices NOTIFY drivesChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY messageChanged)
    Q_PROPERTY(QString lastNotice READ lastNotice NOTIFY messageChanged)
    Q_PROPERTY(bool scanningUsage READ scanningUsage NOTIFY usageChanged)
    Q_PROPERTY(QVariantMap usageResult READ usageResult NOTIFY usageChanged)

public:
    explicit StorageManager(QObject *parent = nullptr);
    ~StorageManager() override;

    QVariantList drives() const { return m_drives; }
    QVariantList externalDevices() const { return m_externalDevices; }
    bool busy() const { return m_busy; }
    QString lastError() const { return m_lastError; }
    QString lastNotice() const { return m_lastNotice; }
    bool scanningUsage() const { return m_scanningUsage; }
    QVariantMap usageResult() const { return m_usageResult; }

    Q_INVOKABLE void refresh();

    // App-local display label only (never modifies the filesystem label).
    Q_INVOKABLE QString displayLabel(const QString &key) const;
    Q_INVOKABLE void setDisplayLabel(const QString &key, const QString &label);

    // Read-only /proc inspection for user-accessible processes holding `mountPath`.
    Q_INVOKABLE QVariantList busyBlockers(const QString &mountPath) const;

    // Volume actions run off the UI thread; unlock zeroes passphrase immediately.
    Q_INVOKABLE void mountVolume(const QString &fsPath);
    Q_INVOKABLE void unmountVolume(const QString &fsPath);
    Q_INVOKABLE void ejectDrive(const QString &diskId);
    Q_INVOKABLE void powerOffDrive(const QString &driveObjectPath);
    Q_INVOKABLE void lockVolume(const QString &encryptedPath);
    Q_INVOKABLE void unlockVolume(const QString &encryptedPath, const QString &passphrase);
    Q_INVOKABLE void mountIso(const QString &isoPath);

    // On-demand single-mount disk usage breakdown (14.6).
    Q_INVOKABLE void startDiskUsage(const QString &rootPath);
    Q_INVOKABLE void cancelDiskUsage();
    static QVariantMap diskUsageSync(const QString &rootPath, const std::atomic<bool> *cancel = nullptr,
                                     int maxEntries = 100000);

signals:
    void drivesChanged();
    void busyChanged();
    void messageChanged();
    void usageChanged();

private:
    static QString labelsFilePath();
    void loadLabels();
    void saveLabels() const;
    void setNotice(const QString &text);
    void setError(const QString &text);
    void runAction(std::function<QString()> work, const QString &okNotice);

    QHash<QString, QString> m_labels;
    QVariantList m_drives;
    QVariantList m_externalDevices;
    bool m_busy = false;
    QString m_lastError;
    QString m_lastNotice;
    bool m_scanningUsage = false;
    QVariantMap m_usageResult;
    std::shared_ptr<std::atomic<bool>> m_usageCancel = std::make_shared<std::atomic<bool>>(false);
};
