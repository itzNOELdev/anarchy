#include "scroller.h"

#include <QMetaObject>
#include <QWheelEvent>

namespace {

// Anarchy's Hyprland settings slow every touchpad down to 0.4. This undoes it,
// so the page keeps up with the fingers; the shell does the same for its own.
constexpr double touchpadGain = 2.5;
constexpr double notch = 120;
constexpr int glideMs = 140;
// The last bit of a gesture is what its coast goes on from.
constexpr qint64 velocityMs = 80;
constexpr double slowestCoast = 150;

} // namespace

Scroller::Scroller(QObject *parent) : QObject(parent) {
    m_clock.start();
    m_glide.setDuration(glideMs);
    m_glide.setEasingCurve(QEasingCurve::OutCubic);
    connect(&m_glide, &QVariantAnimation::valueChanged, this, [this](const QVariant &value) {
        // Something else moved the page (the scroll bar, a link): let it.
        if (!m_target || qAbs(position() - m_last) > 1.5) {
            m_glide.stop();
            return;
        }
        m_last = qBound(top(), value.toDouble(), bottom());
        m_target->setProperty("contentY", m_last);
    });
}

Scroller::~Scroller() {
    if (m_target)
        m_target->removeEventFilter(this);
}

void Scroller::setTarget(QQuickItem *target) {
    if (m_target == target)
        return;
    stop();
    if (m_target)
        m_target->removeEventFilter(this);
    m_target = target;
    if (m_target)
        m_target->installEventFilter(this);
    emit targetChanged();
}

void Scroller::setDuration(int duration) {
    if (duration == m_glide.duration())
        return;
    m_glide.setDuration(duration);
    emit durationChanged();
}

double Scroller::top() const {
    return m_target->property("originY").toDouble();
}

double Scroller::bottom() const {
    return top() + qMax(0., m_target->property("contentHeight").toDouble() - m_target->height());
}

double Scroller::position() const {
    return m_target->property("contentY").toDouble();
}

void Scroller::stop() {
    m_glide.stop();
    if (m_target)
        QMetaObject::invokeMethod(m_target, "cancelFlick");
}

void Scroller::by(double distance) {
    if (!m_target)
        return;
    const double from = position();
    // Notches in a row add up; one the other way turns around on the spot.
    const bool onward = m_glide.state() == QAbstractAnimation::Running && (m_heading - from) * distance > 0;
    m_heading = qBound(top(), (onward ? m_heading : from) + distance, bottom());
    if (m_glide.duration() == 0) {
        jump(m_heading);
        return;
    }
    stop();
    m_last = from;
    m_glide.setStartValue(from);
    m_glide.setEndValue(m_heading);
    m_glide.start();
}

void Scroller::to(double position) {
    if (!m_target)
        return;
    m_glide.stop();
    by(position - this->position());
}

void Scroller::jump(double position) {
    if (!m_target)
        return;
    stop();
    m_target->setProperty("contentY", qBound(top(), position, bottom()));
}

void Scroller::coast(qint64 now) {
    double distance = 0;
    qint64 first = now;
    for (const Sample &sample : m_samples) {
        if (now - sample.time > velocityMs)
            continue;
        first = qMin(first, sample.time);
        distance += sample.distance;
    }
    m_samples.clear();
    const double velocity = distance * 1000 / qMax<qint64>(16, now - first);
    const bool room = velocity > 0 ? position() > top() + 0.5 : position() < bottom() - 0.5;
    if (qAbs(velocity) >= slowestCoast && room)
        QMetaObject::invokeMethod(m_target, "flick", Q_ARG(qreal, 0), Q_ARG(qreal, velocity));
}

bool Scroller::eventFilter(QObject *watched, QEvent *event) {
    if (watched != m_target || event->type() != QEvent::Wheel)
        return false;
    auto *wheel = static_cast<QWheelEvent *>(event);
    // Ctrl and the wheel is the window's, for the text size.
    if (wheel->modifiers() & Qt::ControlModifier)
        return false;
    const qint64 now = m_clock.elapsed();
    const double pixels = wheel->pixelDelta().y() * touchpadGain;
    const bool fingers = wheel->phase() != Qt::NoScrollPhase || !wheel->pixelDelta().isNull();
    if (!fingers) {
        if (wheel->angleDelta().y() == 0)
            return false;
        by(-wheel->angleDelta().y() / 120. * notch);
    } else if (wheel->phase() == Qt::ScrollEnd) {
        coast(now);
    } else {
        // Fingers on the pad stop a page that is still moving.
        if (wheel->phase() == Qt::ScrollBegin)
            m_samples.clear();
        stop();
        m_samples << Sample{now, pixels};
        if (m_samples.size() > 16)
            m_samples.removeFirst();
        m_target->setProperty("contentY", qBound(top(), position() - pixels, bottom()));
    }
    event->accept();
    return true;
}
