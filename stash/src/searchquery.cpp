#include "searchquery.h"
#include "docpreview.h"
#include "operationscenter.h"
#include "tagstore.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <QTextStream>
#include <cmath>

namespace {
QStringList tokenize(const QString &raw) {
    QStringList tokens;
    QString current;
    bool inQuotes = false;
    for (int i = 0; i < raw.size(); ++i) {
        const QChar c = raw.at(i);
        if (c == '\\' && i + 1 < raw.size() && raw.at(i + 1) == '"') {
            current.append('"');
            ++i;
            continue;
        }
        if (c == '"') {
            inQuotes = !inQuotes;
            continue;
        }
        if (c.isSpace() && !inQuotes) {
            if (!current.isEmpty()) {
                tokens.append(current);
                current.clear();
            }
            continue;
        }
        current.append(c);
    }
    if (!current.isEmpty())
        tokens.append(current);
    return tokens;
}

bool compareSize(qint64 actual, const QString &op, qint64 target) {
    if (op == QStringLiteral(">")) return actual > target;
    if (op == QStringLiteral(">=")) return actual >= target;
    if (op == QStringLiteral("<")) return actual < target;
    if (op == QStringLiteral("<=")) return actual <= target;
    return actual == target;
}

int scoreText(const QString &nameLower, const QString &stemLower, const QString &relLower, const QString &needleLower) {
    if (needleLower.isEmpty())
        return 100;
    if (nameLower == needleLower)
        return 1000;
    if (stemLower == needleLower)
        return 900;
    if (nameLower.startsWith(needleLower))
        return 800;
    if (nameLower.contains(' ' + needleLower) || nameLower.contains('-' + needleLower)
        || nameLower.contains('_' + needleLower) || nameLower.contains('.' + needleLower))
        return 650;
    if (nameLower.contains(needleLower))
        return 500;
    // Ordered fuzzy match against basename.
    if (needleLower.size() >= 2) {
        int qi = 0;
        for (int i = 0; i < nameLower.size() && qi < needleLower.size(); ++i)
            if (nameLower.at(i) == needleLower.at(qi))
                ++qi;
        if (qi == needleLower.size())
            return 300;
    }
    if (relLower.contains(needleLower))
        return 150;
    return 0;
}
}

qint64 SearchQuery::parseSizeBytes(const QString &text, bool *ok) {
    if (ok)
        *ok = false;
    static const QRegularExpression re(QStringLiteral("^([0-9]+(?:\\.[0-9]+)?)\\s*(b|kb|mb|gb|tb|kib|mib|gib|tib)?$"),
                                       QRegularExpression::CaseInsensitiveOption);
    const auto m = re.match(text.trimmed());
    if (!m.hasMatch())
        return 0;
    bool numOk = false;
    const double val = m.captured(1).toDouble(&numOk);
    if (!numOk || val < 0)
        return 0;
    const QString unit = m.captured(2).toLower();
    double mult = 1.0;
    if (unit == QStringLiteral("kb")) mult = 1000.0;
    else if (unit == QStringLiteral("mb")) mult = 1000.0 * 1000.0;
    else if (unit == QStringLiteral("gb")) mult = 1000.0 * 1000.0 * 1000.0;
    else if (unit == QStringLiteral("tb")) mult = 1000.0 * 1000.0 * 1000.0 * 1000.0;
    else if (unit == QStringLiteral("kib")) mult = 1024.0;
    else if (unit == QStringLiteral("mib")) mult = 1024.0 * 1024.0;
    else if (unit == QStringLiteral("gib")) mult = 1024.0 * 1024.0 * 1024.0;
    else if (unit == QStringLiteral("tib")) mult = 1024.0 * 1024.0 * 1024.0 * 1024.0;
    if (ok)
        *ok = true;
    return qint64(std::llround(val * mult));
}

