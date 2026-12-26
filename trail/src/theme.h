#pragma once

#include <QColor>
#include <QFileSystemWatcher>
#include <QHash>
#include <QLocalSocket>
#include <QObject>
#include <QProcess>
#include <QStringList>
#include <QTimer>
#include <QVariantMap>

// Follows the Anarchy theme live: its whole palette, whether it is light or
// dark, and Hyprland's window rounding as radius.
class Theme : public QObject {
    Q_OBJECT
    Q_PROPERTY(QColor accent READ accent NOTIFY changed)
    Q_PROPERTY(QColor accentForeground READ accentForeground NOTIFY changed)
    Q_PROPERTY(QColor background READ background NOTIFY changed)
    Q_PROPERTY(QColor foreground READ foreground NOTIFY changed)
    Q_PROPERTY(QVariantMap colors READ colors NOTIFY changed)
    Q_PROPERTY(bool light READ light NOTIFY changed)
    Q_PROPERTY(int radius READ radius NOTIFY changed)
    // Off with Hyprland's own animations, as `anarchy toggle animations` turns them.
    Q_PROPERTY(bool reduceMotion READ reduceMotion NOTIFY changed)
    // How long dialogs and menus take to open and close, in milliseconds, and
    // the size they grow from: [motion] in Anarchy's motion.toml, then in the
    // theme's shell.toml and the user's, which `anarchy motion` sets. Nothing
    // moves without Anarchy.
    Q_PROPERTY(int openDuration READ openDuration NOTIFY changed)
    Q_PROPERTY(int closeDuration READ closeDuration NOTIFY changed)
    Q_PROPERTY(double closedScale READ closedScale NOTIFY changed)
    // The desktop's text size, and the font its shell draws everything in.
    Q_PROPERTY(int textSize READ textSize NOTIFY changed)
    Q_PROPERTY(QString fontFamily READ fontFamily NOTIFY changed)

public:
    // Tests pass a temp directory, a fake hyprctl, and their own event socket.
    explicit Theme(const QString &currentDirectory = {}, QObject *parent = nullptr, const QString &hyprctl = {},
                   const QString &hyprlandEvents = {});
    ~Theme() override;

    QColor accent() const { return color("accent"); }
    QColor accentForeground() const;
    QColor background() const { return color("background"); }
    QColor foreground() const { return color("foreground"); }
    QVariantMap colors() const;
    bool light() const { return m_light; }
    int radius() const { return m_radius; }
    bool reduceMotion() const { return m_reduceMotion; }
    int openDuration() const { return qRound(m_motion.open); }
    int closeDuration() const { return qRound(m_motion.close); }
    double closedScale() const { return m_motion.scale; }
    int textSize() const { return m_textSize; }
    QString fontFamily() const { return m_fontFamily; }

    struct Palette {
        QHash<QString, QColor> colors;
        bool light = false;
    };
    static Palette readThemeColors(const QString &path);
    // base-size under [font] in the shell's TOML, or 0.
    static int readBaseSize(const QString &path);

    struct Motion {
        double open = 0, close = 0, scale = 1;
        bool operator!=(const Motion &o) const { return open != o.open || close != o.close || scale != o.scale; }
    };
    // [motion] in these TOML files, a later file's values winning.
    static Motion readMotion(const QStringList &paths);

signals:
    void changed();

private:
    QColor color(const QString &key) const;
    void reload();
    void refreshRounding();

    QString m_directory;
    // The user's own shell settings, whose text size wins over the theme's.
    QString m_shellConfig;
    QHash<QString, QColor> m_colors;
    bool m_light = false;
    int m_textSize = 12;
    QString m_fontFamily = "monospace";
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QString m_hyprctl;
    int m_radius = 0;
    bool m_reduceMotion = false;
    // Where Anarchy keeps its own motion.
    QString m_motionDefaults;
    Motion m_motion;
    bool m_roundingAgain = false;
    QProcess m_roundingProcess;
    QTimer m_roundingTimeout;
    QLocalSocket m_events;
    QTimer m_reconnect;
};
