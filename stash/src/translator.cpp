#include "translator.h"

#include <QFile>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <cstring>

namespace {

// Strings Qt translates with tr() of its own, which reach this translator
// because it ignores the context. Marked here so that they're in the
// catalog, with where they show.
[[maybe_unused]] const char *const qtStrings[] = {
    // The text fields' right-click menu (PlainField, from Qt Quick
    // Controls); its Cut, Copy, Paste and Delete are the file menu's.
    QT_TR_NOOP("Undo"), QT_TR_NOOP("Redo"), QT_TR_NOOP("Select All"),
    // Qt PDF's errors, in lowercase after "Couldn't open this PDF: %1".
    QT_TR_NOOP("file not found"), QT_TR_NOOP("invalid file format"), QT_TR_NOOP("incorrect password"),
    QT_TR_NOOP("unsupported security scheme"), QT_TR_NOOP("data not yet available"), QT_TR_NOOP("unknown error"),
    // Qt Multimedia's player errors (its FFmpeg backend), after "Couldn't
    // play this file: %1".
    QT_TR_NOOP("Could not open file"), QT_TR_NOOP("Could not find stream information for media file"),
};

// Only an explicit date/time override changes how dates are written. Qt
// accepts POSIX locale names with codesets/modifiers. Unknown names resolve
// to C; ignore those, but honor an explicitly requested C/POSIX.
QLocale dateLocale(const QLocale &fallback) {
    QString name = qEnvironmentVariable("LC_ALL");
    if (name.isEmpty())
        name = qEnvironmentVariable("LC_TIME");
    if (name.isEmpty())
        return fallback;
    const QString base = name.section('.', 0, 0).section('@', 0, 0);
    if (base == "C" || base == "POSIX")
        return QLocale::c();
    const QLocale locale(name);
    return locale.language() == QLocale::C ? fallback : locale;
}

} // namespace

Translator::Translator(const QString &catalogDirectory, QObject *parent) : QTranslator(parent) {
    const auto strings = catalog(catalogDirectory);
    m_strings.reserve(strings.size());
    for (auto it = strings.cbegin(); it != strings.cend(); ++it)
        m_strings.insert(it.key().toUtf8(), it.value());

    QLocale locale(QLocale::English, QLocale::UnitedStates);
    const QLocale dates = ::dateLocale(locale);
    // name() drops nondefault scripts (sr_Latn_RS becomes sr_RS). Keep the
    // script when QML reparses it, and preserve the explicit C locale.
    m_dateLocale = dates.language() == QLocale::C ? QString("C") : dates.bcp47Name();
    // Numbers aren't grouped, as in Anarchy.
    locale.setNumberOptions(QLocale::OmitGroupSeparator);
    QLocale::setDefault(locale);
}

// ~QTranslator unregisters only after the catalog is gone, while a worker
// thread may still be translating through the application.
Translator::~Translator() {
    if (QCoreApplication::instance())
        QCoreApplication::removeTranslator(this);
}

QString Translator::translate(const char *, const char *sourceText, const char *, int n) const {
    if (!sourceText)
        return {};
    // A null string tells Qt there is nothing to replace, so it shows the source.
    const auto it = m_strings.constFind(QByteArray::fromRawData(sourceText, qsizetype(std::strlen(sourceText))));
    if (it == m_strings.cend() || !it.value().isObject())
        return {};
    const QJsonObject forms = it.value().toObject();
    const QString form = forms.value(n == 1 ? "one" : "other").toString();
    return form.isEmpty() ? forms.value("other").toString() : form;
}

QHash<QString, QJsonValue> Translator::catalog(const QString &directory) {
    QHash<QString, QJsonValue> strings;
    QFile catalog(directory + "/en.json");
    if (!catalog.open(QIODevice::ReadOnly))
        return strings;
    const QJsonObject object = QJsonDocument::fromJson(catalog.readAll()).object();
    for (auto it = object.begin(); it != object.end(); ++it)
        if ((it.value().isString() && !it.value().toString().isEmpty()) || it.value().isObject())
            strings.insert(it.key(), it.value());
    return strings;
}
