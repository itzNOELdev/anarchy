// What Anarchy lets a person change that the rest of Settings didn't cover:
// its own on/off flags, the window look its toggles leave alone, the shell's
// look in shell.toml, the options of the bar's widgets, the weather's place,
// and the hooks that run when something happens.
#include "store.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>

static QString tr(const char *text) { return QCoreApplication::translate("Store", text); }

static const QRegularExpression &screensaverName() {
    static const QRegularExpression name("^[a-z0-9][a-z0-9-]*$");
    return name;
}

static QString fileText(const QString &path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

static QString saveText(const QString &path, const QString &text) {
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile f(path);
    const QByteArray data = text.toUtf8();
    if (!f.open(QIODevice::WriteOnly) || f.write(data) != data.size() || !f.commit())
        return tr("Could not write %1").arg(path);
    return {};
}

// --- shell.toml -----------------------------------------------------------------------
//
// The shell reads ~/.config/anarchy/shell.toml over the theme's own, key by
// key, and follows the file as it changes. Settings edits one line at a time,
// so comments and everything else stay as the person left them.

static const QRegularExpression tableLine(R"(^\s*\[([^\[\]]+)\]\s*(#.*)?$)");

static QRegularExpression keyLine(const QString &key) {
    return QRegularExpression("^(\\s*)" + QRegularExpression::escape(key) + "\\s*=\\s*(.*)$");
}

// A value without the comment after it; strings keep what is inside quotes.
static QString literalOf(const QString &rest) {
    const QString r = rest.trimmed();
    if (r.startsWith('"')) {
        const int end = r.indexOf('"', 1);
        return end > 0 ? r.left(end + 1) : r;
    }
    const int hash = r.indexOf('#');
    return (hash >= 0 ? r.left(hash) : r).trimmed();
}

QString Store::tomlValue(const QString &text, const QString &table, const QString &key) {
    QString current;
    const QRegularExpression line = keyLine(key);
    for (const QString &l : text.split('\n')) {
        const auto t = tableLine.match(l);
        if (t.hasMatch()) {
            current = t.captured(1).trimmed();
            continue;
        }
        if (current != table)
            continue;
        const auto m = line.match(l);
        if (m.hasMatch())
            return literalOf(m.captured(2));
    }
    return {};
}

QString Store::withTomlValue(const QString &text, const QString &table, const QString &key, const QString &literal) {
    QStringList lines = text.isEmpty() ? QStringList() : text.split('\n');
    const bool endsWithNewline = text.endsWith('\n');
    if (endsWithNewline)
        lines.removeLast();
    const QRegularExpression line = keyLine(key);
    QString current;
    int tableAt = -1, lastInTable = -1;
    for (int i = 0; i < lines.size(); ++i) {
        const auto t = tableLine.match(lines[i]);
        if (t.hasMatch()) {
            current = t.captured(1).trimmed();
            if (current == table) {
                tableAt = i;
                lastInTable = i;
            }
            continue;
        }
        if (current != table)
            continue;
        if (!lines[i].trimmed().isEmpty())
            lastInTable = i;
        const auto m = line.match(lines[i]);
        if (m.hasMatch()) {
            if (literal.isEmpty())
                lines.removeAt(i);
            else
                lines[i] = m.captured(1) + key + " = " + literal;
            return lines.join('\n') + "\n";
        }
    }
    if (literal.isEmpty())
        return text;
    if (tableAt >= 0) {
        lines.insert(lastInTable + 1, key + " = " + literal);
    } else {
        if (!lines.isEmpty() && !lines.last().trimmed().isEmpty())
            lines << QString();
        lines << "[" + table + "]" << key + " = " + literal;
    }
    return lines.join('\n') + "\n";
}

// The value the shell uses: the person's own, else the theme's.
QString Store::shellToml(const QString &table, const QString &key) const {
    const QString mine = tomlValue(fileText(m_paths.config + "/anarchy/shell.toml"), table, key);
    if (!mine.isEmpty())
        return mine;
    return tomlValue(fileText(m_paths.state + "/anarchy/current/theme/shell.toml"), table, key);
}

QString Store::setShellToml(const QString &table, const QString &key, const QString &literal) {
    const QString path = m_paths.config + "/anarchy/shell.toml";
    QMutexLocker lock(&m_stateLock);
    const QString before = fileText(path);
    const QString after = withTomlValue(before, table, key, literal);
    if (after == before)
        return {};
    return saveText(path, after);
}

static QString numberLiteral(double v) {
    QString s = QString::number(v, 'f', 2);
    while (s.contains('.') && (s.endsWith('0') || s.endsWith('.')))
        s.chop(1);
    return s;
}

// --- Settings -------------------------------------------------------------------------

void Store::buildAnarchy() {
    // A flag file in Anarchy's toggles directory, set with anarchy-toggle.
    auto anarchyFlag = [this](const QString &id, const QString &pane, const QString &label, const QString &name,
                              bool inverted) {
        Setting s;
        s.id = id;
        s.pane = pane;
        s.type = "bool";
        s.label = label;
        s.read = [this, name, inverted] { return QVariant(flag(name) != inverted); };
        s.write = [this, name, inverted](const QVariant &v) {
            return runOk("anarchy-toggle", {name, v.toBool() != inverted ? "on" : "off"});
        };
        add(s);
    };

    // ---- Wallpaper, theme, and icons ------------------------------------------------
    {
        Setting s;
        s.id = "appearance.icons"; s.pane = "appearance"; s.type = "choice";
        s.label = "Icon set";
        s.choicesList = "iconSets";
        s.read = [this] { return QVariant(output("anarchy-icons-current", {})); };
        s.write = [this](const QVariant &v) {
            static const QRegularExpression valid("^[A-Za-z0-9_][A-Za-z0-9 ._+-]*$");
            const QString name = v.toString().trimmed();
            if (!valid.match(name).hasMatch() || name.contains(".."))
                return tr("Unknown icon set %1").arg(name);
            return runOk("anarchy-icons-set", {name}, 60000);
        };
        add(s);
    }
    {
        Setting s;
        s.id = "appearance.matchIcons"; s.pane = "appearance"; s.type = "bool";
        s.label = "Match other apps to the theme";
        s.read = [this] { return QVariant(flag("match-icons")); };
        s.write = [this](const QVariant &v) {
            return runOk("anarchy-icons-match", {v.toBool() ? "on" : "off"});
        };
        add(s);
    }
    {
        Setting s;
        s.id = "appearance.cursors"; s.pane = "appearance"; s.type = "choice";
        s.label = "Mouse cursor";
        s.choicesList = "cursorSets";
        s.read = [this] { return QVariant(output("anarchy-cursors", {"current"})); };
        s.write = [this](const QVariant &v) {
            static const QRegularExpression valid("^[A-Za-z0-9_][A-Za-z0-9 ._+-]*$");
            if (!valid.match(v.toString()).hasMatch())
                return tr("Unknown cursor set %1").arg(v.toString());
            return runOk("anarchy-cursors", {"set", v.toString()}, 60000);
        };
        add(s);
    }
    {
        Setting s;
        s.id = "appearance.backgroundLoops"; s.pane = "wallpaper"; s.type = "choice";
        s.label = "Play looping wallpapers";
        s.choices = QVariantList{"auto", "on", "off"};
        s.read = [this] { return QVariant(output("anarchy-theme-bg-loops", {})); };
        s.write = [this](const QVariant &v) { return runOk("anarchy-theme-bg-loops", {v.toString()}, 10000); };
        add(s);
    }
    {
        Setting s;
        s.id = "lock.screensaverName"; s.pane = "lock"; s.type = "choice";
        s.label = "Which screensaver";
        s.choicesList = "screensavers";
        s.read = [this] { return QVariant(output("anarchy-screensaver-current", {})); };
        // Picked without starting it: undo, an import, and Sync set this too.
        s.write = [this](const QVariant &v) {
            if (!screensaverName().match(v.toString()).hasMatch())
                return tr("Unknown screensaver %1").arg(v.toString());
            return runOk("anarchy-screensaver-set", {v.toString(), "--quiet"}, 10000);
        };
        add(s);
    }
    {
        Setting s;
        s.id = "appearance.backgroundIntros"; s.pane = "wallpaper"; s.type = "bool";
        s.label = "Play a theme's intro video";
        s.read = [this] { return QVariant(!flag("background-intros-off")); };
        s.write = [this](const QVariant &v) {
            return runOk("anarchy-theme-bg-intro", {v.toBool() ? "enable" : "disable"});
        };
        add(s);
    }
    anarchyFlag("appearance.themeSync", "appearance", "Send theme changes to your herdr machines", "herdr-theme-sync", false);
    anarchyFlag("appearance.themeVscode", "appearance", "Theme VS Code", "skip-vscode-theme-changes", true);
    anarchyFlag("appearance.themeCursor", "appearance", "Theme Grok Build", "skip-cursor-theme-changes", true);
    anarchyFlag("appearance.themeCodium", "appearance", "Theme VSCodium", "skip-codium-theme-changes", true);
    anarchyFlag("appearance.themeRscode", "appearance", "Theme RSCode", "skip-rscode-theme-changes", true);
    anarchyFlag("appearance.themeZed", "appearance", "Theme Zed", "skip-zed-theme-changes", true);
    anarchyFlag("appearance.themeSublime", "appearance", "Theme Sublime Text", "skip-sublime-theme-changes", true);
    anarchyFlag("appearance.themeFirefox", "appearance", "Theme Firefox", "skip-firefox-theme-changes", true);
    anarchyFlag("appearance.themeZen", "appearance", "Theme Zen Browser", "skip-zen-theme-changes", true);
    anarchyFlag("appearance.themeGtk", "appearance", "Theme GTK apps", "skip-gtk-theme-changes", true);

    // ---- The shell's look (shell.toml) ----------------------------------------------
    auto tomlNumber = [this](const QString &id, const QString &pane, const QString &label, const QString &table,
                             const QString &key, double fallback, double min, double max, double step, bool integer) {
        Setting s;
        s.id = id;
        s.pane = pane;
        s.type = integer ? "int" : "real";
        s.label = label;
        s.min = min;
        s.max = max;
        s.step = step;
        s.read = [this, table, key, fallback, integer] {
            bool ok = false;
            const double v = shellToml(table, key).toDouble(&ok);
            const double value = ok ? v : fallback;
            return integer ? QVariant(qRound(value)) : QVariant(value);
        };
        s.write = [this, table, key](const QVariant &v) {
            return setShellToml(table, key, numberLiteral(v.toDouble()));
        };
        add(s);
    };
    tomlNumber("bar.height", "bar", "Bar height", "bar", "size-horizontal", 26, 18, 48, 1, true);
    tomlNumber("bar.sideWidth", "bar", "Bar width on the side of the screen", "bar", "size-vertical", 28, 18, 56, 1, true);
    tomlNumber("bar.backgroundAlpha", "bar", "Bar background opacity", "bar", "background-alpha", 1, 0.2, 1, 0.05, false);
    tomlNumber("appearance.spacingScale", "fonts", "Spacing in the shell", "spacing", "scale", 1, 0.75, 1.5, 0.05, false);
    {
        Setting s;
        s.id = "bar.scaleWithFont"; s.pane = "bar"; s.type = "bool"; s.label = "Bar grows with the text size";
        s.read = [this] { return QVariant(shellToml("bar", "scale-with-font") != "false"); };
        s.write = [this](const QVariant &v) { return setShellToml("bar", "scale-with-font", v.toBool() ? "true" : "false"); };
        add(s);
    }

    // ---- Desktop --------------------------------------------------------------------
    {
        Setting s;
        s.id = "desktop.fullscreenDesktop"; s.pane = "desktop"; s.type = "bool";
        s.label = "Full screen desktop";
        s.read = [this] { return QVariant(flag("bar-off") && flag("hypr/window-no-gaps.lua")); };
        s.write = [this](const QVariant &v) {
            return runOk("anarchy-toggle-fullscreen-desktop", {v.toBool() ? "on" : "off"}, 15000);
        };
        add(s);
    }
    {
        Setting s;
        s.id = "desktop.followMouse"; s.pane = "desktop"; s.type = "choice"; s.label = "Which window gets the keyboard";
        s.choices = {0, 1, 2, 3};
        s.hyprOption = "input:follow_mouse";
        s.read = [this] { return QVariant(hyprGet("input:follow_mouse").toInt()); };
        s.write = [this](const QVariant &v) { return hyprSet({{"input:follow_mouse", v.toInt()}}); };
        add(s);
    }
    // Window corners: Anarchy's sharp and rounded toggles, or a radius of
    // one's own when neither is on.
    {
        Setting s;
        s.id = "desktop.rounding"; s.pane = "appearance"; s.type = "int"; s.label = "Corner radius";
        s.min = 0; s.max = 20; s.step = 1;
        s.hyprOption = "decoration:rounding";
        s.read = [this] { return hyprGet("decoration:rounding"); };
        s.write = [this](const QVariant &v) {
            // A radius of one's own replaces the corner toggles, which
            // would otherwise decide.
            if (flag("hypr/corners-sharp.lua") || flag("hypr/corners-rounded.lua"))
                if (const QString error = runOk("anarchy-hyprland-corners", {"theme"}, 15000); !error.isEmpty())
                    return error;
            return hyprSet({{"decoration:rounding", v.toInt()}});
        };
        add(s);
    }
    addHypr("desktop.shadow", "appearance", "bool", "decoration:shadow:enabled", "Shadows under windows");
    addHypr("desktop.resizeOnBorder", "desktop", "bool", "general:resize_on_border", "Resize windows by dragging their border");
    addHypr("desktop.focusOnActivate", "desktop", "bool", "misc:focus_on_activate", "Switch to apps that ask for attention");
    addHypr("desktop.preserveSplit", "desktop", "bool", "dwindle:preserve_split", "Keep how windows split when they move");
    addHypr("desktop.columnWidth", "desktop", "real", "scrolling:column_width", "Width of a new column", 0.2, 1, 0.05);
    addHypr("desktop.hideOnKeyPress", "desktop", "bool", "cursor:hide_on_key_press", "Hide the pointer while typing");
    {
        Setting s;
        s.id = "desktop.warpOnWorkspace"; s.pane = "desktop"; s.type = "bool";
        s.label = "Move the pointer along when switching workspaces";
        s.hyprOption = "cursor:warp_on_change_workspace";
        s.read = [this] { return QVariant(hyprGet("cursor:warp_on_change_workspace").toInt() != 0); };
        s.write = [this](const QVariant &v) { return hyprSet({{"cursor:warp_on_change_workspace", v.toBool() ? 1 : 0}}); };
        add(s);
    }

    // ---- Keyboard -------------------------------------------------------------------
    {
        Setting s;
        s.id = "keyboard.model"; s.pane = "keyboard"; s.type = "text"; s.label = "Keyboard model";
        s.choicesList = "keyboardModels";
        s.hyprOption = "input:kb_model";
        s.read = [this] { return QVariant(hyprGet("input:kb_model").toString()); };
        s.write = [this](const QVariant &v) {
            static const QRegularExpression valid("^[A-Za-z0-9_+-]{0,40}$");
            if (!valid.match(v.toString()).hasMatch())
                return tr("Unknown keyboard model %1").arg(v.toString());
            return hyprSet({{"input:kb_model", v.toString()}});
        };
        add(s);
    }

    // Each layout's variant (US, international), in the order of the layouts.
    {
        Setting s;
        s.id = "keyboard.variants"; s.pane = "keyboard"; s.type = "text"; s.label = "Layout variants";
        s.choicesList = "keyboardVariants";
        s.read = [this] { return QVariant(hyprGet("input:kb_variant").toString()); };
        s.write = [this](const QVariant &v) {
            static const QRegularExpression valid("^[A-Za-z0-9_-]*(,[A-Za-z0-9_-]*)*$");
            const QString variants = v.toString().remove(' ');
            const int layouts = hyprGet("input:kb_layout").toString().split(',').size();
            if (!valid.match(variants).hasMatch() || variants.split(',').size() > layouts)
                return tr("Variants are xkb codes, one for each layout");
            // All empty is no variants at all.
            return hyprSet({{"input:kb_variant", QString(variants).remove(',').isEmpty() ? QString() : variants}});
        };
        add(s);
    }

    // ---- Where screenshots and recordings go ----------------------------------------
    auto folder = [this](const QString &id, const QString &label, const QString &variable) {
        Setting s;
        s.id = id;
        s.pane = "general";
        s.type = "text";
        s.label = label;
        s.read = [this, variable] {
            // What Settings set, not what this session started with, so a
            // folder put back to Anarchy's shows that at once.
            static const QRegularExpression line("^(?:export )?" + variable + "=(.*)$", QRegularExpression::MultilineOption);
            QString value = line.match(fileText(m_paths.config + "/uwsm/env.d/60-den")).captured(1).trimmed();
            if (value.size() >= 2 && value.startsWith('"') && value.endsWith('"'))
                value = value.mid(1, value.size() - 2);
            return QVariant(value);
        };
        s.write = [this, variable](const QVariant &v) { return setSessionVariable(variable, v.toString()); };
        add(s);
    };
    folder("general.screenshotDir", "Screenshots folder", "ANARCHY_SCREENSHOT_DIR");
    folder("general.screenrecordDir", "Screen recordings folder", "ANARCHY_SCREENRECORD_DIR");

}

// A variable the next session starts with, in uwsm's env.d, which every
// login reads. An empty value removes it.
QString Store::setSessionVariable(const QString &name, const QString &value) {
    static const QRegularExpression validName("^[A-Z][A-Z0-9_]*$");
    if (!validName.match(name).hasMatch())
        return tr("Unknown setting %1").arg(name);
    if (!value.isEmpty() && (!value.startsWith('/') || value.contains('"') || value.contains('\\')
                             || value.contains('$') || value.contains('`') || value.contains('\n')))
        return tr("Choose a folder");
    const QString path = m_paths.config + "/uwsm/env.d/60-den";
    QStringList lines;
    for (const QString &l : fileText(path).split('\n', Qt::SkipEmptyParts))
        if (!l.startsWith('#') && !l.startsWith("export " + name + "=") && !l.startsWith(name + "="))
            lines << l;
    if (!value.isEmpty())
        lines << "export " + name + "=\"" + value + "\"";
    if (lines.isEmpty())
        return QFile::exists(path) && !QFile::remove(path) ? tr("Could not write %1").arg(path) : QString();
    lines.prepend("# Written by Settings; read by every new login.");
    return saveText(path, lines.join('\n') + "\n");
}

// --- Lists ----------------------------------------------------------------------------

static const QStringList hookTypes = {"post-boot", "post-update", "theme-set", "font-set", "battery-low"};

static bool validHookFile(const QString &name) {
    static const QRegularExpression valid("^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$");
    return valid.match(name).hasMatch() && !name.contains("..");
}

QVariant Store::listAnarchy(const QString &name) {
    if (name == "hooks") {
        QVariantList out;
        for (const QString &type : hookTypes) {
            QVariantList items;
            const QDir dir(m_paths.config + "/anarchy/hooks/" + type + ".d");
            for (const QFileInfo &f : dir.entryInfoList(QDir::Files, QDir::Name)) {
                const bool sample = f.fileName().endsWith(".sample");
                items << QVariantMap{{"name", f.fileName()}, {"sample", sample},
                                     {"title", sample ? f.fileName().chopped(7) : f.fileName()},
                                     {"enabled", !sample || QFile::exists(f.absolutePath() + "/" + f.fileName().chopped(7))}};
            }
            out << QVariantMap{{"type", type}, {"items", items}};
        }
        return out;
    }
    if (name == "keyboardModels") {
        // The "! model" section of xkb's list: "  pc105  Generic 105-key PC".
        QVariantList out;
        bool inModels = false;
        for (const QString &line : fileText("/usr/share/X11/xkb/rules/base.lst").split('\n')) {
            if (line.startsWith('!')) {
                inModels = line.trimmed() == "! model";
                continue;
            }
            if (!inModels || line.trimmed().isEmpty())
                continue;
            const QString t = line.trimmed();
            const int space = t.indexOf(' ');
            if (space < 0)
                continue;
            out << QVariantMap{{"value", t.left(space)}, {"text", t.mid(space).trimmed()}};
        }
        return out;
    }
    if (name == "keyboardVariants") {
        // The "! variant" section: "  intl            us: English (US, intl., with dead keys)".
        QVariantList out;
        bool inVariants = false;
        static const QRegularExpression row(R"(^\s+(\S+)\s+([A-Za-z0-9_-]+):\s*(.+)$)");
        for (const QString &line : fileText("/usr/share/X11/xkb/rules/base.lst").split('\n')) {
            if (line.startsWith('!')) {
                inVariants = line.trimmed() == "! variant";
                continue;
            }
            const auto m = row.match(line);
            if (inVariants && m.hasMatch())
                out << QVariantMap{{"code", m.captured(1)}, {"layout", m.captured(2)}, {"name", m.captured(3).trimmed()}};
        }
        return out;
    }
    if (name == "weather") {
        const QJsonObject o = QJsonDocument::fromJson(
            fileText(m_paths.state + "/anarchy/settings/weather.json").toUtf8()).object();
        return QVariantMap{{"name", o.value("name").toString()}, {"set", !o.isEmpty()}};
    }
    if (name == "iconSets") {
        QVariantList out;
        const QString current = output("anarchy-icons-current", {});
        const QString cache = qEnvironmentVariableIsEmpty("XDG_CACHE_HOME")
            ? m_paths.home + "/.cache" : qEnvironmentVariable("XDG_CACHE_HOME");
        auto findPreview = [](const QString &dir) {
            for (const char *ext : {"png", "jpg", "jpeg", "webp"}) {
                const QString path = dir + "/preview." + QLatin1String(ext);
                if (QFileInfo::exists(path))
                    return QUrl::fromLocalFile(path).toString();
            }
            return QString();
        };
        for (const QString &set : output("anarchy-icons-list", {}, 10000).split('\n', Qt::SkipEmptyParts)) {
            const QString slug = set.toLower().replace(' ', '-');
            QString preview = findPreview(m_paths.config + "/anarchy/icons/" + slug);
            if (preview.isEmpty())
                preview = findPreview(m_paths.anarchy + "/icons/" + slug);
            if (preview.isEmpty()) {
                const QString drawn = cache + "/anarchy/icons-selector/drawn/" + slug + ".png";
                if (QFileInfo::exists(drawn))
                    preview = QUrl::fromLocalFile(drawn).toString();
            }
            const bool isOriginal = slug == "original";
            out << QVariantMap{{"name", set}, {"slug", slug}, {"preview", preview}, {"current", set == current},
                               {"custom", !isOriginal && QFileInfo(m_paths.config + "/anarchy/icons/" + slug).isDir()},
                               {"stock", isOriginal || QFileInfo(m_paths.anarchy + "/icons/" + slug).isDir()}};
        }
        return out;
    }
    if (name == "iconMatch") {
        // Whether the icon set in use lets other apps be matched to it, and
        // the apps that keep their own icon.
        QHash<QString, QString> names;
        for (const QVariant &a : apps())
            names.insert(a.toMap().value("id").toString(), a.toMap().value("name").toString());
        QVariantList kept;
        for (const QString &id : output("anarchy-icons-match", {"skips"}).split('\n', Qt::SkipEmptyParts))
            kept << QVariantMap{{"id", id}, {"name", names.value(id, id)}};
        return QVariantMap{{"supported", run("anarchy-icons-match", {"supported"}).ok()}, {"kept", kept}};
    }
    if (name == "cursorSets") {
        QVariantList out;
        const QString current = output("anarchy-cursors", {"current"});
        // Drawing the pictures takes a moment the first time and after a theme change.
        for (const QString &line : output("anarchy-cursors", {"previews"}, 60000).split('\n', Qt::SkipEmptyParts)) {
            const QStringList f = line.split('\t');
            if (f.size() < 2)
                continue;
            // None for a set that couldn't be drawn. The picture keeps its
            // path when a theme redraws it, so its age tells the two apart.
            QUrl url;
            if (!f[1].isEmpty()) {
                url = QUrl::fromLocalFile(f[1]);
                url.setQuery(QString::number(QFileInfo(f[1]).lastModified().toMSecsSinceEpoch()));
            }
            out << QVariantMap{{"name", f[0]}, {"slug", f[0]}, {"preview", url.toString()}, {"current", f[0] == current},
                               {"custom", f.value(2) == "user"}, {"stock", false}};
        }
        return out;
    }
    if (name == "screensavers") {
        QVariantList out;
        const QString own = m_paths.config + "/anarchy/screensavers/", current = output("anarchy-screensaver-current", {});
        for (const QString &slug : output("anarchy-screensaver-list", {}).split('\n', Qt::SkipEmptyParts)) {
            QStringList words = slug.split('-', Qt::SkipEmptyParts);
            for (QString &word : words)
                word[0] = word[0].toUpper();
            out << QVariantMap{{"slug", slug}, {"name", words.join(' ')}, {"current", slug == current},
                               {"custom", QFileInfo(own + slug).isDir()},
                               {"stock", QFileInfo(m_paths.anarchy + "/default/screensavers/" + slug).isDir()},
                               {"git", QFileInfo(own + slug + "/.git").isDir()}};
        }
        return out;
    }
    if (name == "themedApps") {
        // Which apps Anarchy themes are installed, so their switches show: by
        // the command and the Flatpak its theme commands look for.
        struct App { QString name, command, flatpak; };
        static const QList<App> apps{
            {"code", "code", "com.visualstudio.code"},
            {"cursor", "cursor", "co.anysphere.cursor"}, {"codium", "codium", "com.vscodium.codium"},
            {"rscode", "", "com.rokartur.rscode"}, {"zed", "zeditor", "dev.zed.Zed"},
            {"sublime", "subl", "com.sublimehq.SublimeText"}, {"firefox", "", "org.mozilla.firefox"},
            {"zen", "", "app.zen_browser.zen"}, {"herdr", "herdr", ""}};
        QVariantMap out;
        for (const App &app : apps)
            out.insert(app.name, (!app.command.isEmpty() && !QStandardPaths::findExecutable(app.command).isEmpty())
                                     || flatpakInstalled(app.flatpak));
        return out;
    }
    return {};
}

// --- Actions --------------------------------------------------------------------------

QString Store::actAnarchy(const QString &action, const QVariantList &args) {
    const QString a0 = args.value(0).toString();
    if (action == "bar.setOption") {
        // args: widget id, key, the value as JSON (null removes it), and
        // the widget's section and index, for widgets the bar has twice.
        static const QRegularExpression validWidget("^[A-Za-z0-9][A-Za-z0-9._-]*$");
        static const QRegularExpression validKey("^[A-Za-z][A-Za-z0-9_.-]{0,63}$");
        static const QStringList sections{"left", "centerBegin", "center", "centerEnd", "right", "tray"};
        const QString key = args.value(1).toString();
        if (!validWidget.match(a0).hasMatch() || a0.contains(".."))
            return tr("Unknown widget %1").arg(a0);
        if (!validKey.match(key).hasMatch())
            return tr("Unknown setting %1").arg(key);
        const QString json = args.value(2).toString();
        QJsonParseError parsed;
        QJsonDocument::fromJson("[" + json.toUtf8() + "]", &parsed);
        if (json.isEmpty() || parsed.error != QJsonParseError::NoError)
            return tr("Unknown setting %1").arg(key);
        QStringList command{"set", a0, key, json, "--json"};
        const QString section = args.value(3).toString();
        if (sections.contains(section))
            command << "--section" << section << "--index" << QString::number(qMax(0, args.value(4).toInt()));
        // The shell writes shell.json a moment later; wait for it, so the
        // page reads back the new value rather than snapping to the old.
        const QDateTime before = QFileInfo(m_paths.config + "/anarchy/shell.json").lastModified();
        const QString error = runOk("anarchy-bar", command, 15000);
        if (error.isEmpty())
            waitForShellWrite(before);
        return error;
    }
    if (action == "weather.location") {
        // An empty place goes back to finding it from the network.
        const QString place = a0.trimmed();
        if (place.isEmpty())
            return runOk("anarchy-weather-location", {"--clear"}, 10000);
        if (place.size() > 80 || place.startsWith('-') || place.contains('\n'))
            return tr("Type a city or a place");
        return runOk("anarchy-weather-location", {"--set", place}, 10000);
    }
    if (action == "folder.choose") {
        // The setting whose folder to choose, then the picker.
        if (a0 != "general.screenshotDir" && a0 != "general.screenrecordDir")
            return tr("Unknown setting %1").arg(a0);
        const ProcResult picked = run("anarchy-file-select", {"--title", tr("Choose a folder"), "--directory"}, 600000);
        if (!picked.ok() || picked.text().trimmed().isEmpty())
            return {};
        return write(a0, picked.text().trimmed().section('\n', 0, 0));
    }
    static const QRegularExpression url(R"(^(https://[^\s'"]+|git@[A-Za-z0-9.-]+:[^\s'"]+)$)");
    if (action == "cursors.install") {
        if (!url.match(a0).hasMatch())
            return tr("Enter a git URL, like https://github.com/someone/anarchy-cursors");
        return runOk("anarchy-cursors", {"install", a0}, 300000);
    }
    if (action == "cursors.remove") {
        // The command names one of the person's own sets and refuses the rest.
        if (!output("anarchy-cursors", {"list", "--user"}).split('\n').contains(a0) || a0.isEmpty())
            return tr("Only cursor sets you added can be removed");
        return runOk("anarchy-cursors", {"remove", a0}, 60000);
    }
    if (action == "screensaver.show")
        return launch("anarchy-launch-screensaver", {"force"});
    if (action == "screensaver.install") {
        if (!url.match(a0).hasMatch())
            return tr("Enter a git URL, like https://github.com/someone/anarchy-screensaver");
        return runOk("anarchy-screensaver-install", {a0}, 300000);
    }
    if (action == "screensaver.remove") {
        if (!screensaverName().match(a0).hasMatch() || !QFileInfo(m_paths.config + "/anarchy/screensavers/" + a0).isDir())
            return tr("Only screensavers you added can be removed");
        return runOk("anarchy-screensaver-remove", {a0}, 30000);
    }
    if (action == "icons.install") {
        if (!url.match(a0).hasMatch())
            return tr("Enter a git URL, like https://github.com/someone/anarchy-icons");
        return runOk("anarchy-icons-install", {a0}, 300000);
    }
    if (action == "icons.remove") {
        static const QRegularExpression slug("^[a-z0-9_][a-z0-9._+-]*$");
        if (!slug.match(a0).hasMatch() || a0 == "original" || !QFileInfo(m_paths.config + "/anarchy/icons/" + a0).isDir())
            return tr("Only icon sets you added can be removed");
        return runOk("anarchy-icons-remove", {a0}, 30000);
    }
    if (action == "icons.keep" || action == "icons.match") {
        if (a0.isEmpty() || a0.contains('/'))
            return tr("Unknown app %1").arg(a0);
        return runOk("anarchy-icons-match", {action == "icons.keep" ? "skip" : "unskip", a0});
    }
    if (action.startsWith("hook.")) {
        const QString type = a0, file = args.value(1).toString();
        if (!hookTypes.contains(type))
            return tr("Unknown hook %1").arg(type);
        const QString dir = m_paths.config + "/anarchy/hooks/" + type + ".d";
        if (action == "hook.add") {
            const ProcResult picked = run("anarchy-file-select", {"--title", tr("Choose a script")}, 600000);
            if (!picked.ok() || picked.text().trimmed().isEmpty())
                return {};
            return runOk("anarchy-hook-install", {type, picked.text().trimmed().section('\n', 0, 0)}, 10000);
        }
        if (!validHookFile(file) || !QFileInfo(dir + "/" + file).isFile())
            return tr("Unknown hook %1").arg(file);
        const QString path = dir + "/" + file;
        if (action == "hook.edit")
            return launch("anarchy-launch-editor", {path});
        if (action == "hook.remove") {
            if (file.endsWith(".sample"))
                return tr("Anarchy's examples stay; turn them off instead");
            return QFile::remove(path) ? QString() : tr("Could not remove %1").arg(path);
        }
        if (action == "hook.use" || action == "hook.stopUsing") {
            // An example runs once there is a copy of it without .sample.
            if (!file.endsWith(".sample"))
                return tr("Unknown hook %1").arg(file);
            const QString target = dir + "/" + file.chopped(7);
            if (action == "hook.stopUsing")
                return !QFile::exists(target) || QFile::remove(target) ? QString() : tr("Could not remove %1").arg(target);
            if (QFile::exists(target))
                return {};
            if (!QFile::copy(path, target))
                return tr("Could not write %1").arg(target);
            QFile::setPermissions(target, QFile::permissions(target) | QFile::ExeOwner | QFile::ExeGroup | QFile::ExeOther);
            return {};
        }
    }
    return tr("Unknown action %1").arg(action);
}
