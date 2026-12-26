#pragma once

#include <QList>
#include <QObject>
#include <QUrl>
#include <QVariantList>

// The manual: its chapters, the one being read, where the reader has been, and
// the search over all of it.
class Backend : public QObject {
    Q_OBJECT
    // What is wrong when there is no manual to show, or empty.
    Q_PROPERTY(QString error READ error CONSTANT)
    // {title, section, first, parts} for every chapter, in reading order:
    // whether it opens its section, and {title, anchor} for each of its parts.
    Q_PROPERTY(QVariantList chapters READ chapters CONSTANT)
    Q_PROPERTY(int current READ current NOTIFY pageChanged)
    // The chapter's blocks (markdown.h), each with the type of the one before
    // it as "after".
    Q_PROPERTY(QVariantList page READ page NOTIFY pageChanged)
    // How far down the page the window is, so going back returns there.
    Q_PROPERTY(double position MEMBER m_position)
    Q_PROPERTY(QString query READ query WRITE setQuery NOTIFY queryChanged)
    // {chapter, anchor, title, heading, snippet}, the best match first.
    Q_PROPERTY(QVariantList results READ results NOTIFY queryChanged)

public:
    explicit Backend(const QString &directory = defaultDirectory(), QObject *parent = nullptr);

    static QString defaultDirectory();

    QString error() const { return m_error; }
    QVariantList chapters() const;
    int current() const { return m_here.chapter; }
    QVariantList page() const;
    QString query() const { return m_query; }
    void setQuery(const QString &query);
    QVariantList results() const { return m_results; }

    // Shows a chapter, at a heading of it when one is named.
    Q_INVOKABLE void show(int chapter, const QString &anchor = {});
    // Shows what someone typed: "hotkeys", "10-hotkeys.md#tmux", a chapter's
    // title. Anything else is searched for.
    Q_INVOKABLE void open(const QString &target);
    // Follows a link on the page.
    Q_INVOKABLE void follow(const QString &link);
    Q_INVOKABLE void back();
    Q_INVOKABLE void forward();
    Q_INVOKABLE void copy(const QString &text) const;

signals:
    // Another chapter; not sent for a jump inside the same one, which would
    // build its whole page again.
    void pageChanged();
    // The page is in place: scroll to the heading, or without one to position.
    void arrived(const QString &anchor, double position);
    void queryChanged();
    // A link that leaves the manual.
    void outside(const QUrl &url);

private:
    struct Passage {
        QString anchor, heading, text;
    };
    struct Chapter {
        QString file, title, section;
        QVariantList blocks;
        QList<Passage> passages;
    };
    struct Place {
        int chapter = 0;
        double position = 0;
    };

    void read(const QString &file, const QString &title, const QString &section);
    int find(const QString &name) const;
    void go(const Place &place, const QString &anchor = {});
    void step(QList<Place> &from, QList<Place> &to);

    QString m_directory, m_error, m_query;
    QList<Chapter> m_chapters;
    QVariantList m_results;
    Place m_here;
    QList<Place> m_back, m_forward;
    double m_position = 0;
};
