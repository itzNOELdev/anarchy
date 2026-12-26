// The apps and tools Anarchy's Install and Remove menus offer, read from
// the menu as Anarchy ships it, so they stay reachable when those menus are
// hidden and new ones show up without a change here. What is installed is
// decided by the menu's own conditions (an install item's "disabled", a
// remove item's "when"), and installing or removing runs the menu's own
// action. Only the shipped, root-owned menu is read: the user's extension
// file can hide items, and here hiding them is the point.

#include "store.h"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QHash>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>

#include <algorithm>

static QString tr(const char *text) { return QCoreApplication::translate("Store", text); }

namespace {

// Sections of Install and Remove listed as apps, in the order shown.
const QStringList categories{"browser", "ai", "agent", "cli", "service", "editor", "file-manager", "terminal", "gaming", "development", "dictation"};
// Leaves at the top of Install and Remove that open a picker or a tool.
const QStringList tools{"tui", "windows", "preinstalls"};

// Maps a menu name under install.ai.cli.<name> to anarchy-default-agent's id.
QString agentId(const QString &menuName) {
    static const QHash<QString, QString> names{
        {"antigravity", "agy"}, {"cursor", "cursor-agent"}, {"deepseek", "dsh"},
        {"minimax", "mcode"}, {"oh-my-pi", "omp"}};
    return names.value(menuName, menuName);
}

QString shellQuote(const QString &s) {
    return "'" + QString(s).replace("'", "'\\''") + "'";
}

// The names a default-app setting uses for an item ("code" for VSCode).
QStringList defaultNames(const QString &name) {
    static const QHash<QString, QStringList> aliases{
        {"vscode", {"code", "visual-studio-code"}}, {"sublime", {"sublime"}},
        {"helix", {"hx", "helix"}}, {"vim", {"vim"}}, {"chrome", {"chrome", "google-chrome"}},
        {"edge", {"edge", "microsoft-edge"}}, {"zen", {"zen", "zen-browser"}}};
    return aliases.value(name, {name});
}

} // namespace

