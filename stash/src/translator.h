#pragma once

#include <QHash>
#include <QJsonValue>
#include <QTranslator>

// Stash speaks English, and QML keeps plain qsTr("Save") and C++ keeps
// tr("Save"). i18n/en.json gives a counted string, qsTr("%Ln clips", "",
// count), its English forms ({"one": "%Ln clip", "other": "%Ln clips"}).
class Translator : public QTranslator {
    Q_OBJECT
    // The locale dates are written in: an explicit LC_ALL or LC_TIME (a region
    // picked under Setup > Region > Formats), or US English.
    Q_PROPERTY(QString dateLocale READ dateLocale CONSTANT)

public:
    explicit Translator(const QString &catalogDirectory = ":/i18n", QObject *parent = nullptr);
    ~Translator() override;

    QString dateLocale() const { return m_dateLocale; }
    bool isEmpty() const override { return m_strings.isEmpty(); }
    QString translate(const char *context, const char *sourceText, const char *disambiguation = nullptr,
                      int n = -1) const override;

    // The strings of en.json in `directory`. Plugins' catalogs are read the
    // same way.
    static QHash<QString, QJsonValue> catalog(const QString &directory);

private:
    QString m_dateLocale;
    // Read by worker threads too (file names, errors); never changed after
    // construction. Keyed by UTF-8 bytes so translate() needs no QString copy.
    QHash<QByteArray, QJsonValue> m_strings;
};
