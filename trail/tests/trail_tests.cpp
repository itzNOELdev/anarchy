#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTemporaryDir>
#include <QtTest>

#include "backend.h"
#include "markdown.h"
#include "pictures.h"
#include "scroller.h"
#include "sidebuttons.h"
#include "theme.h"
#include "translator.h"

namespace {

bool write(const QString &path, const QByteArray &contents) {
    QFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size();
}

int lines(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll().count('\n') : 0;
}

// The window's item with this objectName. What a Repeater, ListView or Loader
// makes isn't a QObject child of the window, so findChild never finds it; walk
// the items instead. Popups aren't items: find those with findChild.
QQuickItem *item(QQuickItem *from, const QString &name) {
    for (auto *child : from->childItems()) {
        if (child->objectName() == name)
            return child;
        if (auto *found = item(child, name))
            return found;
    }
    return nullptr;
}

// A hyprctl that answers with response.json beside it and counts its calls.
QString fakeHyprctl(const QString &directory) {
    const QString command = directory + "/hyprctl";
    write(command, "#!/bin/bash\necho >> '" + directory.toUtf8() + "/calls'\ncat '" + directory.toUtf8()
                       + "/response.json'\n");
    QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    return command;
}

QJsonObject readCatalog(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.readAll()).object() : QJsonObject();
}

// Every text the sources hand to qsTr() or tr(), and whether a call passes it
// a count. It walks the code a token at a time, so a string never hides a
// comment or the other way round, C++'s adjacent literals join, and QML's
// single quotes count. A text that isn't a literal can't be in a catalog.
QMap<QString, bool> translatables(const QString &folder, QStringList *problems) {
    QMap<QString, bool> found;
    for (const QFileInfo &info : QDir(folder).entryInfoList({"*.qml", "*.js", "*.cpp", "*.h"}, QDir::Files)) {
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QString code = QString::fromUtf8(file.readAll());
        qsizetype i = 0;
        auto literal = [&](QString *text) {
            const QChar quote = code[i++];
            for (; i < code.size() && code[i] != quote; ++i) {
                if (code[i] == '\\' && i + 1 < code.size()) {
                    const QChar escaped = code[++i];
                    const int digits = escaped == 'u' ? 4 : escaped == 'x' ? 2 : 0;
                    bool hex = false;
                    const ushort unit = code.mid(i + 1, digits).toUShort(&hex, 16);
                    if (digits && hex) {
                        *text += QChar(unit);
                        i += digits;
                    } else {
                        *text += escaped == 'n' ? QChar('\n') : escaped == 't' ? QChar('\t') : escaped;
                    }
                } else {
                    *text += code[i];
                }
            }
            ++i;
        };
        auto skipSpace = [&] {
            while (i < code.size() && code[i].isSpace())
                ++i;
        };
        while (i < code.size()) {
            const QChar c = code[i];
            if (code.mid(i, 2) == "//") {
                i = code.indexOf('\n', i);
                if (i < 0)
                    break;
            } else if (code.mid(i, 2) == "/*") {
                i = code.indexOf("*/", i + 2);
                if (i < 0)
                    break;
                i += 2;
            } else if (c == '"' || c == '\'') {
                QString skipped;
                literal(&skipped);
            } else if (c.isLetter() || c == '_') {
                const qsizetype start = i;
                while (i < code.size() && (code[i].isLetterOrNumber() || code[i] == '_'))
                    ++i;
                const QString word = code.mid(start, i - start);
                skipSpace();
                if ((word != "qsTr" && word != "tr") || i >= code.size() || code[i] != '(')
                    continue;
                ++i;
                skipSpace();
                if (i >= code.size() || (code[i] != '"' && code[i] != '\'')) {
                    *problems << info.fileName() + ": not a literal: " + code.mid(start, 40);
                    continue;
                }
                QString text;
                do {
                    literal(&text);
                    skipSpace();
                } while (i < code.size() && code[i] == '"');
                // The arguments after the text, to the call's closing parenthesis.
                int depth = 0, commas = 0;
                while (i < code.size()) {
                    const QChar d = code[i];
                    if (d == '"' || d == '\'') {
                        QString skipped;
                        literal(&skipped);
                        continue;
                    }
                    if (d == '(' || d == '[' || d == '{')
                        ++depth;
                    else if ((d == ')' || d == ']' || d == '}') && depth-- == 0)
                        break;
                    else if (d == ',' && depth == 0)
                        ++commas;
                    ++i;
                }
                found[text] = found.value(text) || commas >= 2;
            } else {
                ++i;
            }
        }
    }
    return found;
}

