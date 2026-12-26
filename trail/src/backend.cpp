#include "backend.h"

#include <QClipboard>
#include <QFile>
#include <QGuiApplication>
#include <QImageReader>
#include <QRegularExpression>
#include <algorithm>

#include "markdown.h"

namespace {

// Where the manual lives on the web, for links to files beside it that aren't
// chapters.
const char source[] = "https://github.com/itzNOELdev/anarchy/blob/main/anarchy/manual/";
constexpr int mostResults = 40;

QString readFile(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()) : QString();
}

// "10-hotkeys.md" is known as "hotkeys".
QString shortName(const QString &file) {
    static const QRegularExpression number("^\\d+-");
    return QString(file).remove(number).remove(".md");
}

// The text around the words, best where they stand together, with each marked.
QString snippet(const QString &text, const QStringList &words) {
    qsizetype first = text.size();
    for (const QString &word : words)
        if (const qsizetype at = text.indexOf(word, 0, Qt::CaseInsensitive); at >= 0)
            first = qMin(first, at);
    if (const qsizetype together = text.indexOf(words.join(' '), 0, Qt::CaseInsensitive); together >= 0)
        first = together;
    if (first == text.size())
        first = 0;
    qsizetype from = qMax<qsizetype>(0, first - 40);
    if (from > 0)
        from = text.indexOf(' ', from) + 1;
    const QString part = text.mid(from, 160);

    QStringList escaped;
    for (const QString &word : words)
        escaped << QRegularExpression::escape(word);
    const QRegularExpression any(escaped.join('|'), QRegularExpression::CaseInsensitiveOption);
    QString html = from > 0 ? QStringLiteral("…") : QString();
    qsizetype done = 0;
    for (const auto &match : any.globalMatch(part)) {
        html += part.mid(done, match.capturedStart() - done).toHtmlEscaped() + "<mark>"
              + match.captured().toHtmlEscaped() + "</mark>";
        done = match.capturedEnd();
    }
    return html + part.mid(done).toHtmlEscaped();
}

} // namespace

QString Backend::defaultDirectory() {
    return qEnvironmentVariable("ANARCHY_PATH", "/usr/share/anarchy") + "/manual";
}

Backend::Backend(const QString &directory, QObject *parent) : QObject(parent), m_directory(directory) {
    // README.md is the contents: a heading for each part, and its chapters.
    static const QRegularExpression entry("^- \\[(.+)\\]\\(([^)/]+\\.md)\\)$");
    QString section;
    for (const QString &line : readFile(directory + "/README.md").split('\n')) {
        if (line.startsWith("## "))
            section = line.mid(3).trimmed();
        else if (const auto match = entry.match(line.trimmed()); match.hasMatch())
            read(match.captured(2), match.captured(1), section);
    }
    if (m_chapters.isEmpty())
        m_error = tr("There is no manual in %1").arg(directory);
}

void Backend::read(const QString &file, const QString &title, const QString &section) {
    Chapter chapter{file, title, section, Markdown::blocks(readFile(m_directory + "/" + file)), {}};
    if (chapter.blocks.isEmpty())
        return;
    chapter.passages << Passage{{}, title, {}};
    QString after;
    for (QVariant &entry : chapter.blocks) {
        QVariantMap block = entry.toMap();
        const QString type = block.value("type").toString();
        block["after"] = after;
        after = type;
        Passage &passage = chapter.passages.last();
        if (type == "heading") {
            if (block.value("level").toInt() > 1)
                chapter.passages << Passage{
                    block.value("anchor").toString(), Markdown::plain(block.value("html").toString()), {}};
        } else if (type == "table") {
            QStringList cells = block.value("header").toStringList();
            for (const QVariant &row : block.value("rows").toList())
                cells += row.toStringList();
            passage.text += Markdown::plain(cells.join(' ')) + ' ';
        } else if (type == "code") {
            passage.text += block.value("code").toString().simplified() + ' ';
        } else if (type == "image") {
            // Read its size now, so the page has its full height before the
            // picture has loaded and a jump to a heading below it lands.
            const QString path = m_directory + "/" + block.value("source").toString();
            QImageReader image(path);
            block["path"] = QUrl::fromLocalFile(path);
            block["size"] = image.size();
            block["animated"] = image.supportsAnimation() && image.imageCount() > 1;
        } else {
            passage.text += Markdown::plain(block.value("html").toString()) + ' ';
        }
        entry = block;
    }
    m_chapters << chapter;
}

QVariantList Backend::chapters() const {
    QVariantList chapters;
    QString section;
    for (const Chapter &chapter : m_chapters) {
        QVariantList parts;
        for (const QVariant &entry : chapter.blocks) {
            const QVariantMap block = entry.toMap();
            if (block.value("type") == "heading" && block.value("level") == 2)
                parts << QVariantMap{{"title", Markdown::plain(block.value("html").toString())},
                                     {"anchor", block.value("anchor")}};
        }
        chapters << QVariantMap{{"title", chapter.title},
                                {"section", chapter.section},
                                {"first", chapter.section != section},
                                {"parts", parts}};
        section = chapter.section;
    }
    return chapters;
}

