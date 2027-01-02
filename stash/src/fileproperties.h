#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantMap>
#include <atomic>
#include <memory>

// Single- and multi-selection file inspector for Phase 14 (Properties dialog).
// Reads POSIX ownership, mode bits, effective access, symlink target, xattrs,
// optional ACLs, default MIME application, and runs cancellable deduplicated
// size scans without traversing symlinks or crossing mount boundaries.
class FileProperties : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanChanged)
    Q_PROPERTY(QVariantMap scanResult READ scanResult NOTIFY scanChanged)

public:
    explicit FileProperties(QObject *parent = nullptr);
    ~FileProperties() override;

    bool scanning() const { return m_scanning; }
    QVariantMap scanResult() const { return m_scanResult; }

    Q_INVOKABLE QVariantMap inspect(const QStringList &paths) const;
    Q_INVOKABLE void startSizeScan(const QStringList &paths);
    Q_INVOKABLE void cancelSizeScan();

    // Pure helpers also exercised directly by tests.
    static QVariantMap scanTotalsSync(const QStringList &paths, const std::atomic<bool> *cancel = nullptr,
                                      int maxEntries = 200000);
    Q_INVOKABLE QVariantMap previewChmodScope(const QString &path, bool recursive, int maxEntries = 200000) const;
    Q_INVOKABLE QVariantMap applyPermissions(const QString &path, const QString &modeOctal, bool recursive) const;
    Q_INVOKABLE QVariantMap setOwnership(const QString &path, const QString &owner, const QString &group) const;
    Q_INVOKABLE QVariantMap setUserXattr(const QString &path, const QString &name, const QString &value) const;
    Q_INVOKABLE QVariantMap removeUserXattr(const QString &path, const QString &name) const;
    Q_INVOKABLE QString computeChecksum(const QString &path, const QString &algorithm = QStringLiteral("sha256")) const;

    // Formatting helper exposed for Properties dialog.
    static QString modeToString(unsigned int mode);
    static QString modeToOctal(unsigned int mode);

signals:
    void scanChanged();

private:
    bool m_scanning = false;
    QVariantMap m_scanResult;
    std::shared_ptr<std::atomic<bool>> m_cancel = std::make_shared<std::atomic<bool>>(false);
};
