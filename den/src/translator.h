#pragma once

#include <QHash>
#include <QJsonValue>
#include <QTranslator>

// Settings speaks English, and QML keeps plain qsTr("Save") and C++ keeps
// tr("Save"). This supplies what the source text alone can't say: the
// English plural forms of a counted string, qsTr("%n clips", "", count),
// kept in i18n/en.json as {"one": "%n clip", "other": "%n clips"}.
class Translator : public QTranslator {
    Q_OBJECT

public:
    explicit Translator(const QString &catalog = ":/i18n/en.json", QObject *parent = nullptr);

    bool isEmpty() const override { return m_strings.isEmpty(); }
    QString translate(const char *context, const char *sourceText, const char *disambiguation = nullptr,
                      int n = -1) const override;

private:
    QHash<QString, QJsonValue> m_strings;
};