bool SearchQuery::parseDateRange(const QString &text, const QDate &today, QDateTime *from, QDateTime *to) {
    const QString t = text.trimmed().toLower();
    const auto dayStart = [](const QDate &d) { return QDateTime(d, QTime(0, 0, 0)); };
    const auto dayEnd = [](const QDate &d) { return QDateTime(d, QTime(23, 59, 59, 999)); };
    if (t == QStringLiteral("today")) {
        *from = dayStart(today);
        *to = dayEnd(today);
        return true;
    }
    if (t == QStringLiteral("yesterday")) {
        const QDate y = today.addDays(-1);
        *from = dayStart(y);
        *to = dayEnd(y);
        return true;
    }
    if (t == QStringLiteral("this-week")) {
        const QDate start = today.addDays(-(today.dayOfWeek() - 1));
        *from = dayStart(start);
        *to = dayEnd(today);
        return true;
    }
    if (t == QStringLiteral("last-week")) {
        const QDate thisMon = today.addDays(-(today.dayOfWeek() - 1));
        *from = dayStart(thisMon.addDays(-7));
        *to = dayEnd(thisMon.addDays(-1));
        return true;
    }
    if (t == QStringLiteral("last-month")) {
        const QDate firstThis(today.year(), today.month(), 1);
        const QDate lastPrev = firstThis.addDays(-1);
        const QDate firstPrev(lastPrev.year(), lastPrev.month(), 1);
        *from = dayStart(firstPrev);
        *to = dayEnd(lastPrev);
        return true;
    }
    const QDate exact = QDate::fromString(t, Qt::ISODate);
    if (exact.isValid()) {
        *from = dayStart(exact);
        *to = dayEnd(exact);
        return true;
    }
    return false;
}

QString SearchQuery::mimeFamily(const QString &mime, const QString &kind) {
    if (mime.startsWith(QStringLiteral("image/")) || kind == QStringLiteral("image")) return QStringLiteral("image");
    if (mime.startsWith(QStringLiteral("video/")) || kind == QStringLiteral("video")) return QStringLiteral("video");
    if (mime.startsWith(QStringLiteral("audio/")) || kind == QStringLiteral("audio")) return QStringLiteral("audio");
    if (kind == QStringLiteral("archive") || mime.contains(QStringLiteral("zip")) || mime.contains(QStringLiteral("tar")))
        return QStringLiteral("archive");
    if (kind == QStringLiteral("code")) return QStringLiteral("code");
    if (kind == QStringLiteral("pdf") || kind == QStringLiteral("spreadsheet") || kind == QStringLiteral("presentation")
        || mime.contains(QStringLiteral("pdf")) || mime.contains(QStringLiteral("document")))
        return QStringLiteral("document");
    if (mime.startsWith(QStringLiteral("text/")) || kind == QStringLiteral("text")) return QStringLiteral("text");
    if (kind == QStringLiteral("folder")) return QStringLiteral("folder");
    return QStringLiteral("other");
}

SearchQuery SearchQuery::parse(const QString &raw, const QDate &today) {
    SearchQuery q;
    q.raw = raw;
    for (QString tok : tokenize(raw)) {
        bool negated = false;
        if (tok.startsWith('-') && tok.size() > 1) {
            negated = true;
            tok = tok.mid(1);
        }
        const int colon = tok.indexOf(':');
        if (colon <= 0) {
            q.terms.append({tok, negated});
            continue;
        }
        const QString key = tok.left(colon).toLower();
        const QString val = tok.mid(colon + 1);
        if (key == QStringLiteral("ext")) {
            QStringList vals;
            for (QString part : val.split(',', Qt::SkipEmptyParts)) {
                while (part.startsWith('.'))
                    part.remove(0, 1);
                if (!part.isEmpty())
                    vals.append(part.toLower());
            }
            if (vals.isEmpty())
                q.warnings.append(QStringLiteral("ext: needs an extension, e.g. ext:jpg,png"));
            else
                q.extensions.append({vals, negated});
        } else if (key == QStringLiteral("type")) {
            QStringList vals;
            for (const QString &part : val.split(',', Qt::SkipEmptyParts))
                vals.append(part.trimmed().toLower());
            if (vals.isEmpty())
                q.warnings.append(QStringLiteral("type: needs a family, e.g. type:image"));
            else
                q.types.append({vals, negated});
        } else if (key == QStringLiteral("tag")) {
            QStringList vals;
            for (const QString &part : val.split(',', Qt::SkipEmptyParts))
                vals.append(part.trimmed());
            if (vals.isEmpty())
                q.warnings.append(QStringLiteral("tag: needs a tag name, e.g. tag:work"));
            else
                q.tags.append({vals, negated});
        } else if (key == QStringLiteral("path")) {
            if (val.isEmpty())
                q.warnings.append(QStringLiteral("path: needs a folder segment, e.g. path:Projects/Anarchy"));
            else
                q.paths.append({val, negated});
        } else if (key == QStringLiteral("content")) {
            if (val.isEmpty())
                q.warnings.append(QStringLiteral("content: needs text to look for, e.g. content:\"hello world\""));
            else
                q.contents.append({val, negated});
        } else if (key == QStringLiteral("size")) {
            QString op = QStringLiteral("=");
            QString num = val;
            if (num.startsWith(QStringLiteral(">=")) || num.startsWith(QStringLiteral("<="))) {
                op = num.left(2);
                num = num.mid(2);
            } else if (num.startsWith('>') || num.startsWith('<') || num.startsWith('=')) {
                op = num.left(1);
                num = num.mid(1);
            }
            bool ok = false;
            const qint64 bytes = parseSizeBytes(num, &ok);
            if (!ok)
                q.warnings.append(QStringLiteral("size: could not read '%1' (use e.g. size:>5MB or size:<=512MiB)").arg(val));
            else
                q.sizes.append({op, bytes, negated});
        } else if (key == QStringLiteral("modified") || key == QStringLiteral("created")) {
            QDateTime from, to;
            if (!parseDateRange(val, today, &from, &to))
                q.warnings.append(QStringLiteral("%1: use today, yesterday, this-week, last-week, last-month, or YYYY-MM-DD").arg(key));
            else
                q.dates.append({key == QStringLiteral("created"), from, to, negated});
        } else if (key == QStringLiteral("is")) {
            const QString v = val.toLower();
            if (v == QStringLiteral("empty")) {
                if (negated)
                    q.excludeEmpty = true;
                else
                    q.requireEmpty = true;
            } else if (v == QStringLiteral("untagged")) {
                if (negated)
                    q.excludeUntagged = true;
                else
                    q.requireUntagged = true;
            } else if (v == QStringLiteral("duplicate")) {
                if (negated)
                    q.excludeDuplicate = true;
                else
                    q.requireDuplicate = true;
            } else {
                q.warnings.append(QStringLiteral("is: supports is:empty, is:untagged, is:duplicate"));
            }
        } else {
            // Unknown prefix stays plain literal text (spec: filenames with colons!).
            q.terms.append({(negated ? QStringLiteral("-") : QString()) + tok, false});
        }
    }
    return q;
}