QList<QVariantMap> Store::softwareItems(bool evaluate) {
    const QJsonObject menu = defaultMenuItems();
    auto entry = [&](const QString &id) { return menu.value(id).toObject(); };
    auto hasAction = [&](const QString &id) { return !entry(id).value("action").toString().isEmpty(); };

    // Each item by its key: the path under install./remove. ("browser.zen"),
    // with install.ai.desktop.* flattened under ai.*, install.ai.cli.* split
    // into agent.* (and ai.ollama), and setup.default.dictation.*.
    QMap<QString, QPair<QString, QString>> found;  // key -> install id, remove id
    for (auto it = menu.begin(); it != menu.end(); ++it) {
        const QString id = it.key();
        if (!hasAction(id))
            continue;
        QString key;
        bool install = true;
        if (id.startsWith("install.ai.desktop.")) {
            key = "ai." + id.mid(19);
        } else if (id.startsWith("remove.ai.desktop.")) {
            key = "ai." + id.mid(18);
            install = false;
        } else if (id.startsWith("install.ai.cli.")) {
            const QString name = id.mid(15);
            key = name == "ollama" ? QStringLiteral("ai.ollama") : "agent." + agentId(name);
        } else if (id.startsWith("remove.ai.cli.")) {
            const QString name = id.mid(14);
            key = name == "ollama" ? QStringLiteral("ai.ollama") : "agent." + agentId(name);
            install = false;
        } else if (id.startsWith("install.")) {
            key = id.mid(8);
        } else if (id.startsWith("remove.")) {
            key = id.mid(7);
            install = false;
        } else if (id.startsWith("setup.default.dictation.")) {
            key = "dictation." + id.mid(24);
        } else {
            continue;
        }
        if (!categories.contains(key.section('.', 0, 0)) && !tools.contains(key))
            continue;
        auto &pair = found[key];
        if (install) {
            pair.first = id;
        } else {
            pair.second = id;
        }
    }

    // The terminal and editor in use are never dropped; the browser and
    // file manager only get a badge, since their launchers fall back to
    // the shipped default when the chosen app is removed.
    const QString terminal = read("general.terminal").toString().toLower();
    const QString editor = read("general.editor").toString().toLower();
    const QString browser = evaluate ? read("general.browser").toString().toLower() : QString();
    const QString agent = evaluate ? read("general.agent").toString().toLower() : QString();
    const QString fileManager = evaluate ? read("general.files").toString().toLower() : QString();

    QList<QVariantMap> items;
    QStringList checks;
    for (auto it = found.begin(); it != found.end(); ++it) {
        const QString key = it.key(), installId = it.value().first;
        QString removeId = it.value().second;
        // A removal with nothing to install is a setup switch (the SSH
        // agent), which Login & Security already has.
        if (installId.isEmpty())
            continue;
        const QJsonObject in = entry(installId), out = entry(removeId);
        const bool isTool = tools.contains(key);
        const QString category = isTool ? QStringLiteral("tools") : key.section('.', 0, 0);
        const QString name = key.section('.', -1);
        QString label = (installId.isEmpty() ? out : in).value("label").toString();
        // Node.js sits under JavaScript in the menu; here the list is flat.
        if (key.count('.') == 2) {
            const QString parent = entry((installId.isEmpty() ? removeId : installId).section('.', 0, -2)).value("label").toString();
            if (!parent.isEmpty() && parent != label)
                label = QStringLiteral("%1 (%2)").arg(label, parent);
        }

        const QString availableIf = in.value("when").toString();
        QStringList installedIf;
        for (const QString &c : {in.value("disabled").toString(), out.value("when").toString()})
            if (!c.isEmpty())
                installedIf << c;
        const auto pkg = QString();
        const QString package;
        // Items like Game Vibes can install another entry even when one is already present.
        const bool repeatable = !isTool && installId.startsWith("install.") && in.value("disabled").toString().isEmpty() && !removeId.isEmpty();

        bool isDefault = false;
        QString defaultKind;
        if (category == "terminal" && defaultNames(name).contains(terminal)) {
            isDefault = true;
            defaultKind = "terminal";
        } else if (category == "editor" && defaultNames(name).contains(editor)) {
            isDefault = true;
            defaultKind = "editor";
        } else if (category == "browser" && !browser.isEmpty() && defaultNames(name).contains(browser)) {
            defaultKind = "browser";
        } else if (category == "agent" && !agent.isEmpty() && name == agent) {
            defaultKind = "agent";
        } else if (category == "file-manager" && !fileManager.isEmpty() && name == fileManager) {
            defaultKind = "files";
        }

        QVariantMap item{{"key", key}, {"category", category}, {"label", label},
                         {"icon", (installId.isEmpty() ? out : in).value("icon").toString()},
                         {"iconFont", (installId.isEmpty() ? out : in).value("iconFont").toString()},
                         {"experimental", in.value("experimental").toBool()},
                         {"installId", installId}, {"removeId", removeId}, {"package", package},
                         {"dropRemove", false},
                         {"repeatable", repeatable},
                         {"isDefault", isDefault}, {"defaultKind", defaultKind},
                         {"known", !installedIf.isEmpty()}, {"available", true}, {"installed", false}};
        items << item;

        if (!evaluate)
            continue;
        if (!availableIf.isEmpty())
            checks << QStringLiteral("{ ( eval %1 ) >/dev/null 2>&1 </dev/null && echo %2; } &")
                          .arg(shellQuote(availableIf), shellQuote("a:" + key));
        for (const QString &c : installedIf)
            checks << QStringLiteral("{ ( eval %1 ) >/dev/null 2>&1 </dev/null && echo %2; } &")
                          .arg(shellQuote(c), shellQuote("i:" + key));
    }

    if (evaluate && !checks.isEmpty()) {
        // The menu's own conditions, all at once in one shell: they're the
        // same commands the menu runs to grey items out.
        const QString script = checks.join('\n') + "\nwait\n";
        QSet<QString> passed;
        for (const QString &line : run("bash", {"-c", script}, 30000).text().split('\n'))
            passed.insert(line.trimmed());
        for (QVariantMap &item : items) {
            const QString key = item.value("key").toString();
            if (!entry(item.value("installId").toString()).value("when").toString().isEmpty())
                item["available"] = passed.contains("a:" + key);
            item["installed"] = passed.contains("i:" + key);
        }
    }

    std::sort(items.begin(), items.end(), [](const QVariantMap &a, const QVariantMap &b) {
        const int ca = a.value("category") == "tools" ? -1 : int(categories.indexOf(a.value("category").toString()));
        const int cb = b.value("category") == "tools" ? -1 : int(categories.indexOf(b.value("category").toString()));
        if (ca != cb)
            return ca < cb;
        if (ca == -1)
            return tools.indexOf(a.value("key").toString()) < tools.indexOf(b.value("key").toString());
        return a.value("label").toString().compare(b.value("label").toString(), Qt::CaseInsensitive) < 0;
    });
    return items;
}

QVariant Store::listSoftware() {
    QVariantList out;
    for (const QVariantMap &item : softwareItems(true))
        out << item;
    return out;
}

namespace {
const QHash<QString, QString> kBrowserFlatpaks{
    {"chromium", "org.chromium.Chromium"}, {"chrome", "com.google.Chrome"}, {"brave", "com.brave.Browser"},
    {"brave-origin", "com.brave.Origin"},
    {"edge", "com.microsoft.Edge"}, {"firefox", "org.mozilla.firefox"}, {"zen", "app.zen_browser.zen"},
    {"ladybird", "org.ladybird.Ladybird"}};
// Editors anarchy-launch-editor also finds as Flatpaks when no native
// command is there.
const QHash<QString, QString> kEditorFlatpaks{
    {"code", "com.visualstudio.code"}, {"codium", "com.vscodium.codium"}, {"cursor", "co.anysphere.cursor"}, {"rscode", "com.rokartur.rscode"}, {"zed", "dev.zed.Zed"},
    {"sublime", "com.sublimehq.SublimeText"}, {"emacs", "org.gnu.emacs"}};
} // namespace

