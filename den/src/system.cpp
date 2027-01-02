// Branding, default tools, security setup, and troubleshooting: mostly
// Reynard's own setup commands, with the state each one leaves behind read
// back so the window can show it.

#include "store.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QJsonDocument>
#include <QJsonArray>
#include <QJsonObject>
#include <QLocale>
#include <QSaveFile>
#include <QFile>
#include <QTemporaryDir>
#include "theme.h"
#include <QDir>
#include <QFileInfo>
#include <QSet>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>
#include <unistd.h>
#include <QVariantMap>
#include <algorithm>

static QString tr(const char *text) { return QCoreApplication::translate("Store", text); }

static QString readText(const QString &path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

static QVariantList asVariants(const QStringList &list) {
    QVariantList out;
    for (const QString &s : list)
        out << s;
    return out;
}

static const QStringList jillVoices{"hazel", "ivy", "juniper", "willow", "olive"};
static const QStringList jillAgents{"claude", "codex", "opencode", "agy", "pi", "ollama"};
static const QVariantList jillHistoryDays{30, 90, 365, 0};

static bool validJillJobId(const QString &id) {
    static const QRegularExpression re(R"(^[a-z0-9][a-z0-9_-]{0,31}$)");
    return re.match(id).hasMatch();
}

static bool validJillMemoryId(const QString &id) {
    static const QRegularExpression re(R"(^[1-9][0-9]{0,17}$)");
    return re.match(id).hasMatch();
}

static const QStringList agents{"local", "pi", "omp", "opencode", "ori", "claude", "codex", "grok", "openclaw", "agy",
                                "hermes", "copilot", "crush", "cursor-agent", "muse", "kimi", "qwen", "dsh", "mcode",
                                "freebuff", "kilo", "devin", "amp"};

void Store::buildSystem() {
    {
        Setting s;
        s.id = "general.agent"; s.pane = "general"; s.type = "choice"; s.label = "Coding agent";
        s.choices = asVariants(agents);
        s.read = [this] { return QVariant(output("reynard-default-agent", {})); };
        // --select sets the default without launching it; an uninstalled CLI
        // agent is installed first in a terminal.
        s.write = [this](const QVariant &v) { return runOk("reynard-default-agent", {"--select", v.toString()}, 20000); };
        add(s);
    }
    {
        Setting s;
        s.id = "dictation.enabled"; s.pane = "dictation"; s.type = "bool"; s.label = "Dictation";
        s.read = [this] { return QVariant(!flag("dictation-off")); };
        s.write = [this](const QVariant &v) { return runOk("reynard-toggle-dictation", {v.toBool() ? "on" : "off"}, 15000); };
        add(s);
    }
    {
        Setting s;
        s.id = "dictation.model"; s.pane = "dictation"; s.type = "choice"; s.label = "Dictation model";
        s.choices = asVariants({"tiny", "light", "medium", "high", "max"});
        s.read = [this] { return QVariant(output("reynard-dictation-model", {})); };
        // One that isn't here yet is downloaded first, which outlives us.
        s.write = [this](const QVariant &v) {
            const QString tier = v.toString();
            return run("reynard-dictation-model", {"--path", tier}).ok() ? runOk("reynard-dictation-model", {tier}, 20000)
                                                                        : launch("reynard-dictation-model", {tier});
        };
        add(s);
    }
    {
        Setting s;
        s.id = "dictation.device"; s.pane = "dictation"; s.type = "choice"; s.label = "Run dictation on";
        s.choices = asVariants({"cpu", "gpu"});
        s.read = [this] { return QVariant(output("reynard-dictation-device", {})); };
        s.write = [this](const QVariant &v) { return runOk("reynard-dictation-device", {v.toString()}, 20000); };
        add(s);
    }
    {
        Setting s;
        s.id = "dictation.music"; s.pane = "dictation"; s.type = "choice"; s.label = "Music while dictating";
        s.choices = asVariants({"pause", "lower", "keep"});
        s.read = [this] { return QVariant(output("reynard-dictation-music", {})); };
        s.write = [this](const QVariant &v) { return runOk("reynard-dictation-music", {v.toString()}, 20000); };
        add(s);
    }
    // Backstage keeps its settings in a file of its own, and knows which values are good.
    const auto backstage = [this](const QString &name, const QString &label, const QStringList &choices = {}) {
        Setting s;
        s.id = "backstage." + name; s.pane = "backstage"; s.type = choices.isEmpty() ? "bool" : "choice"; s.label = label;
        s.choices = asVariants(choices);
        s.read = [this, name, choices] {
            const QString value = output("reynard-backstage", {"set", name});
            return value.isEmpty() ? QVariant() : choices.isEmpty() ? QVariant(value == "true") : QVariant(value);
        };
        s.write = [this, name, choices](const QVariant &v) {
            return runOk("reynard-backstage", {"set", name, choices.isEmpty() ? (v.toBool() ? "on" : "off") : v.toString()});
        };
        add(s);
    };
    const QStringList hidden{"leave", "slow", "slow-pause", "pause"};
    backstage("on", "Backstage");
    backstage("plugged", "Hidden apps, plugged in", hidden);
    backstage("battery", "Hidden apps, on battery", hidden);
    backstage("pauseAfter", "Pause hidden apps after", {"1", "2", "5", "10", "15", "30", "60"});
    backstage("learn", "Learn from how I use each app");
    backstage("away", "Pause everything while I'm away", {"battery", "always", "never"});
    backstage("notice", "Tell me when a hidden app uses a lot");
    backstage("sound", "Never pause while playing sound");
    backstage("microphone", "Never pause while using the microphone");
    backstage("camera", "Never pause while using the camera");
    backstage("sharing", "Never pause while sharing the screen");
    backstage("downloads", "Never pause while downloading");
    backstage("serving", "Never pause while other apps use it");
    backstage("commands", "Never pause while a command is running");
    backstage("copied", "Never pause while it holds what I copied");
    backstage("asked", "Never pause while it keeps the computer awake");
    backstage("messages", "Messages arrive on time");
    backstage("cores", "Cores", {"all", "quiet", "focus"});
    backstage("parkOnBattery", "Park the fast cores on battery");
    backstage("memory", "Hand back memory of paused apps", {"short", "always", "never"});
    {
        Setting s;
        s.id = "jill.enabled"; s.pane = "jill"; s.type = "bool"; s.label = "Jill";
        s.read = [this] { return QVariant(run("systemctl", {"--user", "is-enabled", "--quiet", "reynard-jill.socket"}).ok()); };
        s.write = [this](const QVariant &v) { return runOk("reynard-toggle-jill", {v.toBool() ? "on" : "off"}, 15000); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.wake"; s.pane = "jill"; s.type = "bool"; s.label = "Answer to Hey Jill";
        s.read = [this] { return QVariant(run("systemctl", {"--user", "is-enabled", "--quiet", "reynard-jill-wake.service"}).ok()); };
        s.write = [this](const QVariant &v) { return runOk("reynard-toggle-jill-wake", {v.toBool() ? "on" : "off"}, 15000); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.voice"; s.pane = "jill"; s.type = "choice"; s.label = "Jill's voice";
        s.choices = asVariants(jillVoices);
        s.read = [this] { return QVariant(output("reynard-jill-voice", {})); };
        s.write = [this](const QVariant &v) { return runOk("reynard-jill-voice", {v.toString()}, 20000); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.speak"; s.pane = "jill"; s.type = "choice"; s.label = "Answer aloud";
        s.choices = asVariants({"talked", "always", "never"});
        s.read = [this] {
            const QString value = jsonGet(m_paths.config + "/reynard/jill.json", "speak", "talked").toString();
            return QVariant(value.isEmpty() ? QStringLiteral("talked") : value);
        };
        s.write = [this](const QVariant &v) { return runOk("reynard-jill-voice", {"--speak", v.toString()}, 15000); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.screen"; s.pane = "jill"; s.type = "bool"; s.label = "See my screen";
        s.read = [this] { return QVariant(jsonGet(m_paths.config + "/reynard/jill.json", "screen", false).toBool()); };
        s.write = [this](const QVariant &v) { return jsonSet(m_paths.config + "/reynard/jill.json", "screen", v.toBool()); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.hands"; s.pane = "jill"; s.type = "bool"; s.label = "Use my mouse and keyboard";
        s.read = [this] { return QVariant(jsonGet(m_paths.config + "/reynard/jill.json", "hands", false).toBool()); };
        s.write = [this](const QVariant &v) { return jsonSet(m_paths.config + "/reynard/jill.json", "hands", v.toBool()); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.keepListening"; s.pane = "jill"; s.type = "bool"; s.label = "Keep listening between turns";
        s.read = [this] { return QVariant(jsonGet(m_paths.config + "/reynard/jill.json", "keep_listening", true).toBool()); };
        s.write = [this](const QVariant &v) { return jsonSet(m_paths.config + "/reynard/jill.json", "keep_listening", v.toBool()); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.approveAloud"; s.pane = "jill"; s.type = "bool"; s.label = "Approve by voice";
        s.read = [this] { return QVariant(jsonGet(m_paths.config + "/reynard/jill.json", "approve_aloud", true).toBool()); };
        s.write = [this](const QVariant &v) { return jsonSet(m_paths.config + "/reynard/jill.json", "approve_aloud", v.toBool()); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.agent"; s.pane = "jill"; s.type = "choice"; s.label = "Agent";
        s.choices = asVariants(jillAgents);
        s.read = [this] { return QVariant(jsonGet(m_paths.config + "/reynard/jill.json", "agent", "").toString()); };
        s.write = [this](const QVariant &v) { return jsonSet(m_paths.config + "/reynard/jill.json", "agent", v.toString()); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.ask"; s.pane = "jill"; s.type = "choice"; s.label = "When to ask";
        s.choices = asVariants({"major", "strict", "loose"});
        s.read = [this] {
            const QString value = jsonGet(m_paths.config + "/reynard/jill.json", "ask", "major").toString();
            return QVariant(QStringList{"major", "strict", "loose"}.contains(value) ? value : QStringLiteral("major"));
        };
        s.write = [this](const QVariant &v) { return jsonSet(m_paths.config + "/reynard/jill.json", "ask", v.toString()); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.memory"; s.pane = "jill"; s.type = "bool"; s.label = "Remember things about you";
        s.read = [this] { return QVariant(jsonGet(m_paths.config + "/reynard/jill.json", "memory", true).toBool()); };
        s.write = [this](const QVariant &v) { return jsonSet(m_paths.config + "/reynard/jill.json", "memory", v.toBool()); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.memoryAsk"; s.pane = "jill"; s.type = "bool"; s.label = "Ask before saving her ideas";
        s.read = [this] { return QVariant(jsonGet(m_paths.config + "/reynard/jill.json", "memory_ask", true).toBool()); };
        s.write = [this](const QVariant &v) { return jsonSet(m_paths.config + "/reynard/jill.json", "memory_ask", v.toBool()); };
        add(s);
    }
    {
        Setting s;
        s.id = "jill.historyDays"; s.pane = "jill"; s.type = "choice"; s.label = "Keep task history";
        s.choices = jillHistoryDays;
        s.read = [this] {
            const QJsonValue raw = jsonGet(m_paths.config + "/reynard/jill.json", "history_days", 90);
            const int days = raw.isDouble() ? raw.toInt(-1) : -1;
            return QVariant(days == 0 || days == 30 || days == 90 || days == 365 ? days : 90);
        };
        s.write = [this](const QVariant &v) { return jsonSet(m_paths.config + "/reynard/jill.json", "history_days", v.toInt()); };
        add(s);
    }
    {
        Setting s;
        s.id = "desktop.oneWindowRatio"; s.pane = "desktop"; s.type = "bool"; s.label = "Keep a lone window from stretching";
        s.read = [this] { return QVariant(flag("hypr/single-window-aspect-ratio.lua")); };
        s.write = [this](const QVariant &v) {
            return runOk("reynard-hyprland-toggle", {"single-window-aspect-ratio", v.toBool() ? "on" : "off"});
        };
        add(s);
    }
    {
        Setting s;
        s.id = "bar.batteryPercentage"; s.pane = "bar"; s.type = "bool"; s.label = "Show battery percentage";
        s.read = [this] { return QVariant(output("reynard-bar", {"get", "reynard.power", "showPercentage"}) == "true"); };
        s.write = [this](const QVariant &v) {
            if ((output("reynard-bar", {"get", "reynard.power", "showPercentage"}) == "true") == v.toBool())
                return QString();
            return runOk("reynard-shell", {"reynard.power", "togglePercentage"});
        };
        add(s);
    }
    // The laptop's own screen: off or mirrored, by Reynard's toggles, which
    // only flip, so they run only when the state differs.
    for (const QString &which : {QStringLiteral("disable"), QStringLiteral("mirror")}) {
        Setting s;
        s.id = which == "disable" ? "display.laptopScreen" : "display.mirror"; s.pane = "displays"; s.type = "bool";
        s.label = which == "disable" ? "Use the laptop's screen" : "Mirror the laptop's screen";
        const QString toggle = "hypr/internal-monitor-" + which + ".lua";
        const QString command = which == "disable" ? "reynard-hyprland-monitor-internal" : "reynard-hyprland-monitor-internal-mirror";
        const bool inverted = which == "disable";
        s.read = [this, toggle, inverted] { return QVariant(flag(toggle) != inverted); };
        s.write = [this, toggle, inverted, command](const QVariant &v) {
            if ((flag(toggle) != inverted) == v.toBool())
                return QString();
            return runOk(command, {"toggle"}, 15000);
        };
        add(s);
    }
    {
        Setting s;
        s.id = "general.clockVerticalFormat"; s.pane = "general"; s.type = "choice"; s.label = "Clock in a side bar";
        s.choices = asVariants({"HH\n—\nmm", "h\n—\nmm\nAP", "dd\nMMM\n'W'ww\n''yy", "HH\nmm"});
        s.read = [this] { return QVariant(output("reynard-bar", {"get", "reynard.clock", "verticalFormat"})); };
        s.write = [this](const QVariant &v) { return runOk("reynard-bar", {"set", "reynard.clock", "verticalFormat", v.toString()}); };
        add(s);
    }
    {
        Setting s;
        s.id = "fonts.cjk"; s.pane = "fonts"; s.type = "choice"; s.label = "Chinese, Japanese, and Korean text";
        s.choices = asVariants({"default", "jp", "kr", "sc", "tc", "hk"});
        s.read = [this] { return QVariant(output("reynard-font-cjk", {}).toLower()); };
        // Restarts the shell, which takes a moment.
        s.write = [this](const QVariant &v) { return runOk("reynard-font-cjk", {v.toString()}, 30000); };
        add(s);
    }
    for (const QString &field : {QStringLiteral("name"), QStringLiteral("email")}) {
        Setting s;
        s.id = field == "name" ? "security.gitName" : "security.gitEmail"; s.pane = "security"; s.type = "text";
        s.label = field == "name" ? "Name on your git commits" : "Email on your git commits";
        s.read = [this, field] { return QVariant(output("git", {"config", "--global", "user." + field})); };
        s.write = [this, field](const QVariant &v) {
            const QString value = v.toString().trimmed();
            if (value.isEmpty() || value.contains('\n'))
                return tr("Enter a value");
            static const QRegularExpression email(R"(^[^@\s]+@[^@\s]+$)");
            if (field == "email" && !email.match(value).hasMatch())
                return tr("That doesn't look like an email address");
            return runOk("reynard-setup-git", {"--" + field, value}, 15000);
        };
        add(s);
    }
}

// The Nerd Fonts Reynard's menu offers to install: key, label, and
// the family it switches to.
static const QList<QStringList> &fontCatalog() {
    static const QList<QStringList> fonts{
        {"cascadia", "Cascadia Mono", "CaskaydiaMono Nerd Font"},
        {"meslo", "Meslo LG Mono", "MesloLGL Nerd Font"},
        {"fira", "Fira Code", "FiraCode Nerd Font"},
        {"victor", "Victor Code", "VictorMono Nerd Font"},
        {"bitstream", "Bitstream Vera Code", "BitstromWera Nerd Font"},
        {"iosevka", "Iosevka", "Iosevka Nerd Font Mono"},
        {"maple", "Maple Mono CN", "Maple Mono NF CN"},
    };
    return fonts;
}

QVariant Store::listSystem(const QString &name) {
    if (name == "security") {
        // reynard-sudo-docker --configured fails once the account is in the
        // docker group. A session keeps the groups it started with, so this
        // one (and Settings) can differ from the account until a restart;
        // `id -Gn` with no user names the groups of this process.
        const bool dockerSudoless = !run("reynard-sudo-docker", {"--configured"}).ok();
        const bool sessionHasDocker = output("id", {"-Gn"}).split(' ', Qt::SkipEmptyParts).contains("docker");
        return QVariantMap{
            {"sshd", output("systemctl", {"is-enabled", "sshd"}) == "enabled"},
            {"fingerprint", run("reynard-security-fingerprint", {"--active"}, 5000).ok()},
            {"fingerprintHardware", run("reynard-hw-fingerprint", {}).ok()},
            {"face", run("reynard-security-face", {"--active"}, 5000).ok()},
            {"fido2", run("reynard-security-fido2", {"--active"}, 5000).ok()},
            {"docker", !QStandardPaths::findExecutable("docker").isEmpty()},
            {"dockerSudoless", dockerSudoless},
            {"dockerAfterRestart", dockerSudoless != sessionHasDocker},
            {"passwordlessSudo", run("reynard-sudo-passwordless", {"--active"}, 5000).ok()},
            {"tpmHardware", run("reynard-hw-tpm2", {}).ok()},
            {"driveUnlock", output("reynard-security-tpm-unlock", {"--status"}, 5000)},
            {"autologin", run("reynard-security-autologin", {"--active"}, 5000).ok()},
            {"sshTpmAgent", run("reynard-security-ssh-agent", {"--active"}, 5000).ok()},
            {"githubAuth", run("reynard-authenticated-github", {}, 5000).ok()},
            {"sshSyncActive", run("reynard-security-ssh-sync", {"--active"}, 5000).ok()}};
    }
    // What Face Unlock's helper says about this user (mask/src/wire.rs).
    if (name == "face")
        return QJsonDocument::fromJson(run("reynard-security-face", {"--ask"}, 15000, R"({"do":"state"})").out).object().toVariantMap();
    if (name == "system") {
        const QString region = output("reynard-region", {});
        return QVariantMap{
            {"haptics", run("reynard-hw-dell-xps-haptic-touchpad", {}).ok()
                            && !QStandardPaths::findExecutable("dell-xps-touchpad-haptics").isEmpty()},
            {"themeExtras", run("reynard-theme-extras", {}).ok()},
            {"iconExtras", run("reynard-icons-extras", {}).ok()},
            {"herdr", !QStandardPaths::findExecutable("herdr").isEmpty()},
            {"region", region.isEmpty() ? QStringLiteral("global") : region}};
    }
    if (name == "dnsServers")
        return output("reynard-dns", {"--servers"});
    if (name == "hardware") {
        return QVariantMap{
            {"laptop", run("reynard-hw-laptop", {}).ok()},
            {"hybridGpu", run("reynard-hw-hybrid-gpu", {}).ok()},
            {"wifiConnected", run("reynard-network-wifi-connected", {}).ok()},
            {"sshAgent", run("systemctl", {"--user", "-q", "is-enabled", "gcr-ssh-agent.socket"}).ok()},
            {"keyboardTopRow", output("reynard-device-keyboard-toprow", {})},
            {"uefi", QFileInfo("/sys/firmware/efi").isDir()}};
    }
    if (name == "reminders")
        return QJsonDocument::fromJson(run("reynard-reminder", {"show", "--json"}).out).object().toVariantMap();
    if (name == "dictation") {
        // Commands run in the C locale, so the language is looked up here.
        const QString language = QLocale::system().uiLanguages().value(0).section('-', 0, 0);
        QVariantList out;
        for (const QJsonValue &v : QJsonDocument::fromJson(output("reynard-dictation-model", {"--list"}).toUtf8()).array()) {
            QVariantMap model = v.toObject().toVariantMap();
            model.insert("understands", model.value("languages").toStringList().contains(language == "C" ? "en" : language));
            out << model;
        }
        return out;
    }
    if (name == "dictationWords")
        return QJsonDocument::fromJson(output("reynard-dictation-words", {"--json"}).toUtf8()).array().toVariantList();
    if (name == "jill")
        return QJsonDocument::fromJson(output("reynard-jill-voice", {"--list"}).toUtf8()).object().toVariantMap();
    if (name == "jillSettings")
        return QJsonDocument::fromJson(output("jill", {"settings"}).toUtf8()).object().toVariantMap();
    if (name == "fontCatalog") {
        const QStringList installed = output("reynard-font-list", {}, 10000).split('\n');
        QVariantList out;
        for (const QStringList &f : fontCatalog())
            out << QVariantMap{{"key", f[0]}, {"name", f[1]}, {"family", f[2]}, {"installed", installed.contains(f[2])},
                               // Only what Reynard downloaded; one from a package or the image stays.
                               {"removable", QFileInfo(m_paths.data + "/fonts/reynard-" + f[0]).isDir()}};
        return out;
    }
    if (name == "branding") {
        QVariantMap out;
        for (const auto &[which, own] : {std::pair("about", "reynard-logo.svg"), std::pair("screensaver", "logo.svg")}) {
            const QString base = m_paths.config + "/reynard/branding/" + which;
            const QFileInfo text(base + ".txt"), picture(base + ".png");
            out[which] = readText(text.filePath());
            // What is drawn in its place: the user's image unless they edited its text since, or Reynard's own logo.
            // Its time goes along for a new one to be seen as new.
            QString shown;
            if (picture.isFile() && (!text.isFile() || picture.lastModified() >= text.lastModified()))
                shown = QUrl::fromLocalFile(picture.filePath()).toString() + "?" + QString::number(picture.lastModified().toMSecsSinceEpoch());
            else if (!text.isFile())
                shown = QUrl::fromLocalFile(m_paths.reynard + "/" + own).toString();
            out[QString(which) + "Picture"] = shown;
        }
        return out;
    }
    if (name == "avatars") {
        // Reynard's own pictures, and the one the account has. The accounts service keeps every picture under the same
        // name, so its time goes along for a new one to be seen as new.
        QVariantList own;
        const QDir dir(m_paths.reynard + "/default/avatars");
        for (const QFileInfo &file : dir.entryInfoList({"*.svg"}, QDir::Files, QDir::Name))
            own << QVariantMap{{"name", file.completeBaseName()}, {"preview", QUrl::fromLocalFile(file.filePath()).toString()}};
        const QString said = output("busctl", {"--timeout=3", "--json=short", "get-property", "org.freedesktop.Accounts",
                                               "/org/freedesktop/Accounts/User" + QString::number(getuid()), "org.freedesktop.Accounts.User", "IconFile"});
        const QFileInfo icon(QJsonDocument::fromJson(said.toUtf8()).object().value("data").toString());
        const QString mine = icon.isFile() && icon.isReadable()
            ? QUrl::fromLocalFile(icon.filePath()).toString() + "?" + QString::number(icon.lastModified().toMSecsSinceEpoch()) : QString();
        return QVariantMap{{"own", own}, {"mine", mine}};
    }
    if (name == "users") {
        QVariantList people;
        for (const QJsonValue &v : QJsonDocument::fromJson(output("reynard-user", {"list", "--json"}, 15000).toUtf8()).array()) {
            QVariantMap person = v.toObject().toVariantMap();
            // Its time goes along, as every new picture has the same name.
            const QFileInfo picture(person.value("picture").toString());
            person["picture"] = picture.isFile()
                ? QUrl::fromLocalFile(picture.filePath()).toString() + "?" + QString::number(picture.lastModified().toMSecsSinceEpoch()) : QString();
            people << person;
        }
        return people;
    }
    // What those who aren't administrators may do: everybody's defaults, each person's own, and what this one gets.
    if (name == "permissions")
        return QJsonDocument::fromJson(output("reynard-user", {"permissions", "--json"}, 15000).toUtf8()).object().toVariantMap();
    if (name == "imageStatus")
        return QJsonDocument::fromJson(output("reynard-image-status", {}, 15000).toUtf8()).object().toVariantMap();
    return {};
}

QString Store::actSystem(const QString &action, const QVariantList &args) {
    const QString a0 = args.value(0).toString();
    if (action.startsWith("branding.")) {
        if (a0 != "about" && a0 != "screensaver" && a0 != "picture")
            return tr("Unknown branding %1").arg(a0);
        const QString command = "reynard-branding-" + a0;
        // Editing opens an editor and an image opens the file chooser; both
        // outlive the click.
        if (action == "branding.edit")
            return launch(command, {"text"});
        if (action == "branding.image")
            return launch(command, {"image"});
        if (action == "branding.avatar") {
            static const QRegularExpression named("^[a-z]+$");
            const QString avatar = args.value(1).toString();
            if (a0 != "picture" || !named.match(avatar).hasMatch())
                return tr("Unknown picture %1").arg(avatar);
            return runOk(command, {"avatar", avatar}, 15000);
        }
        if (action == "branding.reset")
            return runOk(command, {"reset"}, 15000);
    }
    if (action == "haptics.set") {
        if (!QStringList{"low", "mid", "high"}.contains(a0))
            return tr("Unknown strength %1").arg(a0);
        return runOk("dell-xps-touchpad-haptics", {"set", a0}, 10000);
    }
    if (action == "menu.addItem" || action == "menu.editItem" || action == "menu.removeItem")
        return menuItemAction(action, args.value(0).toMap());
    if (action == "menu.hide" || action == "menu.show" || action == "menu.hideInside" || action == "menu.showAll")
        return menuAction(action, a0);
    if (action == "reminder.set") {
        const int minutes = a0.toInt();
        const QString message = args.value(1).toString().trimmed();
        if (minutes < 1 || minutes > 1440)
            return tr("Reminders are 1 minute to 24 hours away");
        if (message.contains('\n'))
            return tr("Keep the message on one line");
        QStringList command{QString::number(minutes)};
        if (!message.isEmpty())
            command << message;
        return runOk("reynard-reminder", command, 10000);
    }
    if (action == "reminder.clear")
        return runOk("reynard-reminder", {"clear"}, 10000);
    // These ask for the password through polkit.
    if (action == "autologin.enable")
        return runOk("reynard-security-autologin", {}, 120000);
    if (action == "autologin.disable")
        return runOk("reynard-security-autologin", {"--disable"}, 120000);
    if (action == "summon") {
        // Reynard's own panels for these: they draw live results.
        static const QStringList panels{"reynard.speedtest", "reynard.disk-speedtest", "reynard.wifiqr"};
        if (!panels.contains(a0))
            return tr("Unknown panel %1").arg(a0);
        return runOk("reynard-shell", {"shell", "summon", a0}, 5000);
    }
    if (action == "plugin.clone") {
        static const QRegularExpression validId("^reynard\\.[a-z0-9._-]+$");
        if (!validId.match(a0).hasMatch())
            return tr("Only Reynard's own plugins can be copied");
        return runOk("reynard-plugin-clone", {a0}, 30000);
    }
    if (action == "jill.download") {
        if (!args.isEmpty())
            return tr("Unknown action %1").arg(action);
        return launch("reynard-jill-voice", {"willow", "--agree"});
    }
    if (action == "jill.hear") {
        if (!jillVoices.contains(a0))
            return tr("Unknown voice %1").arg(a0);
        return launch("reynard-jill-voice", {"--hear", a0});
    }
    if (action == "jill.cancel" || action == "jill.remove") {
        if (!args.isEmpty())
            return tr("Unknown action %1").arg(action);
        return runOk("reynard-jill-voice", {action == "jill.cancel" ? "--cancel" : "--remove"}, 20000);
    }
    if (action == "jill.memoryDelete") {
        if (args.isEmpty())
            return tr("Invalid memory id");
        QStringList ids;
        for (const QVariant &v : args) {
            const QString id = v.toString();
            if (!validJillMemoryId(id))
                return tr("Invalid memory id");
            ids << id;
        }
        return runOk("jill", QStringList{"memory", "delete"} + ids, 30000);
    }
    if (action == "jill.memoryClear") {
        if (!args.isEmpty())
            return tr("Unknown action %1").arg(action);
        return runOk("jill", {"memory", "clear"}, 30000);
    }
    if (action == "jill.memoryExport") {
        QString path = a0;
        if (path.isEmpty()) {
            const ProcResult picked = run("reynard-file-select", {"--title", tr("Choose where to save Jill's memory"), "--directory"}, 600000);
            if (!picked.ok())
                return {};
            path = picked.text().section('\n', 0, 0);
        }
        if (path.isEmpty())
            return {};
        if (QFileInfo(path).isDir())
            path += "/jill-memory-" + QDateTime::currentDateTime().toString("yyyy-MM-dd") + ".md";
        return runOk("jill", {"memory", "export", path}, 30000);
    }
    if (action == "jill.historyClear") {
        if (!args.isEmpty())
            return tr("Unknown action %1").arg(action);
        return runOk("jill", {"history", "clear"}, 30000);
    }
    if (action == "jill.jobPause" || action == "jill.jobResume" || action == "jill.jobDelete") {
        if (args.size() != 1 || !validJillJobId(a0))
            return tr("Invalid job id");
        const QString verb = action == "jill.jobPause" ? "pause" : action == "jill.jobResume" ? "resume" : "delete";
        return runOk("jill", {"jobs", verb, a0}, 20000);
    }
    if (action == "face.setup" || action == "face.add")
        return launch("reynard-security-face", {action.section('.', 1)});
    if (action == "face.try")
        return launch("reynard-shell", {"shell", "summon", "reynard.face", R"({"try":true})"});
    if (action == "face.switch" || action == "face.poker" || action == "face.forget") {
        // Asked on standard input, as the password goes with some of them.
        QJsonObject question;
        if (action == "face.switch") {
            if (args.size() != 3 || !QStringList{"lock", "prompt", "sudo", "login"}.contains(a0))
                return tr("Unknown command");
            question = {{"do", "switch"}, {"for", a0}, {"on", args.at(1).toBool()}};
            if (args.at(1).toBool())
                question["password"] = args.at(2).toString();
        } else if (action == "face.poker") {
            if (args.size() != 2)
                return tr("Unknown command");
            question = {{"do", "poker"}, {"on", args.at(0).toBool()}};
            if (args.at(0).toBool())
                question["password"] = args.at(1).toString();
        } else {
            question = {{"do", "forget"}};
            if (!a0.isEmpty())
                question["name"] = a0;
        }
        const ProcResult r = run("reynard-security-face", {"--ask"}, 30000, QJsonDocument(question).toJson(QJsonDocument::Compact));
        return r.ok() ? QString() : r.failure("reynard-security-face");
    }
    if (action.startsWith("users."))
        return actUsers(action, args);
    if (action == "xcompose.edit")
        return act("edit", {"xcompose"});
    if (action == "restart.browser")
        return launch("reynard-restart-browser", {});
    if (action == "restart.shell")
        return launch("reynard-restart-shell", {});
    if (action == "restart.nightLight")
        return runOk("reynard-restart-hyprsunset", {}, 15000);
    // These say how they went in a notification of their own.
    const QString part = action.section('.', 1);
    if (QStringList{"audio", "bluetooth", "clock", "trackpad", "wifi"}.contains(part))
        return launch("reynard-notification-run", {part});
    return tr("Unknown action %1").arg(action);
}

// `reynard user` checks what it is given, asks for an administrator's password
// in a window, and reads somebody's new password from standard input.
QString Store::actUsers(const QString &action, const QVariantList &args) {
    QString user = args.value(0).toString();
    // A permission of nobody in particular is everybody's default.
    const bool everybody = action == "users.permit" && user.isEmpty();
    // Nothing that would be read as an option.
    if (everybody)
        user = "--default";
    else if (user.isEmpty() || user.startsWith('-'))
        return tr("Unknown user %1").arg(user);
    QStringList command{action.section('.', 1), user};
    QByteArray password;
    if (action == "users.add" && args.size() == 4) {
        command << "--name" << args.at(1).toString();
        if (args.at(3).toBool())
            command << "--admin";
        password = args.at(2).toString().toUtf8() + '\n';
    } else if (action == "users.remove" && args.size() == 2) {
        if (args.at(1).toBool())
            command << "--keep-files";
    } else if (action == "users.admin" && args.size() == 2) {
        command << (args.at(1).toBool() ? "on" : "off");
    } else if (action == "users.password" && args.size() == 2) {
        password = args.at(1).toString().toUtf8() + '\n';
    } else if (action == "users.name" && args.size() == 2) {
        command << args.at(1).toString();
    } else if (action == "users.permit" && args.size() == 3) {
        const QString choice = args.at(2).toString();
        if (!QStringList{"allow", "ask", "deny", "reset"}.contains(choice))
            return tr("Unknown action %1").arg(action);
        command = {choice, user, args.at(1).toString()};
    } else {
        return tr("Unknown action %1").arg(action);
    }
    if (password.count('\n') > 1)
        return tr("A password is one line");
    // Long enough to type the password, and for a big home folder to go.
    const ProcResult r = run("reynard-user", command, 900000, password);
    // 126 is pkexec's: the password prompt was closed.
    return r.ok() || r.code == 126 ? QString() : r.failure("reynard-user");
}

// Commands that run in a terminal, with an argument that must be one of a
// known set.
QStringList Store::terminalCommand(const QString &id) {
    static const QMap<QString, QStringList> commands{
        {"sshdSetup", {"reynard-security-sshd"}},
        {"sshdRemove", {"reynard-security-sshd", "--disable"}},
        {"fingerprintRemove", {"reynard-security-fingerprint", "--disable"}},
        {"fido2Remove", {"reynard-security-fido2", "--disable"}},
        {"dockerSetup", {"reynard-security-sudoless-docker"}},
        {"dockerRemove", {"reynard-security-sudoless-docker", "--disable"}},
        {"sudoPasswordless", {"reynard-sudo-passwordless"}},
        {"sudoPasswordlessOff", {"reynard-sudo-passwordless", "--disable"}},
        {"tpmUnlock", {"reynard-security-tpm-unlock"}},
        {"tpmUnlockOff", {"reynard-security-tpm-unlock", "--disable"}},
        {"sshSwitchTpm", {"bash", "-c", "reynard-security-ssh-agent && reynard-security-ssh-key"}},
        {"sshPublish", {"reynard-security-ssh-publish"}},
        {"sshRevoke", {"reynard-security-ssh-revoke"}},
        {"sshSync", {"reynard-security-ssh-sync"}},
        {"gitSetup", {"reynard-setup-git"}},
        {"githubLogin", {"gh", "auth", "login", "--web", "--git-protocol", "https"}},
        {"themeUpdate", {"reynard-theme-update"}},
        {"iconsUpdate", {"reynard-icons-update"}},
        {"screensaversUpdate", {"reynard-screensaver-update"}},
        {"imageUpdate", {"reynard-update-image"}},
        {"imageBuild", {"reynard-image-build"}},
        {"imageEditList", {"bash", "-c", "reynard image list; echo; echo 'Manage packages with: reynard image add <pkg> | reynard image remove <pkg>'; read -r -p 'Press Enter to close...' _"}},
        {"imageCustom", {"reynard-image-custom"}},
        {"imageCustomOff", {"reynard-image-custom", "--off"}},
        {"imageChannelLatest", {"reynard-image-channel", "latest"}},
        {"imageChannelStable", {"reynard-image-channel", "stable"}},
        {"imageLog", {"bash", "-c", "less +G \"$HOME/.local/state/reynard/update.log\""}},
        {"imageRestart", {"reynard-update-restart", "--reboot-only"}},
        {"miseUpdate", {"reynard-update-mise"}},
        {"rollcall", {"reynard-rollcall"}},
        {"batteryUsage", {"reynard-battery-usage"}},
        {"voxtypeConfig", {"reynard-voxtype-config"}},
        {"sshAgentRemove", {"reynard-security-ssh-agent", "--disable"}},
    };
    if (commands.contains(id))
        return commands.value(id);
    const QString kind = id.section(':', 0, 0), value = id.section(':', 1);
    if (kind == "region" && (value == "global" || value == "cn"))
        return {"reynard-region-set", value};
    if (kind == "topRow" && (value == "mediakeys" || value == "fnkeys"))
        return {"reynard-device-keyboard-toprow", value};
    if (kind == "font" || kind == "fontRemove")
        for (const QStringList &f : fontCatalog())
            if (f[0] == value)
                return {"reynard-software", kind == "font" ? "install" : "remove", "font-" + f[0]};
    return {};
}

// --- The Reynard menu ---------------------------------------------------------------
//
// Items are hidden the way Reynard's menu extension documents: an entry in
// ~/.config/reynard/extensions/reynard-menu.jsonc whose "when" is "false".
// The menu reads that file as JSON once whole-line // comments are gone and
// trailing commas dropped, and a later entry for the same id replaces an
// earlier one, so edits are made line by line and checked the same way.

static QString stripJsonc(const QString &raw) {
    static const QRegularExpression comments(R"(^\s*//[^\n]*(\n|$))", QRegularExpression::MultilineOption);
    static const QRegularExpression trailing(R"(,(\s*[}\]]))");
    QString out = raw;
    out.replace(comments, "");
    out.replace(trailing, "\\1");
    return out;
}

static bool validMenuText(const QString &text) {
    const QString stripped = stripJsonc(text);
    if (stripped.trimmed().isEmpty())
        return true;
    QJsonParseError error;
    const QJsonDocument doc = QJsonDocument::fromJson(stripped.toUtf8(), &error);
    return error.error == QJsonParseError::NoError && doc.isObject();
}

// An entry written on one line: `  "id": {...},`.
static QRegularExpression oneLineEntry(const QString &id) {
    return QRegularExpression("^(\\s*)\"" + QRegularExpression::escape(id) + "\"\\s*:\\s*(\\{.*\\})\\s*(,?)\\s*$");
}

// The brace depth at the start of each line (outside strings), so only the
// top-level keys of the file are taken for menu entries.
static QList<int> lineDepths(const QStringList &lines) {
    QList<int> depths;
    int depth = 0;
    for (const QString &line : lines) {
        depths << depth;
        if (line.trimmed().startsWith("//"))
            continue;
        bool inString = false;
        for (int i = 0; i < line.size(); ++i) {
            const QChar c = line[i];
            if (inString) {
                if (c == '\\') ++i;
                else if (c == '"') inString = false;
            } else if (c == '"') {
                inString = true;
            } else if (c == '{' || c == '[') {
                ++depth;
            } else if (c == '}' || c == ']') {
                --depth;
            }
        }
    }
    return depths;
}

QString Store::menuFile() const {
    return m_paths.config + "/reynard/extensions/reynard-menu.jsonc";
}

// Reynard's own menu as shipped, keyed by item id. Read-only: it belongs to
// the reynard package.
QJsonObject Store::defaultMenuItems() const {
    const QString defaults = readText(m_paths.reynard + "/default/reynard/reynard-menu.jsonc");
    return QJsonDocument::fromJson(stripJsonc(defaults).toUtf8()).object();
}

QVariant Store::listMenu() {
    // Reynard's own items, in the order its file lists them (one per line).
    const QString defaults = readText(m_paths.reynard + "/default/reynard/reynard-menu.jsonc");
    const QJsonObject defaultItems = QJsonDocument::fromJson(stripJsonc(defaults).toUtf8()).object();
    static const QRegularExpression key(R"re(^\s*"([a-z0-9][a-z0-9._-]*)"\s*:)re");
    QStringList order;
    const QStringList defaultLines = defaults.split('\n');
    const QList<int> defaultDepths = lineDepths(defaultLines);
    for (int i = 0; i < defaultLines.size(); ++i) {
        const auto m = key.match(defaultLines[i]);
        if (m.hasMatch() && defaultDepths[i] == 1 && !order.contains(m.captured(1)))
            order << m.captured(1);
    }

    // The user's entries: the last one-line entry for an id is the one in
    // force; an entry over several lines is theirs to edit by hand.
    const QStringList lines = readText(menuFile()).split('\n');
    QHash<QString, QJsonObject> user;
    QSet<QString> multiLine;
    QStringList userOrder;
    const QList<int> depths = lineDepths(lines);
    for (int i = 0; i < lines.size(); ++i) {
        const QString &line = lines[i];
        const auto m = key.match(line);
        if (!m.hasMatch() || depths[i] != 1)
            continue;
        const QString id = m.captured(1);
        if (!userOrder.contains(id))
            userOrder << id;
        const auto one = oneLineEntry(id).match(line);
        if (one.hasMatch())
            user.insert(id, QJsonDocument::fromJson(one.captured(2).toUtf8()).object());
        else
            multiLine.insert(id);
    }
    for (const QString &id : userOrder)
        if (!order.contains(id))
            order << id;

    QVariantList out;
    for (const QString &id : order) {
        const QJsonObject d = defaultItems.value(id).toObject();
        const QJsonObject u = user.value(id);
        QVariantMap item;
        item["id"] = id;
        item["label"] = u.value("label").toString(d.value("label").toString(id));
        item["icon"] = u.value("icon").toString(d.value("icon").toString());
        item["depth"] = id.count('.');
        item["parent"] = id.contains('.') ? id.section('.', 0, -2) : QString();
        item["hidden"] = u.value("when").toString() == "false";
        item["editable"] = !multiLine.contains(id);
        item["custom"] = !defaultItems.contains(id);
        out << item;
    }
    return out;
}

// Hides and shows menu items in one pass over the file: read once, every
// edit made in memory, the result checked as the menu will read it, written
// once. Items set over several lines are the user's and are left alone.
QString Store::editMenu(const QStringList &hide, const QStringList &show, QJsonObject &kept, QStringList &skipped) {
    const QString file = menuFile();
    QString text = readText(file);
    if (text.trimmed().isEmpty())
        text = "{\n}\n";
    QStringList lines = text.split('\n');
    static const QRegularExpression startsEntry(R"re(^\s*"([a-z0-9][a-z0-9._-]*)"\s*:)re");

    // Where each id's top-level entries are, found afresh after each edit
    // since edits move lines.
    auto entriesFor = [&](const QString &id, bool &multi) {
        QList<int> found;
        multi = false;
        const QList<int> depths = lineDepths(lines);
        for (int i = 0; i < lines.size(); ++i) {
            const auto m = startsEntry.match(lines[i]);
            if (!m.hasMatch() || m.captured(1) != id || depths[i] != 1)
                continue;
            if (!oneLineEntry(id).match(lines[i]).hasMatch())
                multi = true;
            found << i;
        }
        return found;
    };
    auto rewrite = [&](const QString &id, int i, const QJsonObject &entry) {
        const auto m = oneLineEntry(id).match(lines[i]);
        if (entry.isEmpty())
            lines.removeAt(i);
        else
            lines[i] = m.captured(1) + "\"" + id + "\": "
                       + QString::fromUtf8(QJsonDocument(entry).toJson(QJsonDocument::Compact)) + ",";
    };
    int brace = -1;
    for (int i = 0; i < lines.size() && brace < 0; ++i)
        if (lines[i].trimmed().startsWith('{'))
            brace = i;
    if (brace < 0)
        return tr("Your menu file isn't a JSON object; fix it by hand first");

    QStringList added;
    for (const QString &id : hide) {
        bool multi = false;
        const QList<int> entries = entriesFor(id, multi);
        if (multi) {
            skipped << id;
            continue;
        }
        if (entries.isEmpty()) {
            added << "  \"" + id + "\": {\"when\": \"false\"},";
            continue;
        }
        const int last = entries.last();
        QJsonObject entry = QJsonDocument::fromJson(oneLineEntry(id).match(lines[last]).captured(2).toUtf8()).object();
        const QString when = entry.value("when").toString();
        if (when == "false")
            continue;
        // A condition the user wrote is kept aside while hidden.
        if (!when.isEmpty())
            kept.insert(id, when);
        entry.insert("when", "false");
        rewrite(id, last, entry);
    }
    // New lines go together, straight after the opening brace; the menu
    // ignores a trailing comma.
    for (int k = added.size() - 1; k >= 0; --k)
        lines.insert(brace + 1, added[k]);

    for (const QString &id : show) {
        bool multi = false;
        const QList<int> entries = entriesFor(id, multi);
        if (multi) {
            skipped << id;
            continue;
        }
        // Every entry that hides it, from the bottom up so line numbers hold.
        for (int k = entries.size() - 1; k >= 0; --k) {
            const int i = entries[k];
            QJsonObject entry = QJsonDocument::fromJson(oneLineEntry(id).match(lines[i]).captured(2).toUtf8()).object();
            if (entry.value("when").toString() != "false")
                continue;
            if (kept.contains(id))
                entry.insert("when", kept.value(id));
            else
                entry.remove("when");
            rewrite(id, i, entry);
        }
        kept.remove(id);
    }

    const QString next = lines.join('\n');
    if (next == text)
        return {};
    if (!validMenuText(next))
        return tr("Changing the menu file would break it, so nothing was changed");
    backUpFile(file);
    QDir().mkpath(QFileInfo(file).absolutePath());
    QSaveFile out(file);
    const QByteArray data = next.toUtf8();
    if (!out.open(QIODevice::WriteOnly) || out.write(data) != data.size() || !out.commit())
        return tr("Could not write %1").arg(file);
    return {};
}

// The menu's search looks at every item, not only the ones a hidden
// section shows, so hiding a section hides what is in it too. Which
// children a section hid is remembered, so showing it again brings back
// those and leaves alone any the user had hidden one by one.
QString Store::menuAction(const QString &action, const QString &id) {
    static const QRegularExpression validId("^[a-z0-9][a-z0-9._-]*$");
    if (!id.isEmpty() && !validId.match(id).hasMatch())
        return tr("Unknown menu item %1").arg(id);

    QMutexLocker lock(&m_stateLock);
    QJsonObject state = ownState();
    QJsonObject kept = state.value("menuWhen").toObject();
    QJsonObject cascade = state.value("menuCascade").toObject();

    QHash<QString, bool> hiddenNow;
    QStringList all;
    for (const QVariant &v : listMenu().toList()) {
        const QVariantMap item = v.toMap();
        all << item.value("id").toString();
        hiddenNow.insert(item.value("id").toString(), item.value("hidden").toBool());
    }
    if (!id.isEmpty() && !all.contains(id))
        return tr("Unknown menu item %1").arg(id);
    auto visibleInside = [&](const QString &section) {
        QStringList out;
        for (const QString &other : all)
            if (other.startsWith(section + ".") && !hiddenNow.value(other))
                out << other;
        return out;
    };
    auto remember = [&](const QString &section, const QStringList &children) {
        QJsonArray list = cascade.value(section).toArray();
        for (const QString &c : children)
            if (!list.contains(c))
                list << c;
        if (!list.isEmpty())
            cascade.insert(section, list);
    };

    QStringList hide, show;
    if (action == "menu.hide") {
        const QStringList children = visibleInside(id);
        hide << id << children;
        remember(id, children);
    } else if (action == "menu.show") {
        show << id;
        for (const QJsonValue &c : cascade.value(id).toArray())
            show << c.toString();
        cascade.remove(id);
    } else if (action == "menu.hideInside") {
        // For sections hidden before this was done for them: each hidden
        // section's visible items, or every hidden section's when no id.
        QStringList sections;
        if (!id.isEmpty())
            sections << id;
        else
            for (const QString &other : all)
                if (hiddenNow.value(other))
                    sections << other;
        for (const QString &section : sections) {
            const QStringList children = visibleInside(section);
            hide << children;
            remember(section, children);
        }
        hide.removeDuplicates();
    } else if (action == "menu.showAll") {
        // Back to Reynard's menu: every hidden item shown, conditions the
        // user wrote put back, and their own entries left as they are. A
        // copy of the file as it was is kept first, so the hiding can be
        // brought back by hand.
        for (const QString &other : all)
            if (hiddenNow.value(other))
                show << other;
        cascade = QJsonObject();
        if (!show.isEmpty() && !backUpFile(menuFile(), true))
            return tr("Could not back up %1").arg(menuFile());
    } else {
        return tr("Unknown action %1").arg(action);
    }

    QStringList skipped;
    if (QString error = editMenu(hide, show, kept, skipped); !error.isEmpty())
        return error;
    state.insert("menuWhen", kept);
    state.insert("menuCascade", cascade);
    if (QString error = saveOwnState(state); !error.isEmpty())
        return error;
    if (!skipped.isEmpty())
        return tr("Left as they are, being set over several lines in your menu file: %1").arg(skipped.join(", "));
    return {};
}

// --- The app's icon ------------------------------------------------------------------
//
// Launchers like Keystroke draw Reynard's own entries as a Nerd Font glyph
// in the theme's text color on a faint tile of the same color, and an app's
// icon as-is. So the icon is drawn the same way, from the same font's
// "tune" glyph, in the current theme's colors, and drawn again whenever the
// theme changes.

// md-tune (U+F062E) from JetBrainsMono Nerd Font, moved to the origin and
// flipped to SVG's y-down; it is 750 font units square.
static const char *tuneGlyph = "M0 584V666H250V584ZM0 84V166H416V84ZM416 750V666H750V584H416V500H334V750ZM166 250V334H0V416H166V500H250V250ZM750 416V334H334V416ZM500 250H584V166H750V84H584V0H500Z";

QString Store::iconSvg(const QString &foreground, double rounding) {
    // The glyph is set at 72% of the icon's size, as Keystroke sets its
    // glyphs against the space it gives an app icon.
    const double scale = 0.72 * 256 / 1000, size = 750 * scale, offset = (256 - size) / 2;
    const double radius = qBound(0.0, rounding, 9.0) * 256 / 24;
    return QStringLiteral(
               "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" width=\"256\" height=\"256\">\n"
               "  <rect width=\"256\" height=\"256\" rx=\"%1\" fill=\"%2\" fill-opacity=\"0.07\"/>\n"
               "  <path transform=\"translate(%3 %3) scale(%4)\" fill=\"%2\" fill-opacity=\"0.8\" d=\"%5\"/>\n"
               "</svg>\n")
        .arg(radius, 0, 'f', 1).arg(foreground).arg(offset, 0, 'f', 2).arg(scale, 0, 'f', 5).arg(QString::fromLatin1(tuneGlyph));
}

QString Store::iconPath() const {
    return m_paths.data + "/icons/hicolor/scalable/apps/den.svg";
}

// The icon in the current theme's text color and window rounding, in the
// user's icon folder, which wins over the packaged one. An icon set in use
// (Papercraft unless picked otherwise) owns that path instead: it links its
// own den.svg there, and this writes nothing over it.
QString Store::writeThemedIcon() {
    const QString path = iconPath();
    const QFileInfo info(path);
    if (info.isSymLink())
        return {};
    QString set = readText(m_paths.state + "/reynard/current/icons.name").trimmed();
    if (set.isEmpty())
        set = QStringLiteral("papercraft");
    if (set != "original") {
        // Ours from before the set owned the path keeps the set's icon from
        // ever linking in; remove it and redraw the set once. A user's own
        // icon, which never contains this glyph, is kept.
        if (info.isFile() && readText(path).contains(QLatin1String(tuneGlyph))) {
            QFile::remove(path);
            runOk("reynard-theme-set-icons", {}, 30000);
        }
        return {};
    }
    const QVariantMap colors = Theme::readColors(m_paths.state + "/reynard/current/theme/colors.toml");
    const QString foreground = colors.value("foreground", "#a9b1d6").toString();
    static const QRegularExpression hex("^#[0-9a-fA-F]{6}$");
    if (!hex.match(foreground).hasMatch())
        return tr("The theme's foreground color isn't a color");
    int rounding = 0;
    if (m_paths.hyprland)
        rounding = QJsonDocument::fromJson(run("hyprctl", {"-j", "getoption", "decoration:rounding"}, 2000).out)
                       .object().value("int").toInt(0);
    const QString svg = iconSvg(foreground, rounding);
    if (readText(path) == svg)
        return {};
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile out(path);
    if (!out.open(QIODevice::WriteOnly) || out.write(svg.toUtf8()) < 0 || !out.commit())
        return tr("Could not write %1").arg(path);
    return {};
}

// A theme-set hook so the icon follows theme changes made anywhere, not only
// while Settings is open. Installed through `reynard hook install`.
QString Store::ensureIconHook() {
    const QString hook = m_paths.config + "/reynard/hooks/theme-set.d/den-icon";
    if (QFileInfo::exists(hook))
        return {};
    QTemporaryDir dir;
    const QString script = dir.filePath("den-icon");
    QFile file(script);
    if (!file.open(QIODevice::WriteOnly))
        return tr("Could not write %1").arg(script);
    file.write("#!/bin/bash\n"
               "# Draws the Settings app icon in the new theme's colors (installed by Settings).\n"
               "command -v den >/dev/null && den icon >/dev/null 2>&1\n"
               "exit 0\n");
    file.close();
    return runOk("reynard-hook-install", {"theme-set", script}, 10000);
}

// --- Restore Defaults -------------------------------------------------------------------
//
// What Reynard ships, from its own files: default/hypr/input.lua and
// looknfeel.lua, config/reynard/shell.json, and its commands' resets.
// Settings that are personal (keyboard layouts, the computer's name, the
// theme) have no default here and are never reset.

static const QHash<QString, QVariant> &reynardDefaults() {
    static const QHash<QString, QVariant> d{
        {"appearance.corners", "theme"}, {"appearance.transparency", "transparent"}, {"appearance.animations", true},
        {"appearance.motion", "default"}, {"appearance.blur", true}, {"appearance.opacityGlassy", 75.0},
        {"appearance.opacityActive", 98.5}, {"appearance.opacityInactive", 96.0},
        {"appearance.cursorShake", true}, {"appearance.cursorShakeSize", 4.0}, {"appearance.cursorShakeEffort", "medium"},
        {"appearance.cursorEffect", "none"}, {"appearance.cursorMelt", true},
        {"appearance.font", "JetBrainsMono Nerd Font"}, {"appearance.textSize", 12}, {"fonts.cjk", "default"},
        {"desktop.barVisible", true}, {"bar.batteryPercentage", false},
        {"desktop.dockPosition", "bottom"}, {"desktop.dockVisibility", "first-app"}, {"desktop.dockBackground", "auto"},
        {"desktop.dockSize", 100}, {"desktop.dockSpacing", 100}, {"desktop.dockPadding", 100}, {"desktop.dockMagnification", 115}, {"desktop.dockTrash", true}, {"desktop.dockBadges", true}, {"desktop.dockPreviews", true},
        {"desktop.launcherStyle", "compact"}, {"desktop.launcherColumns", "auto"}, {"desktop.launcherIconSize", 100},
        {"desktop.launcherRecent", true}, {"desktop.launcherCategories", false}, {"desktop.launcherNames", true},
        {"backstage.on", true}, {"backstage.plugged", "slow"}, {"backstage.battery", "slow-pause"}, {"backstage.pauseAfter", "5"},
        {"backstage.learn", true}, {"backstage.away", "battery"}, {"backstage.notice", true}, {"backstage.sound", true},
        {"backstage.microphone", true}, {"backstage.camera", true}, {"backstage.sharing", true}, {"backstage.downloads", true},
        {"backstage.serving", true}, {"backstage.commands", true}, {"backstage.copied", true}, {"backstage.asked", true},
        {"backstage.messages", true}, {"backstage.cores", "all"}, {"backstage.parkOnBattery", false}, {"backstage.memory", "short"},
        {"startup.session", "always"}, {"startup.commands", "off"}, {"startup.saving", "automatic"}, {"desktop.layout", "dwindle"}, {"desktop.tiling", "dwindle"}, {"desktop.masterSide", "left"}, {"desktop.masterNew", "large"}, {"desktop.scrolling", "sideways"}, {"desktop.snapOffer", "on"}, {"desktop.deckCards", "3"}, {"desktop.duoMain", "left"}, {"desktop.zonesFull", "share"}, {"desktop.workspaceCount", 5}, {"display.workspaces", "own"}, {"display.autoHdr", "off"},
        {"desktop.gaps", true}, {"desktop.gapsInner", 5}, {"desktop.gapsOuter", 10}, {"desktop.borderSize", 2},
        {"desktop.dimInactive", false}, {"desktop.cursorWarps", true},
        {"desktop.hideCursor", 0.0}, {"desktop.oneWindowRatio", false},
        {"lock.screensaverAfter", 150.0}, {"lock.lockAfter", 300.0}, {"lock.screensaver", true}, {"lock.stayAwake", false},
        {"lock.hint", ""}, {"lock.media", true}, {"lock.layout", true}, {"lock.power", true}, {"lock.pictureShape", "theme"}, {"lock.blur", 100}, {"lock.screenOff", 30.0}, {"lock.sleep", 0.0},
        {"power.suspendInMenu", true},
        {"notifications.doNotDisturb", false}, {"notifications.crashReports", true},
        {"display.nightLight", false}, {"display.nightSchedule", false}, {"display.nightStart", "20:00"},
        {"display.nightEnd", "07:00"}, {"display.nightTemperature", 4000},
        {"keyboard.repeatRate", 40}, {"keyboard.repeatDelay", 250}, {"keyboard.numlock", true},
        {"pointer.sensitivity", 0.0}, {"pointer.acceleration", "adaptive"}, {"pointer.naturalScroll", false},
        {"pointer.scrollSpeed", 1.0}, {"pointer.leftHanded", false}, {"pointer.touchpad", true}, {"pointer.touchscreen", true},
        {"trackpad.tapToClick", true}, {"trackpad.naturalScroll", false}, {"trackpad.twoFingerClick", true},
        {"trackpad.scrollSpeed", 0.4}, {"trackpad.disableWhileTyping", true}, {"trackpad.threeFingerDrag", false},
        {"trackpad.gestures", true},
        {"general.clockFormat", "dddd HH:mm"}, {"general.clockVerticalFormat", "HH\n—\nmm"}, {"general.autoTime", true},
        {"desktop.followMouse", 1}, {"desktop.resizeOnBorder", true}, {"desktop.focusOnActivate", true},
        {"desktop.preserveSplit", true}, {"desktop.columnWidth", 0.49}, {"desktop.hideOnKeyPress", true},
        {"desktop.warpOnWorkspace", true}, {"desktop.shadow", false}, {"desktop.fullscreenDesktop", false},
        {"appearance.backgroundIntros", true}, {"appearance.backgroundLoops", "auto"}, {"bar.scaleWithFont", true},
    };
    return d;
}

static bool sameValue(const QVariant &a, const QVariant &b) {
    if (!a.isValid() || !b.isValid())
        return false;
    bool okA = false, okB = false;
    const double x = a.toDouble(&okA), y = b.toDouble(&okB);
    if (okA && okB && a.typeId() != QMetaType::QString && b.typeId() != QMetaType::QString)
        return qAbs(x - y) < 1e-6;
    if (a.typeId() == QMetaType::Bool || b.typeId() == QMetaType::Bool)
        return a.toBool() == b.toBool();
    return a.toString() == b.toString();
}

// Reynard's keyboard options for the layouts in use: Compose on Shift+Caps,
// and both Alt keys to switch layouts when one of them can't type Latin.
QString Store::defaultKbOptions() const {
    QString nonLatin = " af am ara bd bg by et ge gr il in iq ir kg kh kz la lk mk mm mn mv np rs ru sy th tj ua ";
    static const QRegularExpression listed(R"re(non_latin_layouts\s*=\s*"([^"]+)")re");
    const auto m = listed.match(readText(m_paths.reynard + "/default/hypr/input.lua"));
    if (m.hasMatch())
        nonLatin = m.captured(1);
    QString options = "reynard:shift_caps_compose";
    for (const QString &layout : hyprGet("input:kb_layout").toString().split(',', Qt::SkipEmptyParts))
        if (nonLatin.contains(" " + layout.trimmed() + " ")) {
            options += ",grp:alts_toggle";
            break;
        }
    return options;
}

QVariantList Store::defaultsFor(const QString &pane) {
    QVariantList out;
    const QHash<QString, QVariant> &d = reynardDefaults();
    for (const Setting &s : m_settings) {
        if (s.pane != pane || !d.contains(s.id))
            continue;
        const QVariant now = s.read ? s.read() : QVariant();
        if (now.isValid() && !now.isNull() && !sameValue(now, d.value(s.id)))
            out << QVariantMap{{"id", s.id}, {"label", s.label}, {"value", now}, {"default", d.value(s.id)}};
    }
    // The parts that aren't single settings.
    if (pane == "keyboard" && hyprGet("input:kb_options").toString() != defaultKbOptions())
        out << QVariantMap{{"id", "keyboard.options"}, {"label", "Special keys"}, {"value", hyprGet("input:kb_options")},
                           {"default", defaultKbOptions()}};
    if (pane == "dock") {
        const QJsonArray pinned = QJsonDocument::fromJson(readText(m_paths.reynard + "/config/reynard/shell.json").toUtf8())
                                      .object().value("dock").toObject().value("pinned").toArray();
        QStringList want;
        for (const QJsonValue &v : pinned)
            want << v.toString();
        const QStringList now = output("reynard-dock", {"pinned"}).split('\n', Qt::SkipEmptyParts);
        if (!want.isEmpty() && now != want)
            out << QVariantMap{{"id", "desktop.dockPinned"}, {"label", "Pinned apps"},
                               {"value", now.isEmpty() ? QStringLiteral("none") : now.join(", ")}, {"default", want.join(", ")}};
    }
    if (pane == "bar")
        out << QVariantMap{{"id", "bar.layout"}, {"label", "Widgets, position, and background"}, {"value", ""},
                           {"default", "Reynard's bar"}};
    if (pane == "displays") {
        for (const char *file : {"settings", "options", "main"})
            if (QFileInfo(m_paths.state + "/reynard/monitors/" + file).size() > 0) {
                out << QVariantMap{{"id", "display.monitors"}, {"label", "Display layout, modes, scale and color"},
                                   {"value", ""}, {"default", "what suits each display"}};
                break;
            }
    }
    return out;
}

QString Store::resetPane(const QString &pane) {
    QStringList failed;
    const QHash<QString, QVariant> &d = reynardDefaults();
    for (const QVariant &change : defaultsFor(pane)) {
        const QString id = change.toMap().value("id").toString();
        QString error;
        if (id == "keyboard.options") {
            error = hyprSet({{"input:kb_options", defaultKbOptions()}});
        } else if (id == "desktop.dockPinned") {
            error = runOk("reynard-dock", QStringList{"pinned"} + change.toMap().value("default").toString().split(", "));
        } else if (id == "bar.layout") {
            // Reynard's own reset for the bar: its widgets, position, and
            // background, in one write.
            error = runOk("reynard-bar", {"defaults"}, 15000);
        } else if (id == "display.monitors") {
            error = runOk("reynard-display", {"forget", "all"}, 8000);
        } else if (d.contains(id)) {
            error = write(id, d.value(id));
        }
        if (!error.isEmpty())
            failed << change.toMap().value("label").toString() + ": " + error;
    }
    return failed.isEmpty() ? QString() : tr("Some settings were not restored: %1").arg(failed.join("; "));
}

// --- Your own menu items ----------------------------------------------------------------
//
// Items that aren't in Reynard's menu, kept in the same extension file:
// listed with all their fields, added as one-line entries, and edited or
// deleted whether they were written on one line or several.

// The lines a top-level entry spans: from its key to where the brace
// depth comes back to the top, or {-1, -1}.
static QPair<int, int> entryRange(const QStringList &lines, const QString &id) {
    static const QRegularExpression key(R"re(^\s*"([a-z0-9][a-z0-9._-]*)"\s*:)re");
    const QList<int> depths = lineDepths(lines);
    for (int i = 0; i < lines.size(); ++i) {
        const auto m = key.match(lines[i]);
        if (!m.hasMatch() || m.captured(1) != id || depths[i] != 1)
            continue;
        int end = i;
        while (end + 1 < lines.size() && depths[end + 1] > 1)
            ++end;
        return {i, end};
    }
    return {-1, -1};
}

static QJsonObject entryObject(const QStringList &lines, QPair<int, int> range) {
    QString block = lines.mid(range.first, range.second - range.first + 1).join('\n');
    block = block.mid(block.indexOf(':') + 1).trimmed();
    if (block.endsWith(','))
        block.chop(1);
    return QJsonDocument::fromJson(stripJsonc(block).toUtf8()).object();
}

QVariant Store::listMenuCustom() {
    const QString defaults = readText(m_paths.reynard + "/default/reynard/reynard-menu.jsonc");
    const QJsonObject defaultItems = QJsonDocument::fromJson(stripJsonc(defaults).toUtf8()).object();
    const QStringList lines = readText(menuFile()).split('\n');
    static const QRegularExpression key(R"re(^\s*"([a-z0-9][a-z0-9._-]*)"\s*:)re");
    const QList<int> depths = lineDepths(lines);
    QStringList ids;
    for (int i = 0; i < lines.size(); ++i) {
        const auto m = key.match(lines[i]);
        // Settings' own pages are switched in This App, not listed one by one.
        if (m.hasMatch() && depths[i] == 1 && !defaultItems.contains(m.captured(1)) && !ids.contains(m.captured(1))
            && !m.captured(1).startsWith("den-search"))
            ids << m.captured(1);
    }
    QVariantList out;
    for (const QString &id : ids) {
        const QJsonObject e = entryObject(lines, entryRange(lines, id));
        out << QVariantMap{{"id", id}, {"label", e.value("label").toString(id)}, {"icon", e.value("icon").toString()},
                           {"action", e.value("action").toString()}, {"description", e.value("description").toString()},
                           {"parent", id.contains('.') ? id.section('.', 0, -2) : QString()},
                           // Settings' entry is only hidden while its pages' submenu stands in for it.
                           {"hidden", e.value("when").toString() == "false" && id != "setup.den" && id != "den"},
                           // The Settings menu entry is the switch in Changes & Backup.
                           {"managed", id == "setup.den" || id == "den"}};
    }
    return out;
}

bool backUpFile(const QString &path, bool always) {
    const QFileInfo info(path);
    if (!info.isFile())
        return true;
    const QDir dir = info.dir();
    const QString prefix = info.fileName() + ".bak.den-";
    const QDateTime now = QDateTime::currentDateTime();
    const QString today = prefix + now.toString("yyyyMMdd");
    QStringList earlier = dir.entryList(QDir::Files | QDir::Hidden | QDir::System);
    earlier.removeIf([&](const QString &name) { return !name.startsWith(prefix); });
    if (!always && std::any_of(earlier.cbegin(), earlier.cend(), [&](const QString &name) { return name.startsWith(today); }))
        return true;
    const QString copy = always ? prefix + now.toString("yyyyMMdd-HHmmss") : today;
    if (earlier.contains(copy))
        return true;
    if (!QFile::copy(path, dir.filePath(copy)))
        return false;
    for (const QString &name : std::as_const(earlier))
        QFile::remove(dir.filePath(name));
    return true;
}

// Writes the menu file after `change`, checked as the menu reads it, with a
// copy of the file as it was.
QString Store::rewriteMenu(const std::function<QString(QStringList &)> &change) {
    const QString file = menuFile();
    QString text = readText(file);
    if (text.trimmed().isEmpty())
        text = "{\n}\n";
    QStringList lines = text.split('\n');
    if (QString error = change(lines); !error.isEmpty())
        return error;
    const QString next = lines.join('\n');
    if (!validMenuText(next))
        return tr("Changing the menu file would break it, so nothing was changed");
    backUpFile(file);
    QDir().mkpath(QFileInfo(file).absolutePath());
    QSaveFile out(file);
    const QByteArray data = next.toUtf8();
    if (!out.open(QIODevice::WriteOnly) || out.write(data) != data.size() || !out.commit())
        return tr("Could not write %1").arg(file);
    return {};
}

QString Store::menuItemAction(const QString &action, const QVariantMap &item) {
    static const QRegularExpression validId("^[a-z0-9][a-z0-9._-]*$");
    const QString label = item.value("label").toString().trimmed();
    const QString icon = item.value("icon").toString().trimmed();
    const QString command = item.value("action").toString().trimmed();
    const QString description = item.value("description").toString().trimmed();
    for (const QString &field : {label, icon, command, description})
        if (field.contains('\n'))
            return tr("Keep each field on one line");

    auto entryFor = [&](QJsonObject base) {
        base.insert("label", label);
        if (icon.isEmpty()) base.remove("icon"); else base.insert("icon", icon);
        if (command.isEmpty()) base.remove("action"); else base.insert("action", command);
        if (description.isEmpty()) base.remove("description"); else base.insert("description", description);
        return base;
    };
    auto lineFor = [](const QString &id, const QJsonObject &entry) {
        return "  \"" + id + "\": " + QString::fromUtf8(QJsonDocument(entry).toJson(QJsonDocument::Compact)) + ",";
    };

    if (action == "menu.addItem") {
        if (label.isEmpty())
            return tr("Give the item a name");
        const QString parent = item.value("parent").toString();
        if (!parent.isEmpty() && !validId.match(parent).hasMatch())
            return tr("Unknown menu section %1").arg(parent);
        // The id comes from the name, under the section it goes in, and is
        // made unique against everything already in the menu.
        QString slug = label.toLower();
        slug.replace(QRegularExpression("[^a-z0-9]+"), "-");
        slug.remove(QRegularExpression("^-+|-+$"));
        if (slug.isEmpty())
            slug = "item";
        QStringList taken;
        for (const QVariant &v : listMenu().toList())
            taken << v.toMap().value("id").toString();
        const QString stem = (parent.isEmpty() ? QString() : parent + ".") + slug;
        QString id = stem;
        for (int n = 2; taken.contains(id); ++n)
            id = stem + "-" + QString::number(n);
        return rewriteMenu([&](QStringList &lines) {
            int brace = -1;
            for (int i = 0; i < lines.size() && brace < 0; ++i)
                if (lines[i].trimmed().startsWith('{'))
                    brace = i;
            if (brace < 0)
                return tr("Your menu file isn't a JSON object; fix it by hand first");
            // An empty object on one line is opened up so the entry has a line.
            if (lines[brace].trimmed() == "{}") {
                lines[brace] = "{";
                lines.insert(brace + 1, "}");
            }
            lines.insert(brace + 1, lineFor(id, entryFor(QJsonObject())));
            return QString();
        });
    }

    const QString id = item.value("id").toString();
    if (!validId.match(id).hasMatch())
        return tr("Unknown menu item %1").arg(id);
    if (action == "menu.editItem") {
        if (label.isEmpty())
            return tr("Give the item a name");
        return rewriteMenu([&](QStringList &lines) {
            const auto range = entryRange(lines, id);
            if (range.first < 0)
                return tr("Unknown menu item %1").arg(id);
            // Fields the window doesn't show (when, aliases, ...) are kept.
            const QJsonObject entry = entryFor(entryObject(lines, range));
            for (int i = range.second; i >= range.first; --i)
                lines.removeAt(i);
            lines.insert(range.first, lineFor(id, entry));
            return QString();
        });
    }
    if (action == "menu.removeItem") {
        // A submenu goes with everything inside it.
        return rewriteMenu([&](QStringList &lines) {
            bool removed = true, any = false;
            while (removed) {
                removed = false;
                static const QRegularExpression key(R"re(^\s*"([a-z0-9][a-z0-9._-]*)"\s*:)re");
                const QList<int> depths = lineDepths(lines);
                for (int i = 0; i < lines.size(); ++i) {
                    const auto m = key.match(lines[i]);
                    if (!m.hasMatch() || depths[i] != 1)
                        continue;
                    const QString found = m.captured(1);
                    if (found != id && !found.startsWith(id + "."))
                        continue;
                    const auto range = entryRange(lines, found);
                    for (int k = range.second; k >= range.first; --k)
                        lines.removeAt(k);
                    removed = any = true;
                    break;
                }
            }
            return any ? QString() : tr("Unknown menu item %1").arg(id);
        });
    }
    return tr("Unknown action %1").arg(action);
}
