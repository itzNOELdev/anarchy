// Coding agent subscription accounts and instructions, webcam controls and
// tuning, laptop speaker tuning, and the Shure MV7+ microphone's own DSP.
#include "store.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QVariantMap>

static QString tr(const char *text) { return QCoreApplication::translate("Store", text); }

static bool validAgentProvider(const QString &p) {
    return QStringList{"claude", "codex", "grok", "agy"}.contains(p);
}

static bool validSimpleId(const QString &s) {
    static const QRegularExpression valid("^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$");
    return valid.match(s).hasMatch() && !s.contains("..");
}

// What a tuning command's status says: whether one ships for this laptop, its
// name, and whether its service runs.
struct Tuning {
    QString name;
    bool active = false;
};

static Tuning parseTuning(const QString &status) {
    static const QRegularExpression matches("(?m)^Matches:\\s+(.*) \\([^()]*\\)$");
    static const QRegularExpression active("(?m)^(?:Host|Relay) service:\\s+active\\b");
    return {matches.match(status).captured(1).trimmed(), active.match(status).hasMatch()};
}

// One status command answers for many settings, and the microphone answers only
// one question at a time, so a page's worth of reads shares an answer.
QJsonObject Store::deviceStatus(const QString &command) {
    QMutexLocker lock(&m_deviceLock);
    auto &[age, object] = m_deviceStatus[command];
    if (!age.isValid() || age.elapsed() > 1000) {
        const ProcResult r = run(command, {"status", "--json"}, 5000);
        object = r.ok() ? QJsonDocument::fromJson(r.out).object() : QJsonObject();
        age.start();
    }
    return object;
}

QString Store::deviceSet(const QString &command, const QStringList &args) {
    const QString error = runOk(command, args, 10000);
    QMutexLocker lock(&m_deviceLock);
    m_deviceStatus.remove(command);
    return error;
}

void Store::buildAgents() {
    struct TuningSetting { const char *id; const char *pane; const char *label; const char *command; };
    for (const TuningSetting &t : {
             TuningSetting{"camera.tuning", "camera", QT_TRANSLATE_NOOP("Setting", "Laptop camera tuning"), "anarchy-camera-tuning"},
             TuningSetting{"sound.speakerTuning", "sound", QT_TRANSLATE_NOOP("Setting", "Laptop speaker tuning"), "anarchy-audio-tuning"}}) {
        Setting s;
        s.id = t.id; s.pane = t.pane; s.type = "bool"; s.label = t.label;
        const QString command = t.command;
        s.read = [this, command] {
            const Tuning tuning = parseTuning(output(command, {"status"}, 5000));
            return tuning.name.isEmpty() ? QVariant() : QVariant(tuning.active);
        };
        s.write = [this, command](const QVariant &v) { return runOk(command, {v.toBool() ? "on" : "off"}, 20000); };
        add(s);
    }

    struct CameraControl { const char *key; const char *label; double min, max; };
    for (const CameraControl &c : {
             CameraControl{"brightness", QT_TRANSLATE_NOOP("Setting", "Camera brightness"), -1, 1},
             CameraControl{"gamma", QT_TRANSLATE_NOOP("Setting", "Camera gamma"), 0.5, 3},
             CameraControl{"contrast", QT_TRANSLATE_NOOP("Setting", "Camera contrast"), 0, 2},
             CameraControl{"saturation", QT_TRANSLATE_NOOP("Setting", "Camera saturation"), 0, 2},
             CameraControl{"warmth", QT_TRANSLATE_NOOP("Setting", "Camera warmth"), -1, 1},
             CameraControl{"tint", QT_TRANSLATE_NOOP("Setting", "Camera tint"), -1, 1}}) {
        Setting s;
        const QString key = c.key;
        s.id = "camera." + key; s.pane = "camera"; s.type = "real"; s.label = c.label;
        s.min = c.min; s.max = c.max; s.step = 0.05;
        s.read = [this, key] {
            const QJsonObject o = deviceStatus("anarchy-camera");
            const QJsonValue v = o.value("values").toObject().value(key);
            return o.value("installed").toBool() && v.isDouble() ? QVariant(v.toDouble()) : QVariant();
        };
        s.write = [this, key](const QVariant &v) {
            return deviceSet("anarchy-camera", {key, "--", QString::number(v.toDouble(), 'f', 2)});
        };
        add(s);
    }

    // The microphone reports every setting as a number; a choice is its place
    // in this list, and a setting without choices or a range is on or off.
    struct MicControl { const char *id; const char *key; const char *command; const char *label; QStringList choices; int min, max, step; };
    for (const MicControl &c : {
             MicControl{"sound.mv7Mode", "auto_level", "mode", QT_TRANSLATE_NOOP("Setting", "MV7+ level mode"), {"manual", "auto"}, 0, 0, 0},
             MicControl{"sound.mv7Gain", "gain_db", "gain", QT_TRANSLATE_NOOP("Setting", "MV7+ gain"), {}, 0, 36, 1},
             MicControl{"sound.mv7Tone", "tone_pct", "tone", QT_TRANSLATE_NOOP("Setting", "MV7+ tone"), {}, -100, 100, 5},
             MicControl{"sound.mv7Hpf", "hpf", "hpf", QT_TRANSLATE_NOOP("Setting", "MV7+ high-pass filter"), {"off", "75", "150"}, 0, 0, 0},
             MicControl{"sound.mv7Compressor", "compressor", "compressor", QT_TRANSLATE_NOOP("Setting", "MV7+ compressor"),
                        {"off", "light", "medium", "heavy"}, 0, 0, 0},
             MicControl{"sound.mv7Denoiser", "denoiser", "denoiser", QT_TRANSLATE_NOOP("Setting", "MV7+ real-time denoiser"), {}, 0, 0, 0},
             MicControl{"sound.mv7Popper", "popper_stopper", "popper", QT_TRANSLATE_NOOP("Setting", "MV7+ popper stopper"), {}, 0, 0, 0},
             MicControl{"sound.mv7Limiter", "limiter", "limiter", QT_TRANSLATE_NOOP("Setting", "MV7+ limiter"), {}, 0, 0, 0}}) {
        Setting s;
        const QString key = c.key, command = c.command;
        const QStringList choices = c.choices;
        const bool number = c.max > c.min;
        s.id = c.id; s.pane = "sound"; s.label = c.label;
        s.type = number ? "int" : choices.isEmpty() ? "bool" : "choice";
        for (const QString &choice : choices)
            s.choices << choice;
        if (number) {
            s.min = c.min; s.max = c.max; s.step = c.step;
        }
        s.read = [this, key, choices, number] {
            const QJsonValue v = deviceStatus("anarchy-audio-mv7plus").value("state").toObject().value(key);
            if (!v.isDouble())
                return QVariant();
            const int n = qRound(v.toDouble());
            if (number)
                return QVariant(n);
            return choices.isEmpty() ? QVariant(n == 1) : QVariant(choices.value(n));
        };
        s.write = [this, command, choices, number](const QVariant &v) {
            const QString value = number ? QString::number(v.toInt())
                                : choices.isEmpty() ? QString(v.toBool() ? "on" : "off") : v.toString();
            return deviceSet("anarchy-audio-mv7plus", {command, "--", value});
        };
        add(s);
    }
}

