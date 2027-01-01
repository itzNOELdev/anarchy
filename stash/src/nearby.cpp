#include "nearby.h"

#include <QCoreApplication>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>
#include <QTimer>

Nearby::~Nearby() {
    stop();
}

QString Nearby::downloads() const {
    return QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
}

void Nearby::start() {
    stop();
    QFile script(":/nearby.py");
    if (!script.open(QIODevice::ReadOnly) || downloads().isEmpty()) {
        emit eventReceived({{"status", tr("LocalSend needs a Downloads folder.")}});
        return;
    }
    auto *process = new QProcess(qApp);
    m_process = process;
    process->setWorkingDirectory("/");
    connect(process, &QProcess::readyReadStandardOutput, this, [this, process] {
        while (process == m_process && process->canReadLine()) {
            const auto data = QJsonDocument::fromJson(process->readLine());
            if (data.isObject())
                emit eventReceived(data.object().toVariantMap());
        }
    });
    auto stopped = [this, process] {
        if (m_process == process) {
            m_process = nullptr;
            emit eventReceived({{"offline", true}, {"status", tr("LocalSend could not stay connected. Check your network and the Python aiohttp and OpenSSL packages.")}});
        }
    };
    connect(process, &QProcess::finished, this, stopped);
    connect(process, &QProcess::finished, process, &QObject::deleteLater);
    connect(process, &QProcess::errorOccurred, process, [process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            process->deleteLater();
    });
    connect(process, &QProcess::errorOccurred, this, [stopped](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            stopped();
    });
    process->start("/usr/bin/python3", {"-I", "-u", "-c", QString::fromUtf8(script.readAll()), downloads()});
}

void Nearby::command(const QVariantMap &message) {
    if (m_process)
        m_process->write(QJsonDocument(QJsonObject::fromVariantMap(message)).toJson(QJsonDocument::Compact) + '\n');
}

void Nearby::stop() {
    if (!m_process)
        return;
    // EOF tells the helper to cancel any transfer and remove partial files.
    m_process->closeWriteChannel();
    QTimer::singleShot(5000, m_process, &QProcess::kill);
    m_process = nullptr;
}
