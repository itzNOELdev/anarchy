#pragma once

#include <QDateTime>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

class TagStore;

// Structured query parser, matcher, ranker, Unicode highlighter, and bounded
// plain-text content searcher for Stash Phase 10.
//
// Grammar: whitespace combines clauses with AND. Comma inside ext:/type:/tag:
// means OR. Leading '-' excludes a clause. Double quotes preserve spaces.
// Unknown 'prefix:' tokens remain plain literal text so filenames containing
// colons keep working. Malformed recognized filters produce inline corrections.
struct SearchQuery {
    struct SizeRule {
        QString op; // "=", ">", ">=", "<", "<="
        qint64 bytes = 0;
        bool negated = false;
    };
    struct DateRule {
        bool created = false;
        QDateTime from;
        QDateTime to;
        bool negated = false;
    };
    struct Term {
        QString text;
        bool negated = false;
    };
    struct ListRule {
        QStringList values;
        bool negated = false;
    };

    QString raw;
    QList<Term> terms;
    QList<ListRule> extensions;
    QList<ListRule> types;
    QList<ListRule> tags;
    QList<Term> paths;
    QList<Term> contents;
    QList<SizeRule> sizes;
    QList<DateRule> dates;
    bool requireEmpty = false;
    bool excludeEmpty = false;
    bool requireUntagged = false;
    bool excludeUntagged = false;
    bool requireDuplicate = false;
    bool excludeDuplicate = false;
    QStringList warnings;

    static SearchQuery parse(const QString &raw, const QDate &today = QDate::currentDate());
    static qint64 parseSizeBytes(const QString &text, bool *ok = nullptr);
    static bool parseDateRange(const QString &text, const QDate &today, QDateTime *from, QDateTime *to);
    static QString mimeFamily(const QString &mime, const QString &kind);

    // Evaluates a single candidate file/folder. Returns match rank (> 0) or 0 on miss.
    // `contentSnippet` receives an escaped line-numbered snippet when a content: clause matches.
    int matchEntry(const QString &fullPath, const QString &name, const QString &relativePath,
                   bool isDir, qint64 size, const QDateTime &modified, const QDateTime &created,
                   const QString &mime, const QString &kind, const TagStore *tagStore = nullptr,
                   QString *contentSnippet = nullptr, int *contentLine = nullptr) const;

    // Returns [ [start, length], ... ] Unicode spans inside `name` matching positive terms.
    static QVariantList highlightSpans(const QString &name, const QString &rawQuery);

    // Bounded plain-text content search (never loads binary or oversized files).
    static bool findInFile(const QString &path, const QString &needle, qint64 maxBytes,
                           int *lineOut, QString *snippetOut, bool *skippedBinary = nullptr);
};