QVariant Store::listAgents(const QString &name) {
    if (name == "agentAccounts")
        return QJsonDocument::fromJson(run("anarchy-agent-account-list", {"--json"}, 10000).out).array().toVariantList();
    if (name == "agentInfo")
        return QVariantMap{{"instructionsExists", QFileInfo(m_paths.home + "/.agents/AGENTS.md").isFile()}};
    if (name == "camera") {
        const Tuning tuning = parseTuning(output("anarchy-camera-tuning", {"status"}, 5000));
        return QVariantMap{
            {"webcam", run("anarchy-hw-webcam", {}).ok()},
            {"tuningName", tuning.name},
            {"tuningActive", tuning.active},
            {"privacy", output("anarchy-camera-privacy", {"status"}, 5000)},
            {"hasControls", deviceStatus("anarchy-camera").value("installed").toBool()}};
    }
    if (name == "audioExtras")
        return QVariantMap{
            {"tuningName", parseTuning(output("anarchy-audio-tuning", {"status"}, 5000)).name},
            {"mv7Connected", deviceStatus("anarchy-audio-mv7plus").contains("state")}};
    return {};
}

QString Store::actAgents(const QString &action, const QVariantList &args) {
    const QString a0 = args.value(0).toString().trimmed();
    const QString a1 = args.value(1).toString().trimmed();
    if (action == "agent.accountCopy") {
        // ssh would read a leading dash as an option.
        static const QRegularExpression host("^[A-Za-z0-9_][A-Za-z0-9_.@:%-]{0,252}$");
        if (!host.match(a0).hasMatch())
            return tr("Enter a computer to copy to, like name@host");
        return launchTerminal({"anarchy-agent-account-copy", a0});
    }
    if (action == "agent.instructionsEdit")
        return launch("anarchy-launch-editor", {m_paths.home + "/.agents/AGENTS.md"});
    if (action == "agent.instructionsLink")
        return runOk("anarchy-agent-instructions", {}, 15000);
    if (action.startsWith("agent.")) {
        if (!validAgentProvider(a0))
            return tr("Unknown provider %1").arg(a0);
        if (action == "agent.accountAdd")
            return launchTerminal({"anarchy-agent-account-add", a0});
        if (action == "agent.accountThreshold") {
            const int pct = args.value(1).toInt();
            if (pct < 50 || pct > 100)
                return tr("Choose a percentage between 50 and 100");
            return runOk("anarchy-agent-account-threshold", {a0, QString::number(pct)}, 15000);
        }
        if (!validSimpleId(a1))
            return tr("Unknown account %1").arg(a1);
        if (action == "agent.accountUse")
            return runOk("anarchy-agent-account-use", {a0, a1}, 15000);
        if (action == "agent.accountRename") {
            const QString label = args.value(2).toString().trimmed();
            if (label.isEmpty() || label.size() > 64 || label.contains('\n'))
                return tr("Enter a short name for this account");
            return runOk("anarchy-agent-account-rename", {a0, a1, label}, 15000);
        }
        if (action == "agent.accountRemove")
            return launchTerminal({"anarchy-agent-account-remove", a0, a1});
    }
    if (action == "camera.reset")
        return deviceSet("anarchy-camera", {"reset"});
    if (action == "camera.tuningReset")
        return runOk("anarchy-camera-tuning", {"reset"}, 15000);
    return tr("Unknown action %1").arg(action);
}
