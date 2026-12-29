#include "markdown.h"

#include <QHash>
#include <QRegularExpression>
#include <QStringList>
#include <QVariantMap>

namespace Markdown {

namespace {

// Splits a table row on the pipes that aren't escaped.
QStringList cells(const QString &line) {
    QString row = line.trimmed();
    if (row.startsWith('|'))
        row.remove(0, 1);
    if (row.endsWith('|') && !row.endsWith("\\|"))
        row.chop(1);
    QStringList cells;
    QString cell;
    for (qsizetype i = 0; i < row.size(); ++i) {
        if (row[i] == '\\' && i + 1 < row.size() && row[i + 1] == '|') {
            cell += '|';
            ++i;
        } else if (row[i] == '|') {
            cells << cell.trimmed();
            cell.clear();
        } else {
            cell += row[i];
        }
    }
    cells << cell.trimmed();
    return cells;
}

bool isTableRule(const QString &line) {
    static const QRegularExpression rule(R"(^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$)");
    return line.contains('|') && rule.match(line).hasMatch();
}

QVariantMap table(const QStringList &header, const QList<QStringList> &rows) {
    const qsizetype columns = header.size();
    QList<int> longest(columns, 0), word(columns, 0);
    auto row = [&](const QStringList &cells) {
        QStringList html;
        for (qsizetype i = 0; i < columns; ++i) {
            html << inlineHtml(cells.value(i));
            const QString text = plain(html.last());
            longest[i] = qMax(longest[i], int(text.size()));
            for (const QString &part : text.split(' '))
                word[i] = qMax(word[i], int(part.size()));
        }
        return html;
    };
    const QStringList head = row(header);
    QVariantList body;
    for (const QStringList &cells : rows)
        body << QVariant(row(cells));
    return {{"type", "table"},
            {"header", head},
            {"rows", body},
            {"longest", QVariant::fromValue(longest)},
            {"word", QVariant::fromValue(word)}};
}

} // namespace

QString inlineHtml(const QString &text) {
    static const QRegularExpression link(
        R"(\G\[((?:[^\[\]`]|`[^`]*`)*)\]\((?:<([^>]*)>|([^()\s]*(?:\([^()\s]*\)[^()\s]*)*))\))");
    static const QRegularExpression address(R"(\G<(https?://[^>\s]+)>)");
    QString html;
    for (qsizetype i = 0; i < text.size();) {
        const QChar c = text[i];
        if (c == '\\' && i + 1 < text.size() && text[i + 1].isPunct()) {
            html += QString(text[i + 1]).toHtmlEscaped();
            i += 2;
            continue;
        }
        if (c == '`') {
            qsizetype ticks = 1;
            while (i + ticks < text.size() && text[i + ticks] == '`')
                ++ticks;
            const QString fence(ticks, '`');
            const qsizetype end = text.indexOf(fence, i + ticks);
            if (end > 0) {
                QString code = text.mid(i + ticks, end - i - ticks);
                if (ticks > 1)
                    code = code.trimmed();
                html += "<code>" + code.toHtmlEscaped() + "</code>";
                i = end + ticks;
                continue;
            }
        }
        if (c == '!') {
            static const QRegularExpression picture(R"(\G!\[([^\]]*)\]\(([^)\s]+)\))");
            if (const auto match = picture.match(text, i); match.hasMatch()) {
                html += "<img src=\"" + match.captured(2).toHtmlEscaped() + "\">";
                i = match.capturedEnd();
                continue;
            }
        }
        if (c == '[') {
            if (const auto match = link.match(text, i); match.hasMatch()) {
                const QString target = match.captured(2).isEmpty() ? match.captured(3) : match.captured(2);
                html += "<a href=\"" + target.toHtmlEscaped() + "\">" + inlineHtml(match.captured(1)) + "</a>";
                i = match.capturedEnd();
                continue;
            }
        }
        if (c == '<') {
            if (const auto match = address.match(text, i); match.hasMatch()) {
                const QString target = match.captured(1).toHtmlEscaped();
                html += "<a href=\"" + target + "\">" + target + "</a>";
                i = match.capturedEnd();
                continue;
            }
        }
        if (c == '*' || c == '_') {
            const bool strong = i + 1 < text.size() && text[i + 1] == c;
            const QString mark(strong ? 2 : 1, c);
            const qsizetype from = i + mark.size();
            // An underscore inside a word (a file or variable name) is only
            // an underscore, and a mark before a space opens nothing.
            const bool opens = from < text.size() && !text[from].isSpace()
                            && (c == '*' || i == 0 || !text[i - 1].isLetterOrNumber());
            qsizetype end = opens ? text.indexOf(mark, from + 1) : -1;
            while (end > 0
                   && (text[end - 1].isSpace()
                       || (c == '_' && end + mark.size() < text.size() && text[end + mark.size()].isLetterOrNumber())))
                end = text.indexOf(mark, end + 1);
            if (end > 0) {
                const QString tag = strong ? "b" : "i";
                html += "<" + tag + ">" + inlineHtml(text.mid(from, end - from)) + "</" + tag + ">";
                i = end + mark.size();
                continue;
            }
        }
        html += QString(c).toHtmlEscaped();
        ++i;
    }
    return html;
}

QString plain(const QString &html) {
    static const QRegularExpression tag("<[^>]*>");
    QString text = html;
    text.remove(tag);
    return text.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&amp;", "&");
}

QString slug(const QString &heading) {
    QString slug;
    for (const QChar c : heading.trimmed().toLower()) {
        if (c.isSpace())
            slug += '-';
        else if (c.isLetterOrNumber() || c == '-' || c == '_')
            slug += c;
    }
    return slug;
}

QVariantList blocks(const QString &markdown) {
    static const QRegularExpression heading(R"(^(#{1,6})\s+(.*?)\s*#*$)");
    static const QRegularExpression item(R"(^(\s*)(?:[-*+]|(\d+)[.)])\s+(.*)$)");
    static const QRegularExpression image(R"(^!\[(.*)\]\(([^)\s]+)\)$)");
    static const QRegularExpression rule(R"(^\s*([-*_])(\s*\1){2,}\s*$)");
    static const QRegularExpression fence(R"(^(\s*)(`{3,}|~{3,}))");

    QVariantList blocks;
    QHash<QString, int> anchors;
    QStringList paragraph;
    // The list item or quote that the next plain lines still belong to.
    QVariantMap open;

    auto flush = [&] {
        if (!open.isEmpty()) {
            open["html"] = inlineHtml(paragraph.join(' '));
            blocks << open;
        } else if (!paragraph.isEmpty()) {
            blocks << QVariantMap{{"type", "text"}, {"html", inlineHtml(paragraph.join(' '))}};
        }
        open.clear();
        paragraph.clear();
    };

    const QStringList lines = QString(markdown).remove('\r').split('\n');
    for (qsizetype i = 0; i < lines.size(); ++i) {
        const QString &line = lines[i];
        const QString text = line.trimmed();
        if (text.isEmpty()) {
            flush();
        } else if (const auto fenced = fence.match(line); fenced.hasMatch()) {
            flush();
            QStringList code;
            const qsizetype indent = fenced.capturedLength(1);
            while (++i < lines.size() && !lines[i].trimmed().startsWith(fenced.captured(2))) {
                // A fence inside a list is indented, and so is all it holds.
                qsizetype strip = 0;
                while (strip < indent && strip < lines[i].size() && lines[i][strip] == ' ')
                    ++strip;
                code << lines[i].mid(strip);
            }
            blocks << QVariantMap{{"type", "code"}, {"code", code.join('\n')}};
        } else if (const auto head = heading.match(line); head.hasMatch()) {
            flush();
            const QString html = inlineHtml(head.captured(2));
            QString anchor = slug(plain(html));
            if (const int seen = anchors[anchor]++; seen > 0)
                anchor += "-" + QString::number(seen);
            blocks << QVariantMap{
                {"type", "heading"}, {"level", int(head.capturedLength(1))}, {"html", html}, {"anchor", anchor}};
        } else if (rule.match(line).hasMatch()) {
            flush();
            blocks << QVariantMap{{"type", "rule"}};
        } else if (const auto picture = image.match(text); picture.hasMatch()) {
            flush();
            blocks << QVariantMap{{"type", "image"}, {"source", picture.captured(2)}, {"alt", picture.captured(1)}};
        } else if (text.contains('|') && i + 1 < lines.size() && isTableRule(lines[i + 1])) {
            flush();
            const QStringList header = cells(line);
            QList<QStringList> rows;
            ++i;
            while (i + 1 < lines.size() && lines[i + 1].contains('|'))
                rows << cells(lines[++i]);
            blocks << table(header, rows);
        } else if (const auto entry = item.match(line); entry.hasMatch()) {
            flush();
            open = {{"type", "item"},
                    {"marker", entry.captured(2).isEmpty() ? QString() : entry.captured(2) + "."},
                    {"depth", int(entry.capturedLength(1) / 2)}};
            paragraph << entry.captured(3);
        } else if (text.startsWith('>')) {
            if (open.value("type") != "quote") {
                flush();
                open = {{"type", "quote"}};
            }
            paragraph << text.mid(1).trimmed();
        } else {
            paragraph << text;
        }
    }
    flush();
    return blocks;
}

} // namespace Markdown
