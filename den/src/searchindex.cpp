#include "searchindex.h"

#include <QDir>
#include <QFile>
#include <QRegularExpression>
#include <QSet>
#include <QStringList>
#include <QVector>
#include <algorithm>

namespace {

QString readAll(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()) : QString();
}

// The text of a QML string literal, with its escapes read.
QString unescape(const QString &literal) {
    static const QRegularExpression escape(R"(\\(?:u\{([0-9A-Fa-f]+)\}|u([0-9A-Fa-f]{4})|(.)))");
    QString out;
    int at = 0;
    for (auto it = escape.globalMatch(literal); it.hasNext();) {
        const auto m = it.next();
        out += literal.mid(at, m.capturedStart() - at);
        at = m.capturedEnd();
        const QString hex = m.captured(1) + m.captured(2);
        if (!hex.isEmpty()) {
            const char32_t code = hex.toUInt(nullptr, 16);
            out += QString::fromUcs4(&code, 1);
        } else {
            out += m.captured(3) == "n" ? QString("\n") : m.captured(3);
        }
    }
    return out + literal.mid(at);
}

// "caps.battery ? a : b" as the side this computer gets.
QString forCaps(const QString &expression, const QVariantMap &caps) {
    static const QRegularExpression choice(R"(^\s*(?:win\.)?caps\.(\w+)\s*\?\s*(.+?)\s+:\s+(.+)$)",
                                           QRegularExpression::DotMatchesEverythingOption);
    const auto m = choice.match(expression);
    return !m.hasMatch() ? expression : caps.value(m.captured(1)).toBool() ? m.captured(2) : m.captured(3);
}

