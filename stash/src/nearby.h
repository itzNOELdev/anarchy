#pragma once

#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QVariantMap>

// The network listener exists only while a Nearby dialog is open. A new
// dialog always has a new process, so stale offers cannot reach another pane.
class Nearby : public QObject {
    Q_OBJECT
public:
    ~Nearby() override;
    Q_INVOKABLE void start();
    Q_INVOKABLE void command(const QVariantMap &message);
    Q_INVOKABLE void stop();
    Q_INVOKABLE QString downloads() const;

signals:
    void eventReceived(const QVariantMap &event);

private:
    QPointer<QProcess> m_process;
};
