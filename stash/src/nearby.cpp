#include "nearby.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcessEnvironment>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>

Nearby::Nearby(QObject *parent) : QObject(parent) {
    loadSettings();
}

Nearby::~Nearby() {
    stop();
}

QString Nearby::settingsPath() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/stash/localsend.json");
}

void Nearby::loadSettings() {
    QFile f(settingsPath());
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject obj = QJsonDocument::fromJson(f.readAll()).object();
    m_customAlias = obj.value(QStringLiteral("alias")).toString();
    m_receiveDir = obj.value(QStringLiteral("receiveDir")).toString();
}

void Nearby::saveSettings() const {
    const QString path = settingsPath();
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile f(path);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        const QJsonObject obj{
            {QStringLiteral("alias"), m_customAlias},
            {QStringLiteral("receiveDir"), m_receiveDir},
        };
        f.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
        f.commit();
    }
}

void Nearby::setCustomAlias(const QString &alias) {
    const QString trimmed = alias.trimmed();
    if (m_customAlias == trimmed)
        return;
    m_customAlias = trimmed;
    saveSettings();
    emit settingsChanged();
}

QString Nearby::receiveDir() const {
    if (!m_receiveDir.isEmpty() && QFileInfo(m_receiveDir).isDir())
        return m_receiveDir;
    return QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
}

void Nearby::setReceiveDir(const QString &dir) {
    const QString clean = QDir::cleanPath(dir);
    if (!clean.isEmpty() && !QFileInfo(clean).isDir())
        return;
    if (m_receiveDir == clean)
        return;
    m_receiveDir = clean;
    saveSettings();
    emit settingsChanged();
}

QString Nearby::downloads() const {
    return receiveDir();
}

bool Nearby::openExternalApp() const {
    const QString exe = QStandardPaths::findExecutable(QStringLiteral("localsend_app"));
    if (!exe.isEmpty())
        return QProcess::startDetached(exe, {});
    const QString exe2 = QStandardPaths::findExecutable(QStringLiteral("localsend"));
    if (!exe2.isEmpty())
        return QProcess::startDetached(exe2, {});
    return QProcess::startDetached(QStringLiteral("flatpak"), {QStringLiteral("run"), QStringLiteral("org.localsend.localsend_app")});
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
    if (!m_customAlias.isEmpty()) {
        QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
        env.insert(QStringLiteral("STASH_LOCALSEND_ALIAS"), m_customAlias);
        process->setProcessEnvironment(env);
    }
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