bool SearchQuery::findInFile(const QString &path, const QString &needle, qint64 maxBytes,
                             int *lineOut, QString *snippetOut, bool *skippedBinary) {
    if (skippedBinary)
        *skippedBinary = false;
    QFileInfo info(path);
    if (!info.isFile() || info.size() > maxBytes)
        return false;
    // Safe bounded document text extraction for PDF & Office formats (Phase 10.5).
    const QString ext = info.suffix().toLower();
    if (ext == QLatin1String("pdf") || DocPreview::isOfficeExtension(ext)) {
        const QString extracted = (ext == QLatin1String("pdf"))
            ? DocPreview::extractPdfText(path, 256 * 1024)
            : DocPreview::extractOfficeText(path, 256 * 1024);
        if (extracted.isEmpty())
            return false;
        const QString needleLower = needle.toLower();
        const QStringList lines = extracted.split('\n');
        for (int i = 0; i < lines.size(); ++i) {
            if (lines.at(i).toLower().contains(needleLower)) {
                if (lineOut) *lineOut = i + 1;
                if (snippetOut) *snippetOut = lines.at(i).trimmed().left(160).toHtmlEscaped();
                return true;
            }
        }
        return false;
    }
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return false;
    const QByteArray sample = file.read(qMin<qint64>(1024, maxBytes));
    if (sample.contains('\0')) {
        if (skippedBinary)
            *skippedBinary = true;
        return false;
    }
    file.seek(0);
    const QString needleLower = needle.toLower();
    QTextStream in(&file);
    in.setEncoding(QStringConverter::Utf8);
    int lineNo = 0;
    qint64 readBytes = 0;
    while (!in.atEnd() && readBytes < maxBytes) {
        const QString line = in.readLine();
        readBytes += line.size() + 1;
        ++lineNo;
        if (line.toLower().contains(needleLower)) {
            if (lineOut)
                *lineOut = lineNo;
            if (snippetOut)
                *snippetOut = line.trimmed().left(160).toHtmlEscaped();
            return true;
        }
    }
    return false;
}

