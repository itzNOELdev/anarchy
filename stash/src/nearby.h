#pragma once

#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QVariantMap>

// The network listener exists only while a Nearby dialog is open. A new
// dialog always has a new process, so stale offers cannot reach another pane.
class Nearby : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString customAlias READ customAlias WRITE setCustomAlias NOTIFY settingsChanged)
    Q_PROPERTY(QString receiveDir READ receiveDir WRITE setReceiveDir NOTIFY settingsChanged)
public:
    explicit Nearby(QObject *parent = nullptr);
    ~Nearby() override;
    QString customAlias() const { return m_customAlias; }
    void setCustomAlias(const QString &alias);
    QString receiveDir() const;
    void setReceiveDir(const QString &dir);
    Q_INVOKABLE void start();
    Q_INVOKABLE void command(const QVariantMap &message);
    Q_INVOKABLE void stop();
    Q_INVOKABLE QString downloads() const;
    Q_INVOKABLE bool openExternalApp() const;

signals:
    void eventReceived(const QVariantMap &event);
    void settingsChanged();

private:
    static QString settingsPath();
    void loadSettings();
    void saveSettings() const;
    QPointer<QProcess> m_process;
    QString m_customAlias;
    QString m_receiveDir;
};
