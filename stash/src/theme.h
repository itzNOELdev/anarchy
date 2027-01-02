#pragma once

#include <QColor>
#include <QFileSystemWatcher>
#include <QHash>
#include <QLocalSocket>
#include <QObject>
#include <QProcess>
#include <QStringList>
#include <QTimer>

// The Reynard palette, followed live. A file manager draws far more surface
// than a one-tool app, so it reads the whole colors.toml rather than only the
// accent, and the Material style flips with the theme's light or dark mode.
class Theme : public QObject {
    Q_OBJECT
    Q_PROPERTY(QColor accent READ accent NOTIFY changed)
    Q_PROPERTY(QColor accentForeground READ accentForeground NOTIFY changed)
    Q_PROPERTY(QColor background READ background NOTIFY changed)
    Q_PROPERTY(QColor darkBackground READ darkBackground NOTIFY changed)
    Q_PROPERTY(QColor lighterBackground READ lighterBackground NOTIFY changed)
    Q_PROPERTY(QColor foreground READ foreground NOTIFY changed)
    Q_PROPERTY(QColor brightForeground READ brightForeground NOTIFY changed)
    Q_PROPERTY(QColor secondaryForeground READ secondaryForeground NOTIFY changed)
    Q_PROPERTY(QColor red READ red NOTIFY changed)
    Q_PROPERTY(QColor yellow READ yellow NOTIFY changed)
    Q_PROPERTY(QColor green READ green NOTIFY changed)
    Q_PROPERTY(QColor blue READ blue NOTIFY changed)
    Q_PROPERTY(QColor magenta READ magenta NOTIFY changed)
    Q_PROPERTY(QColor cyan READ cyan NOTIFY changed)
    Q_PROPERTY(QColor orange READ orange NOTIFY changed)
    Q_PROPERTY(bool light READ light NOTIFY changed)
    Q_PROPERTY(QString iconPreference READ iconPreference WRITE setIconPreference NOTIFY iconsChanged)
    Q_PROPERTY(int iconRevision READ iconRevision NOTIFY iconsChanged)
    Q_PROPERTY(QString iconStyle READ iconStyle NOTIFY iconsChanged)
    Q_PROPERTY(int radius READ radius NOTIFY changed)
    // Off with Hyprland's own animations, as Appearance turns them off.
    Q_PROPERTY(bool reduceMotion READ reduceMotion NOTIFY changed)
    // How long dialogs and menus take to open and close, in milliseconds, and
    // the size they grow from: [motion] in Reynard's motion.toml, then in the
    // theme's shell.toml and the user's, which `reynard motion` sets. Nothing
    // moves without Reynard.
    Q_PROPERTY(int openDuration READ openDuration NOTIFY changed)
    Q_PROPERTY(int closeDuration READ closeDuration NOTIFY changed)
    Q_PROPERTY(double closedScale READ closedScale NOTIFY changed)
    // A tooltip's surface and its words, derived from the theme: a step away
    // from the pane and text that reads on it, in light and dark themes alike.
    Q_PROPERTY(QColor tooltipBackground READ tooltipBackground NOTIFY changed)
    Q_PROPERTY(QColor tooltipForeground READ tooltipForeground NOTIFY changed)
    // A folder card's fill: the lighter background, lifted off the pane.
    Q_PROPERTY(QColor folderFill READ folderFill NOTIFY changed)
    // The system's fixed-width font (Reynard's pick of font), by its real
    // family, and how much bigger or smaller than Reynard's default size the
    // system's text is: Stash's sizes are drawn for that default, and scale
    // with it. Followed live once followSystemFont() is called; until then,
    // the application's font at its own size.
    Q_PROPERTY(QString fontFamily READ fontFamily NOTIFY fontChanged)
    Q_PROPERTY(qreal textScale READ textScale NOTIFY fontChanged)

public:
    // `events` is Hyprland's event socket; with neither it nor `hyprctl`
    // given, the running Hyprland's.
    explicit Theme(const QString &currentDirectory = {}, QObject *parent = nullptr, const QString &hyprctl = {},
                   const QString &events = {});
    ~Theme() override;

