#include "pictures.h"

#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QPainter>
#include <QRegularExpression>

#include <algorithm>
#include <cmath>

#include "theme.h"

namespace {

using Point = std::array<double, 3>;

Point point(const QColor &color) { return {color.redF(), color.greenF(), color.blueF()}; }

double distance(const Point &a, const Point &b) {
    return std::sqrt((a[0] - b[0]) * (a[0] - b[0]) + (a[1] - b[1]) * (a[1] - b[1]) + (a[2] - b[2]) * (a[2] - b[2]));
}

// Solves rows * x = answers for three answers at once, in place. False when
// the rows don't settle it.
bool solve(QVector<QVector<double>> &rows, QVector<Point> &answers) {
    const int n = rows.size();
    for (int column = 0; column < n; ++column) {
        int best = column;
        for (int row = column + 1; row < n; ++row)
            if (std::abs(rows[row][column]) > std::abs(rows[best][column]))
                best = row;
        if (std::abs(rows[best][column]) < 1e-9)
            return false;
        rows.swapItemsAt(column, best);
        answers.swapItemsAt(column, best);
        for (int row = 0; row < n; ++row) {
            const double share = row == column ? 0 : rows[row][column] / rows[column][column];
            if (share == 0)
                continue;
            for (int i = column; i < n; ++i)
                rows[row][i] -= share * rows[column][i];
            for (int i = 0; i < 3; ++i)
                answers[row][i] -= share * answers[column][i];
        }
    }
    for (int row = 0; row < n; ++row)
        for (double &value : answers[row])
            value /= rows[row][row];
    return true;
}

} // namespace

Recolor::Recolor(const QHash<QString, QColor> &from, const QHash<QString, QColor> &to) {
    QStringList names = from.keys();
    names.sort(); // so two names for one color settle the same way every time
    QVector<Point> taken, shown;
    bool same = true;
    for (const QString &name : names) {
        // The boot splash's colors aren't on the desktop.
        if (!to.contains(name) || name.startsWith("splash_") || taken.contains(point(from[name])))
            continue;
        taken << point(from[name]);
        shown << point(to[name]);
        same = same && from[name].rgb() == to[name].rgb();
    }
    const int count = taken.size();
    if (same || count < 5)
        return;

    // Interpolates between the palette's colors by distance, with a straight
    // line through them all underneath (a polyharmonic spline).
    const int size = count + 4;
    QVector<QVector<double>> rows(size, QVector<double>(size, 0));
    QVector<Point> weights = shown;
    weights.resize(size, Point{0, 0, 0});
    for (int i = 0; i < count; ++i) {
        for (int j = 0; j < count; ++j)
            rows[i][j] = distance(taken[i], taken[j]);
        // Two colors that are nearly one don't have to be met exactly.
        rows[i][i] = -0.03;
        const std::array<double, 4> line{1, taken[i][0], taken[i][1], taken[i][2]};
        for (int j = 0; j < 4; ++j)
            rows[i][count + j] = rows[count + j][i] = line[j];
    }
    if (!solve(rows, weights))
        return;

    m_table.reserve(Steps * Steps * Steps);
    for (int r = 0; r < Steps; ++r)
        for (int g = 0; g < Steps; ++g)
            for (int b = 0; b < Steps; ++b) {
                const Point at{r / (Steps - 1.), g / (Steps - 1.), b / (Steps - 1.)};
                Point sum = weights[count];
                for (int i = 0; i < 3; ++i)
                    for (int j = 0; j < 3; ++j)
                        sum[i] += weights[count + 1 + j][i] * at[j];
                for (int j = 0; j < count; ++j) {
                    const double far = distance(at, taken[j]);
                    for (int i = 0; i < 3; ++i)
                        sum[i] += weights[j][i] * far;
                }
                std::array<float, 3> color;
                for (int i = 0; i < 3; ++i)
                    color[i] = float(std::clamp(sum[i], 0., 1.) * 255);
                m_table << color;
            }
}

