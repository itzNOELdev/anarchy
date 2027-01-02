// Theme watching follows Omacut (MIT, David Heinemeier Hansson).
#include "theme.h"
#include "pathwatch.h"

#include <QDir>
#include <QEvent>
#include <QFontDatabase>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QIcon>
#include <QMimeDatabase>
#include <QSettings>
#include <QUrl>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>
#include <algorithm>
#include <cmath>
#include <utility>
#include <fontconfig/fontconfig.h>

namespace {

// Used when Reynard isn't installed: a neutral dark surface with Reynard's
// fallback yellow accent, so the app still reads well on its own.
const QHash<QString, QColor> &fallbackColors() {
    static const QHash<QString, QColor> colors{
        {"accent", QColor("#FFD60A")},
        {"background", QColor("#16161a")},
        {"dark_background", QColor("#111114")},
        {"lighter_background", QColor("#232329")},
        {"foreground", QColor("#c8c8d0")},
        {"bright_foreground", QColor("#ececf1")},
        {"red", QColor("#f7768e")},
        {"yellow", QColor("#e0af68")},
        {"green", QColor("#9ece6a")},
        {"blue", QColor("#7aa2f7")},
        {"magenta", QColor("#bb9af7")},
        {"cyan", QColor("#7dcfff")},
        {"orange", QColor("#ff9e64")},
    };
    return colors;
}

double luminance(const QColor &c) {
    auto linear = [](double v) { return v <= .04045 ? v / 12.92 : std::pow((v + .055) / 1.055, 2.4); };
    return .2126 * linear(c.redF()) + .7152 * linear(c.greenF()) + .0722 * linear(c.blueF());
}

QColor mix(const QColor &a, const QColor &b, double t) {
    return QColor::fromRgbF(a.redF() * (1 - t) + b.redF() * t, a.greenF() * (1 - t) + b.greenF() * t,
                            a.blueF() * (1 - t) + b.blueF() * t);
}

double ratio(const QColor &a, const QColor &b) {
    const double x = luminance(a), y = luminance(b);
    return (std::max(x, y) + .05) / (std::min(x, y) + .05);
}

// WCAG's minimum contrast for text. A surface needs much less.
constexpr double textFloor = 4.5;
constexpr double surfaceFloor = 1.4;
// The ground luminance where black and white read equally.
constexpr double midLuminance = .179;
// Bisection steps in ensureRatio, finer than one eight-bit level.
constexpr int bisectionSteps = 18;
// One eight-bit channel's range, so the rounding repair can never step further.
constexpr int channelRange = 255;

// The ink when it already reads at need, else the least mix toward black or
// white that still does once rounded to eight-bit channels.
QColor ensureRatio(const QColor &ink, const QColor &ground, double need) {
    if (ratio(ink, ground) >= need)
        return ink;
    const QColor toward = luminance(ground) > midLuminance ? QColor(Qt::black) : QColor(Qt::white);
    double low = 0, high = 1;
    QColor best = toward;
    for (int i = 0; i < bisectionSteps; ++i) {
        const double middle = (low + high) / 2;
        const QColor candidate = mix(ink, toward, middle);
        if (ratio(candidate, ground) >= need) {
            best = candidate;
            high = middle;
        } else {
            low = middle;
        }
    }
    best = QColor(best.red(), best.green(), best.blue());
    const int step = toward == QColor(Qt::white) ? 1 : -1;
    for (int i = 0; i < channelRange && ratio(best, ground) < need; ++i) {
        const QColor next(qBound(0, best.red() + step, channelRange), qBound(0, best.green() + step, channelRange),
                          qBound(0, best.blue() + step, channelRange));
        if (next == best)
            break;
        best = next;
    }
    return best;
}

struct Palette {
    QHash<QString, QColor> colors;
    bool light = false;
};

Palette readPalette(const QString &path) {
    Palette palette;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return palette;
    const QString text = QString::fromUtf8(file.readAll());
    static const QRegularExpression colorLine(R"re(^\s*([a-z_]+)\s*=\s*["'](#[0-9a-fA-F]{6})["'])re",
                                              QRegularExpression::MultilineOption);
    for (auto it = colorLine.globalMatch(text); it.hasNext();) {
        const auto match = it.next();
        palette.colors.insert(match.captured(1), QColor(match.captured(2)));
    }
    static const QRegularExpression modeLine(R"re(^\s*mode\s*=\s*["']light["'])re",
                                             QRegularExpression::MultilineOption);
    palette.light = modeLine.match(text).hasMatch();
    return palette;
}

} // namespace