int SearchQuery::matchEntry(const QString &fullPath, const QString &name, const QString &relativePath,
                            bool isDir, qint64 size, const QDateTime &modified, const QDateTime &created,
                            const QString &mime, const QString &kind, const TagStore *tagStore,
                            QString *contentSnippet, int *contentLine) const {
    const QString nameLower = name.toLower();
    const int dot = name.lastIndexOf('.');
    const QString stemLower = (!isDir && dot > 0) ? name.left(dot).toLower() : nameLower;
    const QString extLower = (!isDir && dot > 0) ? name.mid(dot + 1).toLower() : QString();
    const QString relLower = relativePath.toLower();
    const QString family = mimeFamily(mime, kind);

    // Extensions
    for (const auto &rule : extensions) {
        const bool hit = !isDir && rule.values.contains(extLower);
        if (rule.negated ? hit : !hit)
            return 0;
    }
    // MIME family types
    for (const auto &rule : types) {
        const bool hit = rule.values.contains(family) || rule.values.contains(mime.toLower());
        if (rule.negated ? hit : !hit)
            return 0;
    }
    // Tags
    if (!tags.isEmpty()) {
        if (!tagStore) {
            for (const auto &rule : tags)
                if (!rule.negated)
                    return 0;
        } else {
            const QStringList itemTags = tagStore->tagNamesFor(fullPath);
            QStringList lowerTags;
            for (const QString &t : itemTags)
                lowerTags.append(t.toLower());
            for (const auto &rule : tags) {
                bool hit = false;
                for (const QString &want : rule.values)
                    if (lowerTags.contains(want.toLower()))
                        hit = true;
                if (rule.negated ? hit : !hit)
                    return 0;
            }
        }
    }
    // Path component sequences
    for (const auto &rule : paths) {
        const bool hit = relLower.contains(rule.text.toLower()) || fullPath.toLower().contains(rule.text.toLower());
        if (rule.negated ? hit : !hit)
            return 0;
    }
    // Size rules (unknown folder sizes never satisfy numeric comparisons!)
    for (const auto &rule : sizes) {
        if (isDir)
            return 0;
        const bool hit = compareSize(size, rule.op, rule.bytes);
        if (rule.negated ? hit : !hit)
            return 0;
    }
    // Date rules (never substitute modified for unknown creation time!)
    for (const auto &rule : dates) {
        const QDateTime dt = rule.created ? created : modified;
        if (!dt.isValid())
            return 0;
        const bool hit = dt >= rule.from && dt <= rule.to;
        if (rule.negated ? hit : !hit)
            return 0;
    }
    // Empty rule
    if (requireEmpty || excludeEmpty) {
        bool empty = false;
        if (isDir) {
            QDir d(fullPath);
            if (!d.isReadable())
                return 0;
            empty = d.entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden).isEmpty();
        } else {
            empty = (size == 0);
        }
        if (requireEmpty && !empty)
            return 0;
        if (excludeEmpty && empty)
            return 0;
    }
    // Untagged rule
    if (requireUntagged || excludeUntagged) {
        const bool untagged = !tagStore || tagStore->tagNamesFor(fullPath).isEmpty();
        if (requireUntagged && !untagged)
            return 0;
        if (excludeUntagged && untagged)
            return 0;
    }
    // Confirmed duplicate rule (Phase 10 <-> Phase 13 cross-link).
    if (requireDuplicate || excludeDuplicate) {
        const bool dup = OperationsCenter::isConfirmedDuplicate(fullPath);
        if (requireDuplicate && !dup)
            return 0;
        if (excludeDuplicate && dup)
            return 0;
    }
    // Plain name/path terms
    int score = 100;
    bool hasPositiveTerm = false;
    for (const auto &term : terms) {
        const int s = scoreText(nameLower, stemLower, relLower, term.text.toLower());
        if (term.negated) {
            if (s > 0)
                return 0;
        } else {
            if (s <= 0)
                return 0;
            hasPositiveTerm = true;
            score = qMax(score, s);
        }
    }
    if (!hasPositiveTerm && !terms.isEmpty())
        score = 100;
    // Content rules (bounded plain-text search, never binary/oversized)
    for (const auto &rule : contents) {
        if (isDir)
            return 0;
        int line = 0;
        QString snippet;
        const bool hit = findInFile(fullPath, rule.text, 2 * 1024 * 1024, &line, &snippet);
        if (rule.negated ? hit : !hit)
            return 0;
        if (!rule.negated && contentSnippet && contentSnippet->isEmpty()) {
            *contentSnippet = snippet;
            if (contentLine)
                *contentLine = line;
        }
    }
    return score;
}

QVariantList SearchQuery::highlightSpans(const QString &name, const QString &rawQuery) {
    QVariantList spans;
    const SearchQuery q = parse(rawQuery);
    const QString lower = name.toLower();
    for (const auto &term : q.terms) {
        if (term.negated || term.text.isEmpty())
            continue;
        const QString needle = term.text.toLower();
        const int idx = lower.indexOf(needle);
        if (idx >= 0) {
            spans.append(QVariant(QVariantList{idx, needle.size()}));
        } else if (needle.size() >= 2) {
            int qi = 0;
            for (int i = 0; i < lower.size() && qi < needle.size(); ++i) {
                if (lower.at(i) == needle.at(qi)) {
                    spans.append(QVariant(QVariantList{i, 1}));
                    ++qi;
                }
            }
        }
    }
    return spans;
}
