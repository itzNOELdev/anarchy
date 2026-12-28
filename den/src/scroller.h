#pragma once

#include <QElapsedTimer>
#include <QList>
#include <QObject>
#include <QPointer>
#include <QQuickItem>
#include <QVariantAnimation>

// Scrolls a Flickable up and down the way it should feel: a touchpad moves the
// page with the fingers and lets it coast when they lift, and a wheel notch or
// a key glides instead of jumping. Shaped after Stash's KineticScroll.
class Scroller : public QObject {
    Q_OBJECT
    Q_PROPERTY(QQuickItem *target READ target WRITE setTarget NOTIFY targetChanged)
    // How long a glide takes; 0 jumps.
    Q_PROPERTY(int duration READ duration WRITE setDuration NOTIFY durationChanged)

public:
    explicit Scroller(QObject *parent = nullptr);
    ~Scroller() override;

    QQuickItem *target() const { return m_target; }
    void setTarget(QQuickItem *target);

    int duration() const { return m_glide.duration(); }
    void setDuration(int duration);

    // Glides this many pixels on from where it is already heading.
    Q_INVOKABLE void by(double distance);
    // Glides there.
    Q_INVOKABLE void to(double position);
    // Goes there at once.
    Q_INVOKABLE void jump(double position);

signals:
    void targetChanged();
    void durationChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    double top() const;
    double bottom() const;
    double position() const;
    void stop();
    void coast(qint64 now);

    struct Sample {
        qint64 time;
        double distance;
    };

    QPointer<QQuickItem> m_target;
    QVariantAnimation m_glide;
    double m_heading = 0, m_last = 0;
    QList<Sample> m_samples;
    QElapsedTimer m_clock;
};
