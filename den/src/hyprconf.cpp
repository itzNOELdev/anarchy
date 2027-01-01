#include "hyprconf.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QHash>
#include <QMap>
#include <QRegularExpression>
#include <cmath>

namespace Hypr {

bool validOption(const QString &option) {
    static const QRegularExpression valid("^[a-z][a-z0-9_-]*(:[a-z][a-z0-9_-]*)+$");
    return valid.match(option).hasMatch();
}

bool validMonitorName(const QString &name) {
    // The same rule Reynard's own monitor toggles use before writing Lua.
    static const QRegularExpression valid("^[A-Za-z0-9._-]+$");
    return valid.match(name).hasMatch();
}

bool validMonitorKey(const QString &key) {
    if (validMonitorName(key))
        return true;
    if (!key.startsWith("desc:"))
        return false;
    const QString description = key.mid(5);
    if (description.trimmed().isEmpty() || description.size() > 160)
        return false;
    for (const QChar c : description)
        if (c.unicode() < 0x20 || c.unicode() == 0x7f)
            return false;
    return true;
}

bool validMode(const QString &mode) {
    static const QRegularExpression valid(R"(^(preferred|highres|highrr|\d{2,5}x\d{2,5}(@\d{1,3}(\.\d{1,3})?)?)$)");
    return valid.match(mode).hasMatch();
}

bool validPosition(const QString &position) {
    static const QRegularExpression valid(R"(^(auto|-?\d{1,6}x-?\d{1,6})$)");
    return valid.match(position).hasMatch();
}

bool validKeys(const QString &keys) {
    static const QRegularExpression valid(R"(^((SUPER|SHIFT|CTRL|ALT) \+ ){0,4}([A-Za-z0-9_]{1,24}|code:\d{1,3}|mouse:\d{3})$)");
    return valid.match(keys).hasMatch();
}

bool validWorkspace(const QString &workspace) {
    static const QRegularExpression valid(R"(^(\d{1,2}|special:[A-Za-z0-9_-]{1,24})$)");
    return valid.match(workspace).hasMatch();
}

QString luaString(const QString &value) {
    QString out = "\"";
    for (const QChar c : value) {
        switch (c.unicode()) {
        case '\\': out += "\\\\"; break;
        case '"': out += "\\\""; break;
        case '\n': out += "\\n"; break;
        case '\r': out += "\\r"; break;
        case '\t': out += "\\t"; break;
        default:
            if (c.unicode() < 0x20 || c.unicode() == 0x7f)
                out += QStringLiteral("\\%1").arg(int(c.unicode()), 3, 10, QChar(u'0'));
            else
                out += c;
        }
    }
    return out + "\"";
}

QVariant parseOption(const QByteArray &json) {
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    if (o.contains("bool"))
        return o.value("bool").toBool();
    if (o.contains("int"))
        return o.value("int").toInt();
    if (o.contains("float"))
        return o.value("float").toDouble();
    if (o.contains("css")) {
        const QString css = o.value("css").toString().trimmed();
        if (css.contains(' '))
            return css.section(' ', 0, 0).toInt();
        if (!css.isEmpty() && css.size() % 4 == 0) {
            const int n = css.size() / 4;
            const QString first = css.left(n);
            if (css == first.repeated(4))
                return first.toInt();
        }
        return css.toInt();
    }
    if (o.contains("str")) {
        const QString s = o.value("str").toString();
        return s == "[[EMPTY]]" ? QString() : s;
    }
    return {};
}

static QStringList kbTokens(const QString &options) {
    QStringList tokens;
    for (const QString &t : options.split(',', Qt::SkipEmptyParts))
        if (!t.trimmed().isEmpty())
            tokens << t.trimmed();
    return tokens;
}

static bool hasPrefix(const QString &token, const QStringList &prefixes) {
    for (const QString &p : prefixes)
        if (token.startsWith(p))
            return true;
    return false;
}

QString replaceKbOption(const QString &options, const QStringList &prefixes, const QString &token) {
    QStringList out;
    bool placed = false;
    for (const QString &t : kbTokens(options)) {
        if (!hasPrefix(t, prefixes)) {
            out << t;
        } else if (!placed && !token.isEmpty()) {
            // Keep the new choice where the old one was.
            out << token;
            placed = true;
        }
    }
    if (!placed && !token.isEmpty())
        out << token;
    return out.join(',');
}

QString findKbOption(const QString &options, const QStringList &prefixes) {
    for (const QString &t : kbTokens(options))
        if (hasPrefix(t, prefixes))
            return t;
    return {};
}

}
