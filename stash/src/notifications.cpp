#include "notifications.h"

#include <QDBusConnection>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QGuiApplication>
#include <QVariantMap>

std::function<uint(const Notifications::Note &)> Notifications::s_sender;

static const QString service = QStringLiteral("org.freedesktop.Notifications");
static const QString path = QStringLiteral("/org/freedesktop/Notifications");

Notifications *Notifications::instance() {
    static Notifications *notifications = new Notifications;
    return notifications;
}

Notifications::Notifications() {
    if (s_sender)
        return;
    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.connect(service, path, service, "ActionInvoked", this, SLOT(actionInvoked(uint, QString)));
    bus.connect(service, path, service, "NotificationClosed", this, SLOT(closed(uint, uint)));
}

void Notifications::send(const Note &note, QObject *receiver, std::function<void()> clicked) {
    // A Stash window with the focus says it already.
    if (QGuiApplication::focusWindow())
        return;
    // Rate-limit repeated non-urgent notifications for the same job ID (17.3).
    if (!note.urgent && !note.jobId.isEmpty()) {
        const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
        const qint64 prevMs = m_lastSentMs.value(note.jobId, 0);
        if (prevMs > 0 && (nowMs - prevMs) < kMinProgressIntervalMs)
            return;
        m_lastSentMs.insert(note.jobId, nowMs);
    }
    Note effective = note;
    if (effective.redactBody)
        effective.body = tr("Open Operations Center for details.");
    if (s_sender) {
        if (const uint id = s_sender(effective); receiver)
            m_clicks.insert(id, {receiver, std::move(clicked), effective.jobId, false});
        return;
    }
    // Named as the window is ("Files") and drawn with Stash's icon. "default"
    // is the click on the notification itself.
    QDBusMessage call = QDBusMessage::createMethodCall(service, path, service, "Notify");
    const QVariantMap hints{{"desktop-entry", QGuiApplication::desktopFileName()},
                            {"urgency", QVariant::fromValue<uchar>(effective.urgent ? 2 : 1)}};
    call << tr("Files") << uint(0) << QStringLiteral("stash") << effective.summary << body(effective.body, markup())
         << QStringList{"default", tr("Show")} << hints << int(effective.urgent ? 0 : -1);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this,
            [this, receiver = QPointer<QObject>(receiver), clicked = std::move(clicked), jobId = effective.jobId](QDBusPendingCallWatcher *w) {
                const QDBusPendingReply<uint> reply = *w;
                if (reply.isValid() && receiver)
                    m_clicks.insert(reply.value(), {receiver, clicked, jobId, false});
                w->deleteLater();
            });
}

void Notifications::retireJob(const QString &jobId) {
    if (jobId.isEmpty())
        return;
    m_lastSentMs.remove(jobId);
    for (auto it = m_clicks.begin(); it != m_clicks.end(); ++it) {
        if (it->jobId == jobId)
            it->retired = true;
    }
}

void Notifications::clearRateLimit() {
    m_lastSentMs.clear();
    m_clicks.clear();
}

QString Notifications::body(const QString &text, bool markup) {
    return markup ? text.toHtmlEscaped() : text;
}

bool Notifications::markup() {
    // Asked when first needed, minutes into a burn rather than at start,
    // and given a second at most: a desktop that doesn't answer gets the
    // text as it is.
    if (!m_markup) {
        QDBusMessage ask = QDBusMessage::createMethodCall(service, path, service, "GetCapabilities");
        const QDBusReply<QStringList> reply = QDBusConnection::sessionBus().call(ask, QDBus::Block, 1000);
        m_markup = reply.isValid() && reply.value().contains("body-markup");
    }
    return *m_markup;
}

void Notifications::actionInvoked(uint id, const QString &action) {
    const Click click = m_clicks.take(id);
    if (action == "default" && !click.retired && click.receiver && click.clicked)
        click.clicked();
}

void Notifications::closed(uint id, uint) {
    m_clicks.remove(id);
}
