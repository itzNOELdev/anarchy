#pragma once

#include <QDateTime>
#include <QHash>
#include <QObject>
#include <QPointer>
#include <QString>
#include <functional>
#include <optional>

// Desktop notifications, through org.freedesktop.Notifications, for work
// that ends while no Stash window is in use (a burn takes minutes, long
// enough to have gone elsewhere). In use, the window says it already.
class Notifications : public QObject {
    Q_OBJECT

public:
    struct Note {
        QString summary;
        QString body;
        // Stays until dismissed, for what went wrong.
        bool urgent = false;
        // Stable job identity for coalescing/rate-limiting & stale-click guard (17.3).
        QString jobId;
        // Hides private filenames from notification body when requested (17.3).
        bool redactBody = false;
    };

    static constexpr qint64 kMinProgressIntervalMs = 1500;
    static Notifications *instance();

    // Invalidates any pending notifications belonging to a finished/obsolete job ID.
    void retireJob(const QString &jobId);
    // Clears rate-limit state (used by tests).
    void clearRateLimit();

    // Sends `note` unless Stash is the app in use. Clicking it calls
    // `clicked`, as long as `receiver` is still there.
    void send(const Note &note, QObject *receiver, std::function<void()> clicked);

    // Tests take what would go to the desktop instead, answering with the
    // id the desktop would give it.
    static void setSender(std::function<uint(const Note &)> sender) { s_sender = std::move(sender); }

    // The body as it's sent: where the desktop reads markup, a drive named
    // "Tom & Jerry" or an error quoting <a path> stays as written.
    static QString body(const QString &text, bool markup);

    // From the desktop: a notification was clicked (action "default"), or
    // went away.
    Q_SLOT void actionInvoked(uint id, const QString &action);
    Q_SLOT void closed(uint id, uint reason);

private:
    Notifications();
    // Whether the desktop reads markup in bodies, asked once.
    bool markup();
    std::optional<bool> m_markup;

    struct Click {
        QPointer<QObject> receiver;
        std::function<void()> clicked;
        QString jobId;
        bool retired = false;
    };
    // By the id the notification server gave each one still showing.
    QHash<uint, Click> m_clicks;
    QHash<QString, qint64> m_lastSentMs;
    static std::function<uint(const Note &)> s_sender;
};