QVariantList Backend::page() const {
    return m_chapters.isEmpty() ? QVariantList() : m_chapters[m_here.chapter].blocks;
}

int Backend::find(const QString &name) const {
    const QString wanted = name.trimmed().toLower();
    for (int i = 0; i < m_chapters.size(); ++i) {
        const Chapter &chapter = m_chapters[i];
        if (wanted == chapter.file || wanted + ".md" == chapter.file || wanted == shortName(chapter.file)
            || Markdown::slug(wanted) == Markdown::slug(chapter.title))
            return i;
    }
    return -1;
}

void Backend::go(const Place &place, const QString &anchor) {
    const bool turned = place.chapter != m_here.chapter;
    m_here = place;
    if (turned)
        emit pageChanged();
    emit arrived(anchor, place.position);
}

void Backend::show(int chapter, const QString &anchor) {
    if (chapter < 0 || chapter >= m_chapters.size())
        return;
    m_here.position = m_position;
    m_back << m_here;
    m_forward.clear();
    go({chapter, 0}, anchor);
}

void Backend::open(const QString &target) {
    const int chapter = find(target.section('#', 0, 0));
    // A search still open would hide the chapters, and with them which one this is.
    setQuery(chapter >= 0 ? QString() : target);
    if (chapter >= 0)
        show(chapter, target.section('#', 1));
}

void Backend::follow(const QString &link) {
    const QUrl url(link);
    if (!url.scheme().isEmpty()) {
        emit outside(url);
        return;
    }
    const int chapter = link.startsWith('#') ? m_here.chapter : find(url.path());
    if (chapter >= 0)
        show(chapter, url.fragment());
    else
        emit outside(QUrl(source).resolved(url));
}

void Backend::step(QList<Place> &from, QList<Place> &to) {
    if (from.isEmpty())
        return;
    m_here.position = m_position;
    to << m_here;
    go(from.takeLast());
}

void Backend::back() {
    step(m_back, m_forward);
}

void Backend::forward() {
    step(m_forward, m_back);
}

void Backend::copy(const QString &text) const {
    QGuiApplication::clipboard()->setText(text);
}

void Backend::setQuery(const QString &query) {
    if (query == m_query)
        return;
    m_query = query;
    m_results.clear();
    const QString phrase = query.simplified();
    const QStringList words = phrase.split(' ', Qt::SkipEmptyParts);

    struct Hit {
        int score, chapter;
        const Passage *passage;
    };
    QList<Hit> hits;
    QList<QRegularExpression> starts;
    for (const QString &word : words)
        starts << QRegularExpression("\\b" + QRegularExpression::escape(word), QRegularExpression::CaseInsensitiveOption);
    for (int i = 0; !words.isEmpty() && i < m_chapters.size(); ++i) {
        const Chapter &chapter = m_chapters[i];
        for (const Passage &passage : chapter.passages) {
            // Every word has to be there, one of them in this very passage. A
            // word in a title says more than one in the text, and the start of
            // a word more than its middle.
            int score = 0;
            bool all = true, here = false;
            for (int w = 0; w < words.size() && all; ++w) {
                const bool inTitle = chapter.title.contains(words[w], Qt::CaseInsensitive);
                const bool inHeading = passage.heading.contains(words[w], Qt::CaseInsensitive);
                const bool inText = passage.text.contains(words[w], Qt::CaseInsensitive);
                all = inTitle || inHeading || inText;
                here = here || inHeading || inText;
                score += (inTitle ? 4 : 0) + (inHeading ? (passage.heading.contains(starts[w]) ? 12 : 6) : 0)
                       + (inText ? (passage.text.contains(starts[w]) ? 3 : 1) : 0);
            }
            if (!all || !here)
                continue;
            if (words.size() > 1 && (passage.heading + ' ' + passage.text).contains(phrase, Qt::CaseInsensitive))
                score += 8;
            // The chapter called exactly that comes first.
            if (passage.anchor.isEmpty() && chapter.title.compare(phrase, Qt::CaseInsensitive) == 0)
                score += 50;
            hits << Hit{score, i, &passage};
        }
    }
    std::stable_sort(hits.begin(), hits.end(), [](const Hit &a, const Hit &b) { return a.score > b.score; });
    for (const Hit &hit : hits.mid(0, mostResults))
        m_results << QVariantMap{{"chapter", hit.chapter},
                                 {"anchor", hit.passage->anchor},
                                 {"title", m_chapters[hit.chapter].title},
                                 {"heading", hit.passage->heading},
                                 {"snippet", snippet(hit.passage->text, words)}};
    emit queryChanged();
}