bool Store::flatpakInstalled(const QString &id) {
    if (id.isEmpty())
        return false;
    QString data = qEnvironmentVariable("XDG_DATA_HOME");
    if (data.isEmpty())
        data = QDir::homePath() + "/.local/share";
    return QFileInfo(data + "/flatpak/app/" + id).isDir() || QFileInfo("/var/lib/flatpak/app/" + id).isDir();
}

QVariant Store::listDefaultApps() {
    // Each choice and the command anarchy-default-browser, -terminal, and
    // -editor look for to decide whether it's installed. Browsers and the
    // Flatpak editors also count when their Flatpak is installed, as the
    // default and launcher commands check.
    using Choices = QList<QPair<QString, QString>>;
    static const QList<QPair<QString, Choices>> kinds{
        {"browser", {{"helium", "helium"}, {"chromium", "chromium"}, {"chrome", "google-chrome-stable"},
                     {"brave", "brave"}, {"brave-origin", "brave-origin"}, {"edge", "microsoft-edge-stable"},
                     {"firefox", "firefox"}, {"zen", "zen-browser"}, {"ladybird", "ladybird"}}},
        {"terminal", {{"foot", "foot"}, {"ghostty", "ghostty"}, {"kitty", "kitty"}}},
        {"shell", {{"zsh", "zsh"}, {"bash", "bash"}, {"fish", "fish"}, {"nushell", "nu"}}},
        {"files", {{"stash", "stash"}, {"yazi", "yazi"}}},
        {"editor", {{"nvim", "nvim"}, {"code", "code"}, {"codium", "codium"}, {"cursor", "cursor"}, {"rscode", "rscode"}, {"zed", "zeditor"},
                    {"sublime", "subl"}, {"helix", "helix"}, {"vim", "vim"}, {"emacs", "emacs"}}}};
    QVariantMap out;
    for (const auto &[kind, choices] : kinds) {
        QVariantList installed;
        for (const auto &[value, command] : choices)
            if (!QStandardPaths::findExecutable(command).isEmpty()
                || flatpakInstalled(kBrowserFlatpaks.value(value)) || flatpakInstalled(kEditorFlatpaks.value(value)))
                installed << value;
        out.insert(kind, installed);
    }
    // Coding agents include built-in ones (local, pi) and runtimes/packages;
    // anarchy-default-agent --installed knows every one of them.
    static const QStringList agentOrder{"local", "pi", "omp", "opencode", "ori", "claude", "codex", "grok", "openclaw",
                                        "agy", "hermes", "copilot", "crush", "cursor-agent", "muse", "kimi", "qwen",
                                        "dsh", "mcode", "freebuff", "kilo", "devin", "amp"};
    QStringList checks;
    for (const QString &a : agentOrder)
        checks << QStringLiteral("{ anarchy-default-agent --installed %1 >/dev/null 2>&1 && echo %1; } &").arg(shellQuote(a));
    QSet<QString> present;
    for (const QString &line : run("bash", {"-c", checks.join('\n') + "\nwait\n"}, 15000).text().split('\n'))
        if (!line.trimmed().isEmpty())
            present.insert(line.trimmed());
    QVariantList installedAgents;
    for (const QString &a : agentOrder)
        if (present.contains(a))
            installedAgents << a;
    out.insert("agent", installedAgents);
    return out;
}

QString Store::softwareCommand(const QString &action, const QString &arg, QStringList &command) {
    if (action == "software.run") {
        // Only an action from Anarchy's shipped menu, under Install, Remove,
        // or the default dictation, which install what they pick.
        if (!arg.startsWith("install.") && !arg.startsWith("remove.") && !arg.startsWith("setup.default.dictation."))
            return tr("Unknown menu item %1").arg(arg);
        const QString run = defaultMenuItems().value(arg).toObject().value("action").toString();
        if (run.isEmpty())
            return tr("Unknown menu item %1").arg(arg);
        command = {"bash", "-c", run};
        return {};
    }
    if (action == "software.drop") {
        // Apps Anarchy installs but has no removal for: never the terminal
        // or editor in use.
        for (const QVariantMap &item : softwareItems(false)) {
            if (item.value("key") != arg)
                continue;
            if (item.value("isDefault").toBool())
                return item.value("defaultKind") == "terminal"
                    ? tr("%1 is your default terminal; pick another under General › Default Apps first").arg(item.value("label").toString())
                    : tr("%1 is your default editor; pick another under General › Default Apps first").arg(item.value("label").toString());
            if (!item.value("dropRemove").toBool())
                return tr("Settings can't remove %1").arg(item.value("label").toString());
            return tr("Settings can't remove %1").arg(item.value("label").toString());
        }
        return tr("Unknown app %1").arg(arg);
    }
    return tr("Unknown action %1").arg(action);
}