// A manual of three chapters, the second one long.
void writeManual(const QString &folder) {
    write(folder + "/README.md", "# Contents\n\n- [Hello](01-hello.md)\n\n## Using it\n\n- [Keys & Mice](02-keys.md)\n"
                                 "- [Gone](03-gone.md)\n- [Last](04-last.md)\n");
    write(folder + "/01-hello.md", "# Hello\n\nSee [the tail](02-keys.md#tail), [a file](../LICENSE) "
                                   "or [the web](https://example.org/).\n");
    QByteArray keys = "# Keys\n\n";
    for (int i = 0; i < 60; ++i)
        keys += "Paragraph about nothing much.\n\n";
    write(folder + "/02-keys.md", keys + "## Tail\n\nThe zebra key.\n\n" + keys.mid(8));
    write(folder + "/04-last.md", "# Last\n\nA zebra crossing, and a key.\n");
}

QVariantMap block(const QString &markdown, int index = 0) {
    return Markdown::blocks(markdown).value(index).toMap();
}

} // namespace

class TrailTests : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() {
        QQuickStyle::setStyle("Material");
        qmlRegisterType<Scroller>("Trail", 1, 0, "Scroller");
        qmlRegisterType<MovingPicture>("Trail", 1, 0, "MovingPicture");
    }

    void inlineMarkdown_data() {
        QTest::addColumn<QString>("markdown");
        QTest::addColumn<QString>("html");
        QTest::newRow("marks") << "**a** and *b* and _c_" << "<b>a</b> and <i>b</i> and <i>c</i>";
        QTest::newRow("names") << "SNARE_SCREEN_DIR and 2 * 3 * 4" << "SNARE_SCREEN_DIR and 2 * 3 * 4";
        QTest::newRow("code") << "`<id> *x* [y](z)` & <b>" << "<code>&lt;id&gt; *x* [y](z)</code> &amp; &lt;b&gt;";
        QTest::newRow("code in a link") << "[`a]b`](c.md#d)" << "<a href=\"c.md#d\"><code>a]b</code></a>";
        QTest::newRow("link with parentheses")
            << "[vi](<https://e.org/T_(x)>)" << "<a href=\"https://e.org/T_(x)\">vi</a>";
        QTest::newRow("menu path") << "_Setup > Config > [file]_" << "<i>Setup &gt; Config &gt; [file]</i>";
        QTest::newRow("picture") << "a ![b](c.svg)!" << "a <img src=\"c.svg\">!";
        QTest::newRow("unclosed") << "a ` b [c] **d" << "a ` b [c] **d";
    }
    void inlineMarkdown() {
        QFETCH(QString, markdown);
        QTEST(Markdown::inlineHtml(markdown), "html");
    }

    void markdownBlocks() {
        const QVariantMap table = block("| A | B |\n| --- | :-: |\n| `x \\| y` | long words |\n| z |\n");
        QCOMPARE(table.value("type").toString(), QString("table"));
        const QVariantList rows = table.value("rows").toList();
        QCOMPARE(rows.size(), 2);
        QCOMPARE(rows[0].toStringList(), QStringList({"<code>x | y</code>", "long words"}));
        QCOMPARE(rows[1].toStringList(), QStringList({"z", ""}));
        QCOMPARE(table.value("longest").value<QList<int>>(), QList<int>({5, 10}));
        QCOMPARE(table.value("word").value<QList<int>>(), QList<int>({1, 5}));

        QCOMPARE(block("```lua\na = {\n\n  # b\n}\n```\n").value("code").toString(), QString("a = {\n\n  # b\n}"));
        QCOMPARE(block("3. three\n   more\n4. four").value("html").toString(), QString("three more"));
        QCOMPARE(block("3. three\n4. four", 1).value("marker").toString(), QString("4."));
        QCOMPARE(block("## What's `new`, then?\n\n## What's new, then?").value("anchor").toString(),
                 QString("whats-new-then"));
        QCOMPARE(block("## Same\n\n## Same", 1).value("anchor").toString(), QString("same-1"));
    }

    // The real manual beside this app: every chapter is in the contents, and
    // every link and picture in it leads somewhere.
    void theManualIsWhole() {
        const QString folder = QFileInfo(QFINDTESTDATA("../../reynard/manual/README.md")).absolutePath();
        // In the order of the contents, which isn't that of the names.
        QStringList files;
        QFile contents(folder + "/README.md");
        QVERIFY(contents.open(QIODevice::ReadOnly));
        static const QRegularExpression listed(R"(\]\(([0-9][^)]*\.md)\))");
        for (const auto &match : listed.globalMatch(QString::fromUtf8(contents.readAll())))
            files << match.captured(1);
        QVERIFY(!files.isEmpty());
        QHash<QString, QStringList> anchors;
        QStringList problems;
        for (const QString &file : files) {
            QFile chapter(folder + "/" + file);
            QVERIFY(chapter.open(QIODevice::ReadOnly));
            for (const QVariant &entry : Markdown::blocks(QString::fromUtf8(chapter.readAll())))
                anchors[file] << entry.toMap().value("anchor").toString();
        }
        Backend backend(folder);
        for (const QString &file : QDir(folder).entryList({"[0-9]*.md"}))
            if (!files.contains(file))
                problems << file + " is not in README.md";
        QCOMPARE(backend.chapters().size(), files.size());
        static const QRegularExpression link("<(?:a href|img src)=\"([^\"]*)\">");
        for (int i = 0; i < backend.chapters().size(); ++i) {
            backend.show(i);
            for (const QVariant &entry : backend.page()) {
                const QVariantMap block = entry.toMap();
                if (block.value("type") == "image" && !block.value("size").toSize().isValid())
                    problems << files[i] + ": no picture " + block.value("source").toString();
                QString html = block.value("html").toString() + block.value("header").toStringList().join(' ');
                for (const QVariant &row : block.value("rows").toList())
                    html += row.toStringList().join(' ');
                for (const auto &match : link.globalMatch(html)) {
                    const QUrl url(match.captured(1));
                    const QString file = url.path().isEmpty() ? files[i] : url.path();
                    if (!url.scheme().isEmpty())
                        continue;
                    if (!QFileInfo::exists(folder + "/" + file)
                        || (url.hasFragment() && !anchors[file].contains(url.fragment())))
                        problems << files[i] + ": broken link " + match.captured(1);
                }
            }
        }
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void opensWhatWasAskedFor() {
        QTemporaryDir dir;
        writeManual(dir.path());
        Backend backend(dir.path());
        QVERIFY(backend.error().isEmpty());
        // A chapter whose file is missing isn't offered.
        QCOMPARE(backend.chapters().size(), 3);
        QSignalSpy arrived(&backend, &Backend::arrived), outside(&backend, &Backend::outside);
        for (const char *name : {"keys", "02-keys.md#tail", "Keys & Mice"}) {
            backend.show(0);
            backend.open(name);
            QCOMPARE(backend.current(), 1);
        }
        QCOMPARE(arrived[3][0].toString(), QString("tail"));
        QVERIFY(backend.query().isEmpty());

        backend.show(0);
        backend.follow("https://example.org/");
        backend.follow("../LICENSE");
        QCOMPARE(outside[0][0].toUrl(), QUrl("https://example.org/"));
        QCOMPARE(outside[1][0].toUrl(), QUrl("https://github.com/reynard-linux/reynard/blob/main/reynard/LICENSE"));
        QCOMPARE(backend.current(), 0);

        backend.open("zebra key");
        QCOMPARE(backend.results().size(), 2);
        const QVariantMap best = backend.results()[0].toMap();
        QCOMPARE(best.value("anchor").toString(), QString("tail"));
        QVERIFY(best.value("snippet").toString().startsWith("The <mark>zebra</mark> <mark>key</mark>. "));
        backend.open("keys");
        QVERIFY(backend.query().isEmpty());
        backend.setQuery("(");
        QVERIFY(backend.results().isEmpty());

        QVERIFY(Backend(dir.path() + "/nowhere").error().contains("nowhere"));
    }

    // A picture taken in one theme comes out in another, light from dark too.
    void picturesFollowTheTheme() {
        QTemporaryDir current, manual;
        QVERIFY(QDir(current.path()).mkpath("theme") && QDir(manual.path()).mkpath("images"));
        const QByteArray taken = "background = \"#101020\"\nforeground = \"#c0c0e0\"\nred = \"#f04040\"\n"
                                 "green = \"#40f040\"\nblue = \"#4040f0\"\nyellow = \"#f0f040\"\n";
        write(manual.path() + "/images/palette.toml", "own_colors = [\n  \"own.png\",\n]\n" + taken);
        write(current.path() + "/theme/colors.toml",
              "background = \"#f0f0e0\"\nforeground = \"#202010\"\nred = \"#a00000\"\ngreen = \"#00a000\"\n"
              "blue = \"#0000a0\"\nyellow = \"#a0a000\"\n");
        QImage picture(3, 1, QImage::Format_ARGB32);
        picture.setPixelColor(0, 0, "#101020");
        picture.setPixelColor(1, 0, "#686880"); // the edge of a letter, half way
        picture.setPixelColor(2, 0, "#c0c0e0");
        QVERIFY(picture.save(manual.path() + "/images/a.png") && picture.save(manual.path() + "/images/own.png"));

        Theme theme(current.path());
        Pictures pictures(&theme, manual.path());
        auto shown = [&](const char *name) { return pictures.requestImage(QString("1/images/%1").arg(name), nullptr, {}); };
        const QImage light = shown("a.png");
        auto near = [](QColor a, QColor b) {
            return qAbs(a.red() - b.red()) + qAbs(a.green() - b.green()) + qAbs(a.blue() - b.blue()) < 40;
        };
        QVERIFY2(near(light.pixelColor(0, 0), "#f0f0e0"), qPrintable(light.pixelColor(0, 0).name()));
        QVERIFY2(near(light.pixelColor(2, 0), "#202010"), qPrintable(light.pixelColor(2, 0).name()));
        const int edge = light.pixelColor(1, 0).lightness();
        QVERIFY2(edge > 80 && edge < 190, qPrintable(light.pixelColor(1, 0).name()));
        QCOMPARE(shown("own.png").pixelColor(0, 0), QColor("#101020"));

        // The theme they were taken in shows them untouched, once it is chosen.
        const QString before = pictures.base();
        write(current.path() + "/theme/colors.toml", taken);
        QTRY_VERIFY(pictures.base() != before);
        QCOMPARE(shown("a.png").pixelColor(1, 0), QColor("#686880"));
    }

    void themeFallsBack() {
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#FFD60A"));
        QCOMPARE(theme.accentForeground(), QColor("black"));
        QVERIFY(!theme.light());
        QCOMPARE(theme.radius(), 0);
    }

    void themeReadsThePalette() {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml", "mode = \"light\"\n"
                                                         "theme_type = \"dark\"\n"
                                                         "accent = \"#112233\"\n"
                                                         "bg = #fafafa # paper\n"
                                                         "foreground = '#202020'\n"
                                                         "color1 = \"#aa0000\"\n"));

        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#112233"));
        QCOMPARE(theme.accentForeground(), QColor("white"));
        QCOMPARE(theme.background(), QColor("#fafafa"));
        QCOMPARE(theme.foreground(), QColor("#202020"));
        QCOMPARE(theme.colors().value("red").value<QColor>(), QColor("#aa0000"));
        QVERIFY(theme.light());
    }

    void themeAsksHyprlandAgainOnlyWhenItReloads() {
        // The fake Hyprland lives outside the theme directory, whose changes
        // the Theme also follows.
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));

        // Once on start, and once more when the event socket connects.
        Theme theme(dir.path(), nullptr, command, events.fullServerName());
        QTRY_VERIFY(events.hasPendingConnections());
        QLocalSocket *hyprland = events.nextPendingConnection();
        QTRY_COMPARE(lines(hypr.filePath("calls")), 2);
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":10}"));
        QTest::qWait(300);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        // Events arrive in pieces; only a whole configreloaded line counts.
        hyprland->write("activewindow>>kitty,~\nconfigrel");
        hyprland->flush();
        QTest::qWait(100);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        hyprland->write("oaded>>\n");
        QTRY_COMPARE(theme.radius(), 10);
        QCOMPARE(lines(hypr.filePath("calls")), 3);
        QVERIFY(!theme.reduceMotion());
        QVERIFY(write(hypr.filePath("response.json"), "{\"option\": \"decoration:rounding\", \"int\": 6}\n\n\n"
                                                      "{\"option\": \"animations:enabled\", \"bool\": false}"));
        hyprland->write("configreloaded>>\n");
        QTRY_VERIFY(theme.reduceMotion());
        QCOMPARE(theme.radius(), 6);
    }

    void themeReachesHyprlandOnceItListens() {
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        Theme theme(dir.path(), nullptr, command, hypr.filePath("events.sock"));
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":8}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));
        QTRY_VERIFY_WITH_TIMEOUT(events.hasPendingConnections(), 5000);
        QTRY_COMPARE(theme.radius(), 8);
    }

    void translatorShowsEnglishPluralForms() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/en.json", R"({"%n clips": {"one": "%n clip", "other": "%n clips"}})"));
        Translator translator(dir.path() + "/en.json");
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 1), QString("%n clip"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 2), QString("%n clips"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 0), QString("%n clips"));
        QVERIFY(translator.translate("Main", "Save").isNull());
    }

    void englishCatalogListsEveryString() {
        // Every counted text the sources translate has its English forms in
        // en.json, and nothing else is there.
        const QString sources = QFileInfo(QFINDTESTDATA("../src/Main.qml")).absolutePath();
        QStringList problems;
        const QMap<QString, bool> used = translatables(sources, &problems);
        const QJsonObject english = readCatalog(sources + "/i18n/en.json");
        for (auto it = used.begin(); it != used.end(); ++it) {
            const QJsonObject forms = english.value(it.key()).toObject();
            if (it.value() && (forms.keys() != QStringList{"one", "other"} || forms.value("other").toString() != it.key()))
                problems << "counted, so needs its one and other forms in en.json: " + it.key();
        }
        for (const QString &key : english.keys())
            if (!used.value(key))
                problems << "in en.json but no source counts it: " + key;
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void windowLoadsAndAnswersTheKeyboard() {
        // A temp theme and manual, so the test never depends on the desktop's.
        QTemporaryDir dir, manual;
        writeManual(manual.path());
        Translator translator;
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend(manual.path());

        QQmlApplicationEngine engine;
        QStringList warnings;
        connect(&engine, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        auto *pictures = new Pictures(&theme, manual.path());
        engine.addImageProvider("manual", pictures);
        engine.rootContext()->setContextProperty("pictures", pictures);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        new SideButtons(window);
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));
        auto *page = item(window->contentItem(), "page");
        auto *field = item(window->contentItem(), "search");
        auto position = [&] { return page->property("contentY").toDouble(); };

        // Search, take the best match, and land on its heading.
        QTest::keyClick(window, '/');
        QTRY_VERIFY(field->hasActiveFocus());
        for (const char key : {'z', 'e', 'b', 'r', 'a', ' ', 'k'})
            QTest::keyClick(window, key);
        QCOMPARE(backend.results().size(), 2);
        QTest::keyClick(window, Qt::Key_Return);
        QCOMPARE(backend.current(), 1);
        const double tail = position();
        QVERIFY(tail > 500);
        // The words searched for are marked there, and nothing in a tag is.
        auto *blocks = window->findChild<QQuickItem *>("blocks");
        QVERIFY(blocks);
        QString text;
        for (int i = 0; i < blocks->property("count").toInt(); ++i) {
            QQuickItem *block = nullptr;
            QMetaObject::invokeMethod(blocks, "itemAt", Q_RETURN_ARG(QQuickItem *, block), Q_ARG(int, i));
            if (auto *words = item(block, "words"); words && words->property("text").toString().contains("zebra"))
                text = words->property("text").toString();
        }
        QVERIFY2(text.contains("color:#ffd60a;\">zebra</span>"), qPrintable(text));

        // A wheel notch glides one step, a touchpad moves with the fingers
        // and coasts on when they lift.
        const QPointF middle = page->mapToScene({page->width() / 2, 200});
        QTest::wheelEvent(window, middle, {0, 120});
        QTRY_COMPARE(position(), tail - 120);
        QTest::wheelEvent(window, middle, {0, 20}, {0, 20}, Qt::NoModifier, Qt::ScrollBegin);
        QCOMPARE(position(), tail - 170);
        QTest::qWait(10);
        QTest::wheelEvent(window, middle, {0, 20}, {0, 20}, Qt::NoModifier, Qt::ScrollUpdate);
        QTest::wheelEvent(window, middle, {0, 1}, {0, 1}, Qt::NoModifier, Qt::ScrollEnd);
        QTRY_VERIFY(position() < tail - 300);
        QTRY_VERIFY(!page->property("moving").toBool());

        // Laid out again at another size, the same words stay at the top.
        const double before = position() / page->property("contentHeight").toDouble();
        for (int i = 0; i < 5; ++i)
            QTest::keyClick(window, Qt::Key_Equal, Qt::ControlModifier);
        QTRY_VERIFY(page->property("contentHeight").toDouble() > 2500);
        QTRY_VERIFY(qAbs(position() / page->property("contentHeight").toDouble() - before) < 0.02);
        QTest::keyClick(window, Qt::Key_0, Qt::ControlModifier);

        // Letters are shortcuts again, also after clicking into the text.
        QTest::mouseClick(window, Qt::LeftButton, {}, page->mapToScene({page->width() / 2, 200}).toPoint());
        const double clicked = position();
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_VERIFY(position() > clicked);
        QTest::keyClick(window, Qt::Key_Home);
        QTRY_COMPARE(position(), 0.);
        QTest::keyClick(window, Qt::Key_Space);
        QTRY_VERIFY(position() > 300);
        QTRY_VERIFY(!item(window->contentItem(), "words")->property("text").toString().isEmpty());

        // Back returns to the place, not only the chapter.
        QTest::qWait(250);
        const double place = position();
        QTest::keyClick(window, Qt::Key_N);
        QCOMPARE(backend.current(), 2);
        QCOMPARE(position(), 0.);
        QTest::keyClick(window, Qt::Key_Backspace);
        QCOMPARE(backend.current(), 1);
        QCOMPARE(position(), place);
        QTest::mouseClick(window, Qt::ForwardButton, {}, middle.toPoint());
        QCOMPARE(backend.current(), 2);
        // The footer turns the page without scrolling to the end of it.
        auto *previous = item(window->contentItem(), "previous");
        QTest::mouseClick(window, Qt::LeftButton, {}, previous->mapToScene({20, 10}).toPoint());
        QCOMPARE(backend.current(), 1);
        QCOMPARE(position(), 0.);

        // A theme switch recolors the open page.
        QTest::keyClick(window, Qt::Key_Escape);
        backend.show(0);
        auto *words = item(window->contentItem(), "words");
        QVERIFY(words->property("text").toString().contains("#ffd60a", Qt::CaseInsensitive));
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml", "accent = \"#112233\"\nbackground = \"#fafafa\"\n"));
        QTRY_VERIFY(words->property("text").toString().contains("#112233"));
        QCOMPARE(window->color(), QColor("#fafafa"));

        // The open chapter's parts slide open, and the last one's shut.
        backend.show(1);
        QList<QQuickItem *> parts;
        for (auto *entry : item(window->contentItem(), "chapters")->property("contentItem").value<QQuickItem *>()->childItems().first()->childItems())
            if (auto *found = item(entry, "parts"))
                parts << found;
        QCOMPARE(parts.size(), 3);
        QVERIFY(parts[1]->height() < 10);
        QTRY_VERIFY(parts[1]->height() > 20);
        backend.show(2);
        QVERIFY(parts[1]->height() > 0);
        QTRY_COMPARE(parts[1]->height(), 0.);
        // Both footer buttons are the same size.
        QCOMPARE(previous->width(), item(window->contentItem(), "next")->width());

        // B hides the chapters, and a narrow window hides them by itself, with
        // the page still at the heading it was at.
        backend.show(1, "tail");
        auto fromTop = [&] {
            for (int i = 0; i < blocks->property("count").toInt(); ++i) {
                QQuickItem *block = nullptr;
                QMetaObject::invokeMethod(blocks, "itemAt", Q_RETURN_ARG(QQuickItem *, block), Q_ARG(int, i));
                if (block->property("anchor") == "tail")
                    return page->mapFromItem(block, {0, 0}).y();
            }
            return 9999.;
        };
        QVERIFY(qAbs(fromTop()) < 60);
        auto *side = item(window->contentItem(), "side");
        QVERIFY(side->isVisible());
        QTest::keyClick(window, Qt::Key_B);
        QTRY_VERIFY(!side->isVisible());
        QTest::keyClick(window, Qt::Key_B);
        window->resize(420, 700);
        QTRY_VERIFY(!side->isVisible());
        QTest::qWait(100);
        QVERIFY2(qAbs(fromTop()) < 60, qPrintable(QString::number(fromTop())));

        auto *help = window->findChild<QObject *>("help");
        QTest::keyClick(window, '?');
        QTRY_VERIFY(help->property("opened").toBool());
        // A Material popup animates out: `opened` drops at once, `visible` after.
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!help->property("visible").toBool());

        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        QCoreApplication::removeTranslator(&translator);
    }

    void textFollowsTheDesktopsSize() {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/shell.toml", "[bar]\nbase-size = 3\n[font]\nbase-size = 15 # px\n"));
        Theme theme(dir.path());
        QCOMPARE(theme.textSize(), 15);
        QVERIFY(write(dir.path() + "/user-shell.toml", "[font]\nbase-size = 18\n"));
        QTRY_COMPARE(theme.textSize(), 18);
    }
};

QTEST_MAIN(TrailTests)
#include "trail_tests.moc"
