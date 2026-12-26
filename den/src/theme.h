#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QProcess>
#include <QStringList>
#include <QTimer>
#include <QVariantMap>

class Theme : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString accent READ accent NOTIFY changed)
    Q_PROPERTY(QString accentForeground READ accentForeground NOTIFY changed)
    Q_PROPERTY(int radius READ radius NOTIFY changed)
    // Off with Hyprland's own animations, as Appearance turns them off.
    Q_PROPERTY(bool reduceMotion READ reduceMotion NOTIFY changed)
    // How long dialogs and menus take to open and close, in milliseconds, and
    // the size they grow from: [motion] in Anarchy's motion.toml, then in the
    // theme's shell.toml and the user's, which `anarchy motion` sets. Nothing
    // moves without Anarchy.
    Q_PROPERTY(int openDuration READ openDuration NOTIFY changed)
    Q_PROPERTY(int closeDuration READ closeDuration NOTIFY changed)
    Q_PROPERTY(double closedScale READ closedScale NOTIFY changed)
    Q_PROPERTY(QVariantMap colors READ colors NOTIFY changed)
    Q_PROPERTY(bool dark READ dark NOTIFY changed)
    Q_PROPERTY(int textSize READ textSize NOTIFY changed)
    Q_PROPERTY(QString fontFamily READ fontFamily NOTIFY changed)

public:
    explicit Theme(const QString &currentDirectory = {}, QObject *parent = nullptr, const QString &hyprctl = {});
    ~Theme() override;

    QString accent() const { return m_accent; }
    QString accentForeground() const;
    int radius() const { return m_radius; }
    bool reduceMotion() const { return m_reduceMotion; }
    int openDuration() const { return qRound(m_motion.open); }
    int closeDuration() const { return qRound(m_motion.close); }
    double closedScale() const { return m_motion.scale; }
    QVariantMap colors() const { return m_colors; }
    bool dark() const { return m_dark; }
    int textSize() const { return m_textSize; }
    // The desktop's monospace font, which the Anarchy shell draws everything in.
    QString fontFamily() const { return m_fontFamily; }

    static QString readAccent(const QString &path);
    // Every `name = "#rrggbb"` in a theme's colors.toml, plus "mode".
    static QVariantMap readColors(const QString &path);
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
    void reload();
    void refreshRounding();

    QString m_directory;
    QString m_accent = "#FFD60A";
    QVariantMap m_colors;
    bool m_dark = true;
    int m_textSize = 12;
    QString m_fontFamily = "monospace";
    QString m_shellConfig;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QString m_hyprctl;
    int m_radius = 0;
    bool m_reduceMotion = false;
    // Where Anarchy keeps its own motion.
    QString m_motionDefaults;
    Motion m_motion;
    QProcess m_roundingProcess;
    QTimer m_roundingPoll, m_roundingTimeout;
};