QImage Recolor::apply(const QImage &picture) const {
    if (isNull() || picture.isNull())
        return picture;
    QImage image = picture.convertToFormat(QImage::Format_ARGB32);
    const auto *table = m_table.constData();
    QRgb last = 0, answer = 0;
    bool known = false;
    for (int y = 0; y < image.height(); ++y) {
        auto *line = reinterpret_cast<QRgb *>(image.scanLine(y));
        for (int x = 0; x < image.width(); ++x) {
            const QRgb pixel = line[x];
            // Most of a desktop is one color after itself.
            if (!known || pixel != last) {
                const int in[3] = {qRed(pixel), qGreen(pixel), qBlue(pixel)};
                int step[3];
                float part[3];
                for (int i = 0; i < 3; ++i) {
                    const float at = in[i] * ((Steps - 1) / 255.f);
                    step[i] = std::min(int(at), Steps - 2);
                    part[i] = at - step[i];
                }
                float out[3] = {0, 0, 0};
                for (int corner = 0; corner < 8; ++corner) {
                    const int r = corner >> 2, g = (corner >> 1) & 1, b = corner & 1;
                    const float weight = (r ? part[0] : 1 - part[0]) * (g ? part[1] : 1 - part[1])
                                       * (b ? part[2] : 1 - part[2]);
                    const auto &color = table[((step[0] + r) * Steps + step[1] + g) * Steps + step[2] + b];
                    for (int i = 0; i < 3; ++i)
                        out[i] += weight * color[i];
                }
                last = pixel;
                answer = qRgba(int(out[0] + .5f), int(out[1] + .5f), int(out[2] + .5f), qAlpha(pixel));
                known = true;
            }
            line[x] = answer;
        }
    }
    return image;
}

Pictures::Pictures(const Theme *theme, const QString &directory)
    : QQuickImageProvider(QQuickImageProvider::Image), m_theme(theme), m_directory(directory),
      m_taken(Theme::readThemeColors(directory + "/images/palette.toml").colors) {
    QFile palette(directory + "/images/palette.toml");
    if (palette.open(QIODevice::ReadOnly)) {
        static const QRegularExpression list(R"(^own_colors\s*=\s*\[([^\]]*)\])", QRegularExpression::MultilineOption);
        static const QRegularExpression name(R"re("([^"]+)")re");
        for (const auto &match : name.globalMatch(list.match(QString::fromUtf8(palette.readAll())).captured(1)))
            m_own << match.captured(1);
    }
    connect(theme, &Theme::changed, this, &Pictures::follow);
    follow();
}

void Pictures::follow() {
    // The theme also changes with the text size and the motion.
    QHash<QString, QColor> shown;
    const QVariantMap colors = m_theme->colors();
    for (auto it = colors.begin(); it != colors.end(); ++it)
        shown.insert(it.key(), it.value().value<QColor>());
    if (shown == m_shown)
        return;
    m_shown = shown;
    const Recolor recolor(m_taken, shown);
    {
        QMutexLocker lock(&m_lock);
        m_recolor = recolor;
    }
    ++m_revision;
    emit changed();
}

QString Pictures::file(const QString &source) const { return m_directory + "/" + source; }

Recolor Pictures::recolor(const QString &source) const {
    if (m_own.contains(QFileInfo(source).fileName()))
        return {};
    QMutexLocker lock(&m_lock);
    return m_recolor;
}

QImage Pictures::requestImage(const QString &id, QSize *size, const QSize &requested) {
    const QString source = id.section('/', 1); // after the revision
    QImageReader reader(file(source));
    if (size)
        *size = reader.size();
    // Drawn at the size it is shown, so a symbol stays sharp.
    if (requested.isValid() && !requested.isEmpty())
        reader.setScaledSize(reader.size().scaled(requested, Qt::KeepAspectRatio));
    return recolor(source).apply(reader.read());
}

MovingPicture::MovingPicture(QQuickItem *parent) : QQuickPaintedItem(parent) {
    connect(this, &MovingPicture::changed, this, &MovingPicture::load);
    connect(&m_movie, &QMovie::frameChanged, this, [this] { update(); });
}

void MovingPicture::load() {
    if (!m_pictures || m_source.isEmpty())
        return;
    connect(m_pictures, &Pictures::changed, this, &MovingPicture::load, Qt::UniqueConnection);
    m_recolor = m_pictures->recolor(m_source);
    if (const QString file = m_pictures->file(m_source); m_movie.fileName() != file) {
        m_movie.stop();
        m_movie.setFileName(file);
        m_movie.start();
    }
    update();
}

void MovingPicture::paint(QPainter *painter) {
    const QSize shown = (size() * painter->device()->devicePixelRatio()).toSize();
    const QImage frame = m_movie.currentImage();
    if (!frame.isNull() && !shown.isEmpty())
        painter->drawImage(boundingRect(), m_recolor.apply(frame.scaled(shown, Qt::IgnoreAspectRatio, Qt::SmoothTransformation)));
}