// The words an expression shows: its last string, which is what a row says at
// rest ("page.checking ? "Checking…" : "Check for updates""). Nothing for one
// that is filled in as the page runs.
QString textOf(const QString &expression, const QVariantMap &caps) {
    static const QRegularExpression literal(R"re("((?:[^"\\]|\\.)*)")re");
    static const QRegularExpression plain(R"re(^\s*(?:qsTr\(\s*)?"(?:[^"\\]|\\.)*"\s*\)?\s*$)re");
    const QString e = forCaps(expression, caps);
    if (!e.contains("qsTr(") && !plain.match(e).hasMatch())
        return {};
    QString last;
    int fixed = 0;
    for (auto it = literal.globalMatch(e); it.hasNext();) {
        const QString text = unescape(it.next().captured(1));
        if (text.isEmpty())
            continue;
        last = text;
        fixed += !text.endsWith(QChar(0x2026));
    }
    // Several to choose from is a state ("Connected", "Disconnected").
    if (fixed > 1)
        return {};
    return last.contains('%') || last.endsWith(QChar(0x2026)) ? QString() : last;
}

// Whether a `visible:` or `show:` rules something out on this computer.
bool ruledOut(const QString &expression, const QVariantMap &caps) {
    static const QRegularExpression needs(R"(^\s*(?:win\.)?caps\.(\w+)\s*===\s*true\s*$)");
    const auto m = needs.match(expression);
    return m.hasMatch() && !caps.value(m.captured(1)).toBool();
}

struct Object {
    QString type;
    QMap<QString, QString> properties;
    QVector<Object> children;
};

// As much of QML as finding rows takes: which object is inside which, and the
// properties each writes out. JavaScript objects ({ label: … }) come out as
// objects without a type, for the rows a Repeater makes from a list.
class Reader {
public:
    explicit Reader(const QString &text) : m_text(text) {}
    Object read() {
        Object root;
        body(root);
        return root;
    }

private:
    static bool word(QChar c) { return c.isLetterOrNumber() || c == '_' || c == '.'; }

    // Past a string or a comment starting here; false when neither does.
    bool skipQuiet() {
        const QChar c = m_text[m_at];
        if (c == '"' || c == '\'' || c == '`') {
            for (++m_at; m_at < m_text.size() && m_text[m_at] != c; ++m_at)
                if (m_text[m_at] == '\\')
                    ++m_at;
            ++m_at;
            return true;
        }
        if (c == '/' && m_text.mid(m_at, 2) == "//") {
            const int end = m_text.indexOf('\n', m_at);
            m_at = end < 0 ? m_text.size() : end;
            return true;
        }
        if (c == '/' && m_text.mid(m_at, 2) == "/*") {
            const int end = m_text.indexOf("*/", m_at);
            m_at = end < 0 ? m_text.size() : end + 2;
            return true;
        }
        return false;
    }

    void body(Object &object) {
        QString name, before;
        while (m_at < m_text.size()) {
            const QChar c = m_text[m_at];
            if (c == '}') { ++m_at; return; }
            if (c == '{') {
                ++m_at;
                Object child;
                child.type = !name.isEmpty() && name[0].isUpper() ? name : QString();
                // "component SetupRow: SettingRow {" describes a row, it isn't one.
                if (before == "component:")
                    child.type = "Component";
                body(child);
                object.children << child;
                name.clear();
                before.clear();
            } else if (word(c)) {
                const int from = m_at;
                while (m_at < m_text.size() && word(m_text[m_at])) ++m_at;
                before = before == "component" ? "component:" : name;
                name = m_text.mid(from, m_at - from);
            } else if (c == ':' && before != "component:" && !name.isEmpty()) {
                ++m_at;
                const int from = m_at;
                value(object);
                object.properties.insert(name, m_text.mid(from, m_at - from));
                name.clear();
                before.clear();
            } else if (!skipQuiet()) {
                ++m_at;
            }
        }
    }

    // An expression, to the end of its statement; the objects inside it are
    // read as children.
    void value(Object &object) {
        int depth = 0;
        QChar last;
        while (m_at < m_text.size()) {
            const QChar c = m_text[m_at];
            if (c == '{') {
                ++m_at;
                Object child;
                body(child);
                object.children << child;
                last = '}';
                continue;
            }
            if (depth == 0 && (c == '}' || c == ';' || c == ',')) return;
            if (depth == 0 && c == '\n') {
                // It goes on when either side of the line break says so.
                int next = m_at;
                while (next < m_text.size() && m_text[next].isSpace()) ++next;
                static const QString joins = "?:+&|.=,(";
                if (!joins.contains(last) && (next >= m_text.size() || !joins.contains(m_text[next]))) return;
            }
            if (c == '(' || c == '[') ++depth;
            if (c == ')' || c == ']') { if (--depth < 0) return; }
            if (!c.isSpace()) last = c;
            if (!skipQuiet()) ++m_at;
        }
    }

    const QString m_text;
    int m_at = 0;
};

struct Page {
    QString pane, target, path, icon, iconFont;
};

class Walker {
public:
    Walker(const QString &root, const QVariantMap &caps, const QSet<QString> &pages)
        : m_root(root), m_caps(caps), m_pages(pages) {}

    void walk(const Object &object, const Page &page, const QString &section, QVariantList &out, int depth = 0) {
        for (const Object &child : object.children) {
            // Questions and descriptions of rows aren't on the page.
            if (child.type.endsWith("Dialog") || child.type == "Component" || child.type == "Popup"
                || ruledOut(child.properties.value("visible"), m_caps))
                continue;
            QString inside = section;
            if (child.type.endsWith("Group")) {
                const QString title = textOf(child.properties.value("title"), m_caps);
                if (!title.isEmpty()) {
                    inside = title;
                    add(page, QString(), title, textOf(child.properties.value("footer"), m_caps), "section", child, out);
                }
            } else if (child.type.endsWith("Row") || (child.type.isEmpty() && !child.properties.contains("value"))) {
                const QString label = textOf(child.properties.value("label"), m_caps);
                // A row that only opens a page is that page, listed already.
                if (!label.isEmpty() && !(child.type == "NavRow" && m_pages.contains(label)))
                    add(page, section, label, textOf(child.properties.value(child.type.isEmpty() ? "detail" : "sublabel"), m_caps),
                        "row", child, out);
            }
            walk(child, page, inside, out, depth);
            // A part of a page kept in a file of its own (the DNS row).
            static const QSet<QString> shared{"SettingsPage", "SettingsGroup"};
            const QString own = m_root + "/qml/" + child.type + ".qml";
            if (depth < 3 && !child.type.isEmpty() && !shared.contains(child.type) && QFile::exists(own))
                walk(Reader(readAll(own)).read(), page, inside, out, depth + 1);
        }
    }

private:
    void add(const Page &page, const QString &section, const QString &label, const QString &detail,
             const QString &kind, const Object &object, QVariantList &out) {
        const QString target = page.target + "#" + label;
        // Two sections may each have a row of the same name.
        if (m_seen.contains(target + "\n" + section))
            return;
        m_seen << target + "\n" + section;
        const QString glyph = textOf(object.properties.value("glyph"), m_caps);
        out << QVariantMap{{"label", label}, {"detail", detail}, {"kind", kind}, {"target", target}, {"pane", page.pane},
                           {"path", section.isEmpty() ? page.path : page.path + " › " + section},
                           {"icon", glyph.isEmpty() ? page.icon : glyph},
                           {"iconFont", glyph.isEmpty() ? page.iconFont : textOf(object.properties.value("glyphFamily"), m_caps)},
                           {"terms", textOf(object.properties.value("keywords"), m_caps)}};
    }

    const QString m_root;
    const QVariantMap m_caps;
    const QSet<QString> m_pages;
    QSet<QString> m_seen;
};

// The lists of panes and pages in Main.qml: the plain objects that name one.
void collect(const Object &object, const QString &key, QVector<Object> &out) {
    for (const Object &child : object.children) {
        if (child.type.isEmpty() && child.properties.contains(key) && child.properties.contains("keywords"))
            out << child;
        collect(child, key, out);
    }
}

// How well one word matches an entry: 0 for its label's whole word, up to 5 for
// its description, 7 for only the page it's on, -1 for not at all.
int matchWord(const QString &word, const QString &label, const QString &terms, const QString &detail, const QString &path) {
    const auto starts = [&word](const QString &text) { return (" " + text).contains(" " + word); };
    if ((" " + label + " ").contains(" " + word + " ")) return 0;
    if (starts(label)) return 1;
    if ((" " + terms + " ").contains(" " + word + " ")) return 2;
    // "wifi" and "capslock", for Wi-Fi and Caps Lock.
    if (word.size() > 3 && QString(label).remove(' ').startsWith(word)) return 2;
    if (word.size() > 2 && label.contains(word)) return 3;
    if (starts(terms)) return 4;
    if (starts(detail)) return 5;
    if (starts(path)) return 7;
    return -1;
}

// Lowercase words with single spaces between them.
QString folded(const QString &text) {
    static const QRegularExpression gaps(R"([^\p{L}\p{N}%+.]+)");
    return text.toLower().replace(gaps, " ").trimmed();
}

// One letter wrong, missing, extra, or swapped with the next.
bool nearly(const QString &a, const QString &b) {
    if (a.size() < 4 || std::abs(a.size() - b.size()) > 1)
        return false;
    int i = 0;
    while (i < a.size() && i < b.size() && a[i] == b[i]) ++i;
    if (a.size() == b.size())
        return a.mid(i + 1) == b.mid(i + 1)
            || (i + 1 < a.size() && a[i] == b[i + 1] && a[i + 1] == b[i] && a.mid(i + 2) == b.mid(i + 2));
    return a.size() > b.size() ? a.mid(i + 1) == b.mid(i) : a.mid(i) == b.mid(i + 1);
}

} // namespace

QVariantList searchEntries(const QString &root, const QVariantMap &caps) {
    const Object main = Reader(readAll(root + "/Main.qml")).read();
    QVector<Object> panes, pages;
    collect(main, "id", panes);
    collect(main, "pane", pages);

    QVariantList out;
    QVector<QPair<QString, Page>> files;
    QMap<QString, QString> titles;
    QSet<QString> names;
    const auto text = [&caps](const Object &o, const char *key) { return textOf(o.properties.value(key), caps); };
    const auto entry = [&](const Object &o, const Page &page, const QString &title, const QString &path, const QString &kind) {
        names << title;
        out << QVariantMap{{"label", title}, {"detail", QString()}, {"kind", kind}, {"target", page.target}, {"pane", page.pane},
                           {"path", path}, {"icon", page.icon}, {"iconFont", page.iconFont}, {"terms", text(o, "keywords")}};
    };
    for (const Object &o : panes) {
        const QString id = text(o, "id"), title = text(o, "title");
        if (id.isEmpty() || title.isEmpty() || ruledOut(o.properties.value("show"), caps))
            continue;
        const Page page{id, id, title, text(o, "glyph"), text(o, "glyphFamily")};
        titles.insert(id, title);
        entry(o, page, title, QString(), "pane");
        files.append({"Pane" + id.left(1).toUpper() + id.mid(1), page});
    }
    for (const Object &o : pages) {
        const QString pane = text(o, "pane"), file = text(o, "page"), title = text(o, "title");
        if (!titles.contains(pane) || file.isEmpty())
            continue;
        // As pageSlug() in Main.qml names it.
        QString slug = file.toLower();
        if (slug.startsWith(pane) && slug.size() > pane.size())
            slug = slug.mid(pane.size());
        const Page page{pane, pane + "/" + slug, titles.value(pane) + " › " + title, text(o, "glyph"), text(o, "glyphFamily")};
        entry(o, page, title, titles.value(pane), "page");
        files.append({file, page});
    }
    Walker walker(root, caps, names);
    for (const auto &[file, page] : files)
        walker.walk(Reader(readAll(root + "/qml/" + file + ".qml")).read(), page, QString(), out);
    return out;
}

QVariantList searchFor(const QVariantList &entries, const QString &query, int limit) {
    const QStringList words = folded(query).split(' ', Qt::SkipEmptyParts);
    if (words.isEmpty())
        return {};
    struct Hit { int score; int order; };
    QVector<Hit> hits;
    for (const bool loose : {false, true}) {
        for (int i = 0; i < entries.size(); ++i) {
            const QVariantMap e = entries[i].toMap();
            const QString label = folded(e.value("label").toString()), terms = folded(e.value("terms").toString()),
                          detail = folded(e.value("detail").toString()), path = folded(e.value("path").toString());
            int score = 0;
            bool own = false, all = true;
            for (const QString &word : words) {
                int m = matchWord(word, label, terms, detail, path);
                // "fonts" finds Font.
                if (m < 0 && word.size() > 3 && word.endsWith('s'))
                    m = matchWord(word.chopped(1), label, terms, detail, path);
                if (m < 0 && loose)
                    for (const auto &[text, rank] : {qMakePair(label, 5), qMakePair(terms, 6)})
                        for (const QString &known : text.split(' '))
                            if (m < 0 && nearly(word, known)) m = rank;
                if (m < 0) { all = false; break; }
                own = own || m < 7;
                score += m * 10;
            }
            if (!all || !own)
                continue;
            const QString whole = words.join(' '), kind = e.value("kind").toString();
            if (label == whole) score -= 30;
            else if (label.startsWith(whole)) score -= 15;
            // Of two that match alike, the place comes before what's in it, and
            // the shorter name before the longer.
            score = score * 100 + (kind == "pane" ? 0 : kind == "page" ? 10 : kind == "row" ? 30 : 40) + std::min(int(label.size()), 50);
            hits << Hit{score, i};
        }
        // A misspelled word is worth guessing at only when nothing else fits.
        if (!hits.isEmpty())
            break;
    }
    std::stable_sort(hits.begin(), hits.end(), [](const Hit &a, const Hit &b) { return a.score < b.score; });
    QVariantList out;
    for (const Hit &hit : hits.mid(0, limit))
        out << entries[hit.order];
    return out;
}