    QColor accent() const { return color("accent"); }
    QColor accentForeground() const { return m_accentForeground; }
    QColor background() const { return color("background"); }
    QColor darkBackground() const { return color("dark_background"); }
    QColor lighterBackground() const { return m_lighterBackground; }
    QColor foreground() const { return color("foreground"); }
    QColor brightForeground() const { return color("bright_foreground"); }
    QColor secondaryForeground() const { return m_secondaryForeground; }
    QColor red() const { return color("red"); }
    QColor yellow() const { return color("yellow"); }
    QColor green() const { return color("green"); }
    QColor blue() const { return color("blue"); }
    QColor magenta() const { return color("magenta"); }
    QColor cyan() const { return color("cyan"); }
    QColor orange() const { return color("orange"); }
    bool light() const { return m_light; }
    QString iconPreference() const { return m_iconPreference; }
    int iconRevision() const { return m_iconRevision; }
    Q_INVOKABLE QStringList installedIcons() const;
    Q_INVOKABLE QString appIcon(const QString &icon, const QString &desktopId = {}) const;
    QString iconStyle() const { return m_iconStyle; }
    void setIconPreference(const QString &style);
    Q_INVOKABLE QString folderGlyph(const QString &path) const;
    Q_INVOKABLE QString nativeIcon(const QString &name, const QString &mime, bool folder) const;
    int radius() const { return m_radius; }
    bool reduceMotion() const { return m_reduceMotion; }
    int openDuration() const { return qRound(m_motion.open); }
    int closeDuration() const { return qRound(m_motion.close); }
    double closedScale() const { return m_motion.scale; }
    QColor tooltipBackground() const { return m_tooltipBackground; }
    QColor tooltipForeground() const { return m_tooltipForeground; }
    QColor folderFill() const { return m_folderFill; }
    QString fontFamily() const { return m_fontFamily; }
    qreal textScale() const { return m_textScale; }

    // Follows the system's fixed-width font from now on, as the application's
    // font and through fontFamily and textScale: when the platform theme says
    // it changed (qtengine's font or size), when fontconfig's own choice of it
    // does (reynard-font-set rewrites ~/.config/fontconfig/fonts.conf), when
    // Reynard's display text size changes (~/.config/reynard/shell.toml).
    void followSystemFont();
    // How much to scale text drawn for Reynard's default size (11pt) to show
    // it at `points`, kept to what Stash's layout holds.
    static qreal textScaleFor(qreal points);
    // Text scale from a Reynard shell.toml (`[font] base-size`, anchored at
    // 12px = 1.0), clamped to Stash's layout range, or 0 when unset.
    static qreal shellTextScale(const QString &shellConfig);
    // The family fontconfig gives for `family` (an alias like monospace) as
    // its configuration says now, or `family` when it gives none.
    static QString resolveFamily(const QString &family);

    struct Motion {
        double open = 0, close = 0, scale = 1;
        bool operator!=(const Motion &o) const { return open != o.open || close != o.close || scale != o.scale; }
    };
    // [motion] in these TOML files, a later file's values winning.
    static Motion readMotion(const QStringList &paths);

signals:
    void changed();
    void fontChanged();
    void iconsChanged();

private:
    QColor color(const QString &key) const;
    void recomputeColors();
    void reload();
    void reloadIcons();
    QString drawnTemplate(const QString &name) const;
    void refreshRounding();
    void watchFontConfigs(const QString &rearmPrefix = {});
    qreal effectiveTextScale(qreal fixedPoints) const;
    void readSystemFont(bool reloadConfig = true);
    bool eventFilter(QObject *watched, QEvent *event) override;

    QString m_directory;
    // The user's own shell settings, whose motion wins over the theme's.
    QString m_shellConfig;
    QString m_iconSettings, m_iconPreference, m_iconStyle, m_iconOverride, m_iconSource, m_desktopIcons;
    QStringList m_iconConfigs;
    int m_iconRevision = 0;
    QString m_iconTemplates;
    QHash<QString, QString> m_folders;
    mutable QHash<QString, QString> m_nativeIcons;
    QHash<QString, QColor> m_colors;
    bool m_light = false;
    QColor m_lighterBackground;
    QColor m_accentForeground;
    QColor m_secondaryForeground;
    QColor m_tooltipBackground;
    QColor m_tooltipForeground;
    QColor m_folderFill;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QString m_hyprctl;
    int m_radius = 0;
    bool m_reduceMotion = false;
    // Where Reynard keeps its own motion.
    QString m_motionDefaults;
    Motion m_motion;
    QProcess m_roundingProcess;
    QTimer m_roundingTimeout;
    bool m_roundingAgain = false;
    QLocalSocket m_events;
    QString m_fontFamily;
    // The fixed font's family as last asked for, and what it resolved to.
    QString m_requestedFamily, m_resolvedFamily;
    qreal m_textScale = 1;
    bool m_followingFont = false;
    bool m_reloadFontconfig = false;
    QFileSystemWatcher m_fontWatcher;
    QTimer m_fontDebounce;
};
