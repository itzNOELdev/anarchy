#include "test_helpers.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>

// A source file with its comments left out (their examples aren't calls)
// and its strings kept whole, so neither hides the other.
static QString withoutComments(const QString &text, bool cpp)
{
    QString out;
    for (qsizetype i = 0; i < text.size();) {
        const QChar c = text.at(i);
        if (text.mid(i, 2) == "//") {
            const qsizetype end = text.indexOf('\n', i);
            i = end < 0 ? text.size() : end;
        } else if (text.mid(i, 2) == "/*") {
            const qsizetype end = text.indexOf("*/", i + 2);
            i = end < 0 ? text.size() : end + 2;
        } else if (cpp && c == '"' && i > 0 && text.at(i - 1) == 'R') {
            // A raw string (a pattern) holds quotes of its own; it's no
            // translation, so it's left out whole.
            const qsizetype open = text.indexOf('(', i);
            const QString close = ')' + text.mid(i + 1, open - i - 1) + '"';
            out += "\"\"";
            i = text.indexOf(close, open) + close.size();
        } else if (c == '"' || c == '\'' || c == '`') {
            qsizetype end = i + 1;
            while (end < text.size() && text.at(end) != c)
                end += text.at(end) == '\\' ? 2 : 1;
            out += text.mid(i, end + 1 - i);
            i = end + 1;
        } else {
            out += c;
            ++i;
        }
    }
    return out;
}

// A literal's text as the language reads it.
static QString unescaped(const QString &literal)
{
    QString out;
    for (qsizetype i = 0; i < literal.size(); ++i) {
        QChar c = literal.at(i);
        if (c == '\\' && i + 1 < literal.size()) {
            c = literal.at(++i);
            c = c == 'n' ? QChar('\n') : c == 't' ? QChar('\t') : c;
        }
        out += c;
    }
    return out;
}

// Every text Stash's sources hand to qsTr(), tr() or QT_TR_NOOP(), and
// whether any call also passes it a count (its third argument). C++'s
// adjacent literals are one text. A call whose text isn't a literal can't
// be in a catalog, and is reported in `problems`.
static QMap<QString, bool> translatables(const QString &folder, QStringList *problems)
{
    static const QRegularExpression call(R"(\b(qsTr|tr|QT_TR_NOOP)\s*\()");
    static const QRegularExpression literal(R"(^\s*(["'])((?:\\.|(?!\1).)*)\1)",
                                            QRegularExpression::DotMatchesEverythingOption);
    QMap<QString, bool> found;
    for (const QFileInfo &info : QDir(folder).entryInfoList({"*.qml", "*.js", "*.cpp", "*.h"}, QDir::Files)) {
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const bool cpp = info.suffix() == "cpp" || info.suffix() == "h";
        const QString code = withoutComments(QString::fromUtf8(file.readAll()), cpp);
        for (auto calls = call.globalMatch(code); calls.hasNext();) {
            const auto match = calls.next();
            qsizetype at = match.capturedEnd();
            QString text;
            bool isLiteral = false;
            for (auto part = literal.match(code.mid(at)); part.hasMatch(); part = literal.match(code.mid(at))) {
                text += unescaped(part.captured(2));
                at += part.capturedEnd();
                isLiteral = true;
                if (!cpp)
                    break;
            }
            if (!isLiteral) {
                *problems << info.fileName() + ": not a literal: " + code.mid(match.capturedStart(), 60);
                continue;
            }
            // The arguments after the text, up to the call's closing parenthesis.
            int depth = 0, commas = 0;
            for (; at < code.size(); ++at) {
                const QChar c = code.at(at);
                if (c == '"' || c == '\'') {
                    for (++at; at < code.size() && code.at(at) != c; at += code.at(at) == '\\' ? 2 : 1) { }
                } else if (c == '(' || c == '[' || c == '{') {
                    ++depth;
                } else if (c == ')' || c == ']' || c == '}') {
                    if (depth-- == 0)
                        break;
                } else if (c == ',' && depth == 0) {
                    ++commas;
                }
            }
            found[text] = found.value(text) || commas >= 2;
        }
    }
    return found;
}

static QJsonObject readCatalog(const QString &path, QStringList *problems)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        *problems << path + ": can't be read";
        return {};
    }
    QJsonParseError error;
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll(), &error);
    if (!document.isObject())
        *problems << path + ": not a JSON object: " + error.errorString();
    return document.object();
}

class I18nTests : public StashTestBase {
    Q_OBJECT

private slots:
    void translatorShowsEnglishPluralForms()
    {
        QTemporaryDir dir;
        write(dir.path() + "/en.json", R"({"%Ln items": {"one": "%Ln item", "other": "%Ln items"}})");
        Translator translator(dir.path());
        QCOMPARE(translator.translate("Main", "%Ln items", nullptr, 1), QString("%Ln item"));
        QCOMPARE(translator.translate("Main", "%Ln items", nullptr, 21), QString("%Ln items"));
        QVERIFY(translator.translate("Main", "Open").isNull());
    }

    void englishCatalogMatchesTheSources()
    {
        // en.json gives every text the sources count (qsTr's third
        // argument) its English one and other forms, so one file isn't
        // "1 items", and holds nothing else.
        QStringList problems;
        const QMap<QString, bool> used = translatables(sourceFolder(), &problems);
        QVERIFY(used.size() > 100);
        QVERIFY(used.value("%Ln items"));
        const QJsonObject english = readCatalog(sourceFolder() + "/i18n/en.json", &problems);
        for (auto it = used.begin(); it != used.end(); ++it) {
            const QJsonValue value = english.value(it.key());
            if (it.value() && (value.toObject().keys() != QStringList{"one", "other"}
                               || value.toObject().value("other").toString() != it.key()))
                problems << "counted, so needs its one and other forms: " + it.key();
        }
        for (const QString &key : english.keys())
            if (!used.value(key))
                problems << "in en.json but no source counts it: " + key;
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void translatorTakesDatesFromAnExplicitTimeLocale()
    {
        QTemporaryDir dir;
        const auto allGuard = envGuard("LC_ALL", QByteArray(""));
        const auto timeGuard = envGuard("LC_TIME", QByteArray(""));
        const auto dates = [&](const char *lcAll, const char *lcTime) {
            qputenv("LC_ALL", lcAll);
            qputenv("LC_TIME", lcTime);
            return Translator(dir.path()).dateLocale();
        };
        // Without either, dates are written the US English way.
        const QString english = QLocale(QLocale::English, QLocale::UnitedStates).bcp47Name();
        QCOMPARE(dates("", ""), english);
        // LC_TIME sets them apart (#72), LC_ALL over that, and a script is kept.
        QCOMPARE(dates("", "pt_PT.UTF-8"), QLocale("pt_PT").bcp47Name());
        QCOMPARE(dates("de_DE.UTF-8", "pt_PT.UTF-8"), QLocale("de_DE").bcp47Name());
        QCOMPARE(QLocale(dates("", "sr_Latn_RS")).script(), QLocale::LatinScript);
        QCOMPARE(dates("", "C.UTF-8"), QString("C"));
        // One Qt doesn't know is no override, and LC_ALL still comes first.
        QCOMPARE(dates("not_a_locale", "pt_PT.UTF-8"), english);
        // Numbers stay English.
        QCOMPARE(QLocale().toString(1.5, 'f', 1), QString("1.5"));
    }

    void translatorLeavesNumbersUngrouped()
    {
        QTemporaryDir dir;
        Translator translator(dir.path());
        QCOMPARE(QLocale().toString(12345), QString("12345"));
    }
};

QTEST_MAIN(I18nTests)
#include "test_i18n.moc"
