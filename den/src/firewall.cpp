#include "firewall.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>

static const QString service = QStringLiteral("org.fedoraproject.FirewallD1");
static const QString runtimePath = QStringLiteral("/org/fedoraproject/FirewallD1");
static const QString configPath = QStringLiteral("/org/fedoraproject/FirewallD1/config");

// Waits long enough for a password to be typed.
static QDBusMessage call(const QString &path, const QString &interface, const QString &method,
                         const QVariantList &args = {}) {
    QDBusMessage message = QDBusMessage::createMethodCall(service, path, interface, method);
    message.setArguments(args);
    return QDBusConnection::systemBus().call(message, QDBus::Block, 120000);
}

// firewalld names its errors at the start of the message ("ALREADY_ENABLED:
// '22:tcp' already in 'public'"). A port that is already as asked is no error.
static QString failure(const QDBusMessage &reply) {
    if (reply.type() == QDBusMessage::ReplyMessage)
        return QString();
    const QString text = reply.errorMessage();
    if (text.startsWith("ALREADY_ENABLED") || text.startsWith("NOT_ENABLED"))
        return QString();
    // firewalld gives up on a password prompt left open for a minute.
    if (reply.errorName().contains("NotAuthorized") || reply.errorName().endsWith(".NoReply"))
        return QCoreApplication::translate("Store", "The firewall wasn't changed: it needs an administrator's password");
    return text.isEmpty() ? reply.errorName() : text;
}

QString writeFirewallPorts(bool open, const QStringList &ports) {
    const QString method = open ? "addPort" : "removePort";
    QDBusMessage reply = call(runtimePath, service, "getDefaultZone");
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
        return failure(reply);
    const QString zone = reply.arguments().at(0).toString();

    reply = call(configPath, service + ".config", "getZoneByName", {zone});
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
        return failure(reply);
    const QString saved = reply.arguments().at(0).value<QDBusObjectPath>().path();

    for (const QString &port : ports) {
        const QString number = port.section('/', 0, 0), proto = port.section('/', 1);
        QVariantList now{zone, number, proto};
        if (open)
            now << 0; // no timeout
        QString error = failure(call(runtimePath, service + ".zone", method, now));
        if (error.isEmpty())
            error = failure(call(saved, service + ".config.zone", method, {number, proto}));
        if (!error.isEmpty())
            return error;
    }
    return QString();
}
