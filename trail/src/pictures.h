#pragma once

#include <QHash>
#include <QColor>
#include <QImage>
#include <QMovie>
#include <QMutex>
#include <QQuickImageProvider>
#include <QQuickPaintedItem>
#include <QStringList>
#include <QVector>

#include <array>

class Theme;

// Turns the colors a picture was taken in into another theme's. Each color the
// two palettes share is moved exactly, and one between them, such as the soft
// edge of a letter, moves by what lies between, so a dark desktop becomes a
// light one with its text still smooth.
class Recolor {
public:
    Recolor() = default; // changes nothing
    Recolor(const QHash<QString, QColor> &from, const QHash<QString, QColor> &to);

    bool isNull() const { return m_table.isEmpty(); }
    QImage apply(const QImage &picture) const;

private:
    // The answer for every 8th step of red, green and blue. What lies between
    // two steps is worked out from both.
    static constexpr int Steps = 33;
    QVector<std::array<float, 3>> m_table;
};

// The manual's pictures in the theme's colors, for QML's Image at
// base + "images/….webp". images/palette.toml beside them holds the colors they
// were taken in, and lists the ones that keep their own. Images are read off
// the GUI thread, where requestImage runs.
class Pictures : public QQuickImageProvider {
    Q_OBJECT
    // Differs for every palette, so a theme switch loads the pictures again.
    Q_PROPERTY(QString base READ base NOTIFY changed)

public:
    Pictures(const Theme *theme, const QString &directory);

    QString base() const { return QString("image://manual/%1/").arg(m_revision); }
    // The file at base + source, and how to color it.
    QString file(const QString &source) const;
    Recolor recolor(const QString &source) const;

    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override;

signals:
    void changed();

private:
    void follow();

    const Theme *m_theme;
    const QString m_directory;
    QHash<QString, QColor> m_taken, m_shown;
    QStringList m_own;
    mutable QMutex m_lock; // over m_recolor, which the loading threads read
    Recolor m_recolor;
    int m_revision = 0;
};

// A picture that moves, in the theme's colors: AnimatedImage takes none from a
// provider.
class MovingPicture : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(Pictures *provider MEMBER m_pictures NOTIFY changed)
    Q_PROPERTY(QString source MEMBER m_source NOTIFY changed)

public:
    explicit MovingPicture(QQuickItem *parent = nullptr);
    void paint(QPainter *painter) override;

signals:
    void changed();

private:
    void load();

    Pictures *m_pictures = nullptr;
    QString m_source;
    Recolor m_recolor;
    QMovie m_movie;
};
