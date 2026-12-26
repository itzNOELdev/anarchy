#include "translator.h"

#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>

Translator::Translator(const QString &catalog, QObject *parent) : QTranslator(parent) {
    QFile file(catalog);
    if (!file.open(QIODevice::ReadOnly))
        return;
    const QJsonObject object = QJsonDocument::fromJson(file.readAll()).object();
    for (auto it = object.begin(); it != object.end(); ++it)
        if (it.value().isObject())
            m_strings.insert(it.key(), it.value());
}

QString Translator::translate(const char *, const char *sourceText, const char *, int n) const {
    const QJsonValue value = m_strings.value(QString::fromUtf8(sourceText));
    // A null string tells Qt there is nothing to replace, so it shows the source.
    if (!value.isObject())
        return {};
    const QJsonObject forms = value.toObject();
    const QString form = forms.value(n == 1 ? "one" : "other").toString();
    return form.isEmpty() ? forms.value("other").toString() : form;
}