Theme::Theme(const QString &directory, QObject *parent, const QString &hyprctl, const QString &events)
    : QObject(parent),
      m_directory(directory.isEmpty() ? QDir::homePath() + "/.local/state/reynard/current" : directory),
      m_shellConfig(directory.isEmpty() ? QDir::homePath() + "/.config/reynard/shell.toml" : directory + "/user-shell.toml") {
    m_fontFamily = QGuiApplication::font().family();
    m_iconSettings = directory.isEmpty()
        ? QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/stash/icons.ini"
        : directory + "/icons.ini";
    if (!directory.isEmpty()) {
        m_iconConfigs << directory + "/qtengine.json";
    } else if (qgetenv("QT_QPA_PLATFORMTHEME") == "qtengine") {
        if (!qEnvironmentVariableIsEmpty("QTENGINE_CONFIG"))
            m_iconConfigs << qEnvironmentVariable("QTENGINE_CONFIG");
        for (const auto &root : QStandardPaths::standardLocations(QStandardPaths::GenericConfigLocation))
            m_iconConfigs << root + "/qtengine/config.json";
    }
    // Include user packs even if the first one is installed after startup.
    auto search = QIcon::themeSearchPaths();
    const auto local = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/icons";
    if (!search.contains(local)) {
        search.prepend(local);
        QIcon::setThemeSearchPaths(search);
    }
    const auto place = [this](QStandardPaths::StandardLocation key, const QString &name) {
        const QString path = QStandardPaths::writableLocation(key);
        if (!path.isEmpty() && path != QDir::homePath())
            m_folders.insert(path, name);
    };
    place(QStandardPaths::DocumentsLocation, "documents");
    place(QStandardPaths::DownloadLocation, "downloads");
    place(QStandardPaths::PicturesLocation, "pictures");
    place(QStandardPaths::MoviesLocation, "videos");
    place(QStandardPaths::MusicLocation, "music");
    place(QStandardPaths::DesktopLocation, "desktop");
    place(QStandardPaths::TemplatesLocation, "templates");
    place(QStandardPaths::PublicShareLocation, "public");
    // Qt doesn't know the newest of them yet.
    QFile userDirs(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/user-dirs.dirs");
    if (userDirs.open(QIODevice::ReadOnly)) {
        static const QRegularExpression projects(R"(^\s*XDG_PROJECTS_DIR="(.+?)/*"\s*$)", QRegularExpression::MultilineOption);
        const QString path = projects.match(QString::fromUtf8(userDirs.readAll())).captured(1).replace("$HOME", QDir::homePath());
        if (path.startsWith('/') && path != QDir::homePath())
            m_folders.insert(path, "projects");
    }
    m_iconTemplates = directory.isEmpty()
        ? qEnvironmentVariable("REYNARD_PATH", "/usr/share/reynard") + "/icons/papercraft"
        : directory + "/papercraft";
    m_motionDefaults = directory.isEmpty()
        ? qEnvironmentVariable("REYNARD_PATH", "/usr/share/reynard") + "/default/reynard/motion.toml"
        : directory + "/motion.toml";
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(80);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { m_debounce.start(); });
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this] { m_debounce.start(); });
    connect(&m_debounce, &QTimer::timeout, this, &Theme::reload);

    // Corners follow Hyprland's effective rounding, which themes and personal
    // overrides can both set, so ask hyprctl rather than reading its config.
    // Without Hyprland the corners stay sharp, like Reynard's default.
    m_hyprctl = !hyprctl.isEmpty() ? hyprctl
              : directory.isEmpty() && !qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE")
                  ? QStandardPaths::findExecutable("hyprctl") : QString();
    m_roundingTimeout.setSingleShot(true);
    m_roundingTimeout.setInterval(500);
    connect(&m_roundingTimeout, &QTimer::timeout, &m_roundingProcess, &QProcess::kill);
    connect(&m_roundingProcess, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        m_roundingTimeout.stop();
        // No finished() follows a start that failed, and another try would
        // fail the same way.
        if (error == QProcess::FailedToStart)
            m_roundingAgain = false;
    });
    connect(&m_roundingProcess, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        m_roundingTimeout.stop();
        // Asked again meanwhile: what this read says may already be old.
        if (std::exchange(m_roundingAgain, false)) {
            refreshRounding();
            return;
        }
        if (code != 0 || status != QProcess::NormalExit)
            return;
        // One JSON object per option. An answer that is missing or makes no
        // sense leaves that option as it was.
        int radius = m_radius;
        bool reduceMotion = m_reduceMotion;
        static const QRegularExpression object(R"(\{[^{}]*\})");
        for (const auto &match : object.globalMatch(QString::fromUtf8(m_roundingProcess.readAllStandardOutput()))) {
            const auto option = QJsonDocument::fromJson(match.captured().toUtf8()).object();
            if (option.value("option").toString() == "animations:enabled")
                reduceMotion = !option.value("bool").toBool(!reduceMotion);
            else
                radius = option.value("int").toInt(-1) < 0 ? radius : option.value("int").toInt();
        }
        if (radius != m_radius || reduceMotion != m_reduceMotion) {
            m_radius = radius;
            m_reduceMotion = reduceMotion;
            emit changed();
        }
    });
    if (!m_hyprctl.isEmpty()) {
        // Read again when Hyprland has read its config again, which is how a
        // theme switch or an edit reaches the rounding, rather than asking
        // every second. A change made live (hyprctl eval) says nothing, so
        // it's read again when Stash is back too.
        const QString socket = !events.isEmpty() || !hyprctl.isEmpty()
                                   ? events
                                   : qEnvironmentVariable("XDG_RUNTIME_DIR") + "/hypr/"
                                         + qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE") + "/.socket2.sock";
        connect(&m_events, &QLocalSocket::readyRead, this, [this] {
            bool reloaded = false;
            while (m_events.canReadLine())
                reloaded |= m_events.readLine().startsWith("configreloaded>>");
            if (reloaded)
                refreshRounding();
        });
        m_events.connectToServer(socket, QIODevice::ReadOnly);
        connect(qGuiApp, &QGuiApplication::applicationStateChanged, this, [this](Qt::ApplicationState state) {
            if (state == Qt::ApplicationActive)
                refreshRounding();
        });
    }
    recomputeColors();
    reload();
}

Theme::~Theme() {
    // Ending a read here must not start another, nor reach members
    // already gone.
    disconnect(&m_roundingProcess, nullptr, this, nullptr);
    if (m_roundingProcess.state() != QProcess::NotRunning) {
        m_roundingProcess.kill();
        m_roundingProcess.waitForFinished(1000);
    }
}

void Theme::refreshRounding() {
    if (m_hyprctl.isEmpty())
        return;
    if (m_roundingProcess.state() != QProcess::NotRunning) {
        m_roundingAgain = true;
        return;
    }
    m_roundingProcess.start(m_hyprctl, {"-j", "--batch", "getoption decoration:rounding ; getoption animations:enabled"});
    m_roundingTimeout.start();
}

QColor Theme::color(const QString &key) const {
    if (const auto it = m_colors.constFind(key); it != m_colors.constEnd())
        return *it;
    // Older themes may lack the derived backgrounds; fall back to the base.
    if (key.endsWith("background") && m_colors.contains("background"))
        return m_colors.value("background");
    if (key.endsWith("foreground") && m_colors.contains("foreground"))
        return m_colors.value("foreground");
    return fallbackColors().value(key, QColor("#888888"));
}

// Derived colors are computed once per palette load so QML bindings don't
// rerun luminance and WCAG contrast bisection on every tile or tooltip read.
void Theme::recomputeColors() {
    const QColor bg = background();
    const QColor fg = foreground();
    const QColor lighter = color("lighter_background");
    m_lighterBackground = qAbs(luminance(lighter) - luminance(bg)) > 0.004 ? lighter : mix(bg, fg, 0.08);
    // Black or white, whichever reads on the accent (WCAG relative luminance).
    m_accentForeground = luminance(accent()) > midLuminance ? QColor("black") : QColor("white");
    // Themes' own dim foregrounds are often too faint for small text, so derive a
    // secondary color by mixing the foreground toward the background, keeping
    // roughly a 4.5:1 contrast for metadata and labels.
    m_secondaryForeground = mix(bg, fg, 0.68);
    // A tooltip is a small surface over the pane: darker in light themes,
    // lighter in dark ones, lifted just enough to read as a card.
    const QColor tipBase = m_light ? darkBackground() : m_lighterBackground;
    m_tooltipBackground = ensureRatio(tipBase, bg, surfaceFloor);
    // Tooltip words: the theme's foreground, raised to textFloor on that surface.
    m_tooltipForeground = ensureRatio(fg, m_tooltipBackground, textFloor);
    // A folder card's fill: the lighter background, raised to surfaceFloor so the
    // card stands off the pane on themes where the two nearly match (#24).
    m_folderFill = ensureRatio(m_lighterBackground, bg, surfaceFloor);
}

Theme::Motion Theme::readMotion(const QStringList &paths) {
    Motion motion;
    static const QRegularExpression entry(R"(^(open|close|scale)\s*=\s*([0-9.]+)\s*(#.*)?$)");
    for (const QString &path : paths) {
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly))
            continue;
        bool inMotion = false;
        for (const QString &line : QString::fromUtf8(file.readAll()).split('\n')) {
            const QString text = line.trimmed();
            if (text.startsWith('['))
                inMotion = text.section('#', 0, 0).trimmed() == "[motion]";
            const auto match = entry.match(text);
            bool ok = false;
            const double value = match.captured(2).toDouble(&ok);
            if (!inMotion || !ok)
                continue;
            if (match.captured(1) == "scale")
                motion.scale = qBound(0.9, value, 1.0);
            else
                (match.captured(1) == "open" ? motion.open : motion.close) = qBound(0.0, value, 500.0);
        }
    }
    return motion;
}

// Stash can follow Reynard's set or pick a file icon style of its own.
// Original uses the platform's freedesktop theme, including its fallbacks.
QStringList Theme::installedIcons() const {
    QStringList names;
    for (const auto &path : QIcon::themeSearchPaths()) {
        const QDir root(path);
        for (const auto &name : root.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            if (name == "hicolor" || name == "default" || names.contains(name))
                continue;
            // A mouse cursor theme has an index too, but no folders of icons.
            const QSettings index(root.filePath(name + "/index.theme"), QSettings::IniFormat);
            if (index.contains("Icon Theme/Directories"))
                names.append(name);
        }
    }
    names.sort(Qt::CaseInsensitive);
    return names;
}

void Theme::reloadIcons() {
    const QString preference = QSettings(m_iconSettings, QSettings::IniFormat).value("style", "desktop").toString();
    // Reynard writes the name once a set is picked. Until then the set is
    // Papercraft, as reynard-icons-current says.
    QFile picked(m_directory + "/icons.name");
    m_desktopIcons = picked.open(QIODevice::ReadOnly) ? QString::fromUtf8(picked.readLine()).trimmed() : QString();
    if (m_desktopIcons.isEmpty() || m_desktopIcons == "desktop")
        m_desktopIcons = "papercraft";
    QString style = preference;
    QString overrideName;
    if (style.startsWith("theme:")) {
        overrideName = style.mid(6);
        style = "native";
    } else if (style == "desktop") {
        style = m_desktopIcons;
        // Reynard sets may contain only launchers. Leave Qt in charge of
        // the platform theme unless the set also names an installed pack.
        if (style != "original" && style != "symbolic" && style != "papercraft") {
            for (const auto &name : installedIcons())
                if (!name.compare(style, Qt::CaseInsensitive))
                    overrideName = name;
        }
    }
    if (preference == "desktop" && overrideName.isEmpty() && style != "symbolic" && style != "papercraft") {
        for (const auto &path : m_iconConfigs) {
            QFile config(path);
            if (!config.open(QIODevice::ReadOnly))
                continue;
            const auto settings = QJsonDocument::fromJson(config.readAll()).object();
            overrideName = settings.value("theme").toObject().value("iconTheme").toString();
            // Match Moult's light/dark variant when the pack supplies one.
            if (!overrideName.isEmpty()) {
                auto base = overrideName;
                if (base.endsWith("-dark", Qt::CaseInsensitive))
                    base.chop(5);
                const auto wanted = m_light ? base : base + "-dark";
                for (const auto &name : installedIcons())
                    if (!name.compare(wanted, Qt::CaseInsensitive))
                        overrideName = name;
            }
            break;
        }
    }
    if (overrideName != m_iconOverride) {
        m_iconOverride = overrideName;
        QIcon::setThemeName(overrideName); // Empty restores live platform selection.
    }
    const QString platform = QIcon::themeName();
    QFile revision(m_directory + "/icons.revision");
    const QString source = platform + "/" + style + "/" + m_desktopIcons + "/" +
        (revision.open(QIODevice::ReadOnly) ? QString::fromUtf8(revision.readLine()) : QString());
    if (style != "papercraft" && style != "symbolic")
        style = "native";
    if (source == m_iconSource && preference == m_iconPreference)
        return;
    m_iconSource = source;
    ++m_iconRevision;
    m_nativeIcons.clear();
    m_iconStyle = style;
    m_iconPreference = preference;
    emit iconsChanged();
}

// The desktop draws the set it uses. Papercraft picked for Stash alone is drawn
// here, from the same templates in the same colors, which the desktop leaves
// beside its icons whichever set it has.
QString Theme::drawnTemplate(const QString &name) const {
    QFile file(m_iconTemplates + "/" + name + ".svg.tpl");
    QFile roles(m_directory + "/icons.roles");
    if (!file.open(QIODevice::ReadOnly) || !roles.open(QIODevice::ReadOnly))
        return {};
    QString svg = QString::fromUtf8(file.readAll());
    for (const QString &line : QString::fromUtf8(roles.readAll()).split('\n')) {
        const QStringList words = line.simplified().split(' ');
        if (words.size() == 3 && words.first() == "color")
            svg.replace("{{ icon_" + words.at(1) + " }}", words.at(2));
    }
    if (svg.contains("{{"))
        return {};
    return "data:image/svg+xml;base64," + QString::fromLatin1(svg.toUtf8().toBase64());
}

void Theme::setIconPreference(const QString &style) {
    QSettings settings(m_iconSettings, QSettings::IniFormat);
    settings.setValue("style", style);
    settings.sync();
    reloadIcons();
}

QString Theme::folderGlyph(const QString &path) const {
    if (const auto it = m_folders.constFind(path); it != m_folders.cend())
        return *it;
    // Others are known by name, in the home folder and in the folders above. A
    // "fonts" or "code" further down is more likely part of something else.
    static const QHash<QString, QString> known = [] {
        const QList<std::pair<QString, QStringList>> kinds{
            {"apps", {"apps", "applications", "appimages", "programs", "software"}},
            {"archives", {"archive", "archives"}},
            {"backups", {"backup", "backups"}},
            {"books", {"book", "books", "ebooks", "library", "comics", "manga"}},
            {"camera", {"camera", "dcim", "photos"}},
            {"cloud", {"cloud", "dropbox", "google drive", "googledrive", "mega", "nextcloud", "onedrive", "owncloud", "proton drive", "sync", "syncthing"}},
            {"code", {"code", "coding", "dev", "developer", "development", "git", "github", "gitlab", "programming", "repos", "repositories", "scripts", "source", "src"}},
            {"fonts", {"fonts"}},
            {"games", {"game", "games", "roms", "steam"}},
            {"notes", {"journal", "notes", "obsidian", "vault"}},
            {"projects", {"project", "projects"}},
            {"recordings", {"audio", "podcasts", "recordings", "voice memos"}},
            {"school", {"college", "courses", "homework", "school", "studies", "study", "uni", "university"}},
            {"screenshots", {"screenshot", "screenshots"}},
            {"themes", {"themes"}},
            {"wallpapers", {"backgrounds", "wallpaper", "wallpapers"}},
            {"work", {"business", "job", "office", "work"}}};
        QHash<QString, QString> names;
        for (const auto &[kind, folders] : kinds)
            for (const QString &folder : folders)
                names.insert(folder, kind);
        return names;
    }();
    const auto kind = known.constFind(path.section('/', -1).toLower());
    if (kind == known.cend())
        return QStringLiteral("folder");
    const QString parent = path.section('/', 0, -2);
    return parent == QDir::homePath() || m_folders.contains(parent) ? *kind : QStringLiteral("folder");
}

QString Theme::nativeIcon(const QString &name, const QString &mime, bool folder) const {
    const QString key = (folder ? "folder/" : "file/") + name + "/" + mime;
    if (const auto it = m_nativeIcons.constFind(key); it != m_nativeIcons.cend())
        return *it;
    QStringList names;
    if (folder) {
        if (name == "desktop")
            names << "user-desktop";
        else if (name != "folder")
            names << "folder-" + (name == "downloads" ? "download" : name == "public" ? "publicshare" : name);
        names << "folder";
    } else if (!mime.isEmpty()) {
        const auto type = QMimeDatabase().mimeTypeForName(mime);
        names << type.iconName() << type.genericIconName() << "application-x-generic" << "text-x-generic";
    } else {
        static const QHash<QString, QString> places{
            {"drive", "drive-harddisk"}, {"trash", "user-trash"}, {"recent", "document-open-recent"},
            {"peer", "computer"}, {"tailnet", "network-workgroup"},
            {"back", "go-previous"}, {"forward", "go-next"}, {"search", "edit-find"},
            {"close", "window-close"}, {"eject", "media-eject"}, {"palette", "preferences-desktop-icons"},
            {"grid", "view-grid"}, {"list", "view-list-details"}, {"columns", "view-file-columns"},
            {"play", "media-playback-start"}, {"pause", "media-playback-pause"}, {"open", "document-open"}};
        names << places.value(name);
    }
    QString chosen;
    // Those the desktop drew carry the user's own changes to the set.
    if (m_iconPreference == "desktop" || m_iconPreference == m_desktopIcons) {
        for (const auto &candidate : names) {
            if (candidate.isEmpty() || candidate.contains('/'))
                continue;
            const auto file = m_directory + "/icons/" + candidate + ".svg";
            if (QFileInfo::exists(file)) {
                chosen = QUrl::fromLocalFile(file).toString() + "?v=" + QString::number(m_iconRevision);
                break;
            }
        }
    }
    for (const auto &candidate : names) {
        if (!chosen.isEmpty() || m_iconStyle != "papercraft" || !folder)
            break;
        chosen = drawnTemplate(candidate);
    }
    for (const auto &candidate : names) {
        if (!chosen.isEmpty() || m_iconStyle != "native")
            break;
        if (!candidate.isEmpty() && QIcon::hasThemeIcon(candidate)) {
            chosen = QStringLiteral("image://native-icon/%1/%2").arg(m_iconRevision).arg(candidate);
            break;
        }
    }
    m_nativeIcons.insert(key, chosen);
    return chosen;
}

// Resolve a desktop app's icon in the same icon style Stash is using: prefer
// the active Reynard/Papercraft themed SVG (and user overrides in `icons/`),
// falling back to an absolute icon path or `QIcon::hasThemeIcon` only when
// the themed set doesn't supply one.
QString Theme::appIcon(const QString &icon, const QString &desktopId) const {
    const QString key = "app/" + icon + "/" + desktopId;
    if (const auto it = m_nativeIcons.constFind(key); it != m_nativeIcons.cend())
        return *it;
    QStringList names;
    if (!icon.isEmpty() && !icon.contains('/'))
        names << icon;
    if (!desktopId.isEmpty()) {
        QString base = desktopId;
        if (base.endsWith(QLatin1String(".desktop"), Qt::CaseInsensitive))
            base.chop(8);
        if (!base.isEmpty() && !base.contains('/') && !names.contains(base))
            names << base;
    }
    QString chosen;
    const bool followDesktop = m_iconPreference == "desktop" || m_iconPreference == m_desktopIcons;
    if (followDesktop || m_iconStyle == "papercraft") {
        if (followDesktop) {
            for (const auto &candidate : names) {
                const auto file = m_directory + "/icons/" + candidate + ".svg";
                if (QFileInfo::exists(file)) {
                    chosen = QUrl::fromLocalFile(file).toString() + "?v=" + QString::number(m_iconRevision);
                    break;
                }
            }
        }
        for (const auto &candidate : names) {
            if (!chosen.isEmpty() || m_iconStyle != "papercraft")
                break;
            chosen = drawnTemplate(candidate);
        }
    }
    if (chosen.isEmpty() && icon.startsWith('/') && QFileInfo::exists(icon))
        chosen = QUrl::fromLocalFile(icon).toString();
    if (chosen.isEmpty()) {
        for (const auto &candidate : names) {
            if (QIcon::hasThemeIcon(candidate)) {
                chosen = QStringLiteral("image://native-icon/%1/%2").arg(m_iconRevision).arg(candidate);
                break;
            }
        }
    }
    m_nativeIcons.insert(key, chosen);
    return chosen;
}

void Theme::reload() {
    refreshRounding();
    // A theme switch replaces symlinks and files, so watch the parents too and
    // re-arm after every change. Watching the nearest existing ancestor means
    // installing Reynard later works without restarting the app.
    armPathWatch(m_watcher, m_iconConfigs + QStringList{m_directory, m_directory + "/theme", m_directory + "/theme/colors.toml",
                             m_directory + "/theme/shell.toml", QFileInfo(m_shellConfig).absolutePath(),
                             m_shellConfig, m_directory + "/icons.name", m_directory + "/icons.revision", m_iconSettings}, true);
    const Palette palette = readPalette(m_directory + "/theme/colors.toml");
    const Motion motion = readMotion({m_motionDefaults, m_directory + "/theme/shell.toml", m_shellConfig});
    if (motion != m_motion || palette.colors != m_colors || palette.light != m_light) {
        m_motion = motion;
        m_colors = palette.colors;
        m_light = palette.light;
        recomputeColors();
        emit changed();
    }
    reloadIcons();
    if (m_followingFont)
        readSystemFont(false);
}

// Stash's text sizes are drawn for Reynard's default text size, 11pt, at
// which its base text is 13px; the system's size scales them from 0.75x up to
// 2.0x so every stop of `reynard display text size` (9–20px) and accessibility
// scaling fits without clipping.
static constexpr qreal designPoints = 11;
static constexpr int designPixels = 13;
// Reynard's shell text size (`reynard display text size`) anchors 12px == 1.0.
static constexpr qreal shellDefaultPixels = 12;
static constexpr qreal minTextScale = 0.75;
static constexpr qreal maxTextScale = 2.0;

qreal Theme::textScaleFor(qreal points) {
    return points > 0 ? std::clamp(points / designPoints, minTextScale, maxTextScale) : 1.0;
}

qreal Theme::shellTextScale(const QString &shellConfig) {
    QFile file(shellConfig);
    if (!file.open(QIODevice::ReadOnly))
        return 0;
    bool inFont = false;
    while (!file.atEnd()) {
        QString line = QString::fromUtf8(file.readLine());
        if (const qsizetype comment = line.indexOf('#'); comment >= 0)
            line.truncate(comment);
        line = line.trimmed();
        if (line.isEmpty())
            continue;
        if (line.startsWith('[')) {
            inFont = (line == QLatin1String("[font]"));
            continue;
        }
        if (!inFont)
            continue;
        const qsizetype eq = line.indexOf('=');
        if (eq < 0 || line.left(eq).trimmed() != QLatin1String("base-size"))
            continue;
        bool ok = false;
        const qreal pixels = line.mid(eq + 1).trimmed().toDouble(&ok);
        return ok && pixels > 0 ? std::clamp(pixels / shellDefaultPixels, minTextScale, maxTextScale) : 0;
    }
    return 0;
}

static QString matchFamily(FcConfig *config, const QString &family) {
    QString resolved = family;
    if (FcPattern *pattern = FcNameParse(reinterpret_cast<const FcChar8 *>(family.toUtf8().constData()))) {
        FcConfigSubstitute(config, pattern, FcMatchPattern);
        FcDefaultSubstitute(pattern);
        FcResult result;
        if (FcPattern *match = FcFontMatch(config, pattern, &result)) {
            FcChar8 *name = nullptr;
            if (FcPatternGetString(match, FC_FAMILY, 0, &name) == FcResultMatch && name)
                resolved = QString::fromUtf8(reinterpret_cast<const char *>(name));
            FcPatternDestroy(match);
        }
        FcPatternDestroy(pattern);
    }
    return resolved;
}

QString Theme::resolveFamily(const QString &family) {
    // Asked of a configuration loaded afresh, rather than of the one Qt read
    // when Stash started, so a choice made since (reynard-font-set) counts,
    // and Qt's own is left alone.
    FcConfig *config = FcInitLoadConfigAndFonts();
    if (!config)
        return family;
    const QString resolved = matchFamily(config, family);
    FcConfigDestroy(config);
    return resolved;
}

void Theme::watchFontConfigs(const QString &rearmPrefix) {
    // reynard-font-set rewrites ~/.config/fontconfig/fonts.conf and
    // reynard-display-text-size replaces ~/.config/reynard/shell.toml via
    // atomic rename (mktemp + mv), so watch each directory (or nearest
    // existing ancestor when Reynard's config dir isn't made yet) and re-arm
    // the changed tree without dropping the other tree's watch.
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    armPathWatch(m_fontWatcher, {config + "/fontconfig", config + "/fontconfig/fonts.conf",
                                 config + "/reynard", config + "/reynard/shell.toml"},
                 false, rearmPrefix);
}

void Theme::followSystemFont() {
    m_followingFont = true;
    m_fontDebounce.setSingleShot(true);
    m_fontDebounce.setInterval(80);
    connect(&m_fontDebounce, &QTimer::timeout, this, [this] {
        readSystemFont(std::exchange(m_reloadFontconfig, false));
    });
    // Watch both fontconfig (reynard-font-set) and ~/.config/reynard/shell.toml
    // (reynard-display-text-size) on one watcher; only fontconfig changes need
    // a full fontconfig reload, while shell.toml changes only re-read the scale.
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    const QString fontconfig = config + "/fontconfig";
    const QString reynard = config + "/reynard";
    QDir().mkpath(fontconfig);
    watchFontConfigs();
    const auto onFontWatchChanged = [this, fontconfig, reynard](const QString &changed) {
        const auto fontconfigWatches = [&] {
            QStringList paths;
            for (const QString &p : m_fontWatcher.files() + m_fontWatcher.directories())
                if (p == fontconfig || p.startsWith(fontconfig + '/'))
                    paths << p;
            paths.sort();
            return paths;
        };
        const bool isFontconfig = changed == fontconfig || changed.startsWith(fontconfig + '/');
        const QStringList before = isFontconfig ? QStringList() : fontconfigWatches();
        watchFontConfigs(isFontconfig ? fontconfig : reynard);
        if (isFontconfig || fontconfigWatches() != before)
            m_reloadFontconfig = true;
        m_fontDebounce.start();
    };
    connect(&m_fontWatcher, &QFileSystemWatcher::directoryChanged, this, onFontWatchChanged);
    connect(&m_fontWatcher, &QFileSystemWatcher::fileChanged, this, onFontWatchChanged);

    // The platform theme (qtengine) tells each window when its fonts change.
    qApp->installEventFilter(this);
    // At startup Qt has already loaded the current fontconfig; only live
    // changes need to parse fontconfig and all system fonts afresh.
    readSystemFont(false);
}

bool Theme::eventFilter(QObject *watched, QEvent *event) {
    if (event->type() == QEvent::ThemeChange) {
        m_debounce.start();
        m_reloadFontconfig = true;
        m_fontDebounce.start();
    }
    return QObject::eventFilter(watched, event);
}

qreal Theme::effectiveTextScale(qreal fixedPoints) const {
    const QString userShell = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/reynard/shell.toml";
    if (const qreal scale = shellTextScale(userShell); scale > 0)
        return scale;
    if (const qreal scale = shellTextScale(m_directory + "/theme/shell.toml"); scale > 0)
        return scale;
    const qreal points = fixedPoints > 0 ? fixedPoints : designPoints;
    return textScaleFor(points);
}

void Theme::readSystemFont(bool reloadConfig) {
    const QFont fixed = QFontDatabase::systemFont(QFontDatabase::FixedFont);
    // A size-only update keeps the family last resolved: the configuration
    // Qt started with may predate a fonts.conf change resolved since.
    QString family = !reloadConfig && fixed.family() == m_requestedFamily ? m_resolvedFamily : QString();
    if (family.isEmpty() && !reloadConfig) {
        if (FcConfig *current = FcConfigGetCurrent())
            family = matchFamily(current, fixed.family());
    }
    if (family.isEmpty())
        family = resolveFamily(fixed.family());
    m_requestedFamily = fixed.family();
    m_resolvedFamily = family;
    const qreal scale = effectiveTextScale(fixed.pointSizeF());
    QFont font(family);
    font.setStyleHint(QFont::Monospace);
    font.setPixelSize(qRound(designPixels * scale));
    // New controls and dialogs take the application's font; what's on screen
    // follows fontFamily and textScale.
    if (font != QGuiApplication::font())
        QGuiApplication::setFont(font);
    if (family != m_fontFamily || !qFuzzyCompare(scale, m_textScale)) {
        m_fontFamily = family;
        m_textScale = scale;
        emit fontChanged();
    }
}
