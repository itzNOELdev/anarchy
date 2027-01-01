#pragma once

#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

// Read-only, boundary-hardened archive browser & selective extractor for
// Stash Phase 12.4–12.5. Never unpacks an entire archive just to list it,
// rejects absolute/traversal/escaping/device members, never persists passwords,
// and confines all extraction strictly inside the chosen destination directory.
class ArchiveBrowser {
public:
    struct Member {
        QString path;     // Normalized archive-relative path (forward slashes, no trailing '/')
        QString name;     // Basename
        QString parent;   // Containing archive-relative folder ("" at root)
        bool isDir = false;
        bool isLink = false;
        bool isSpecial = false; // fifo, socket, block/char device
        qint64 size = 0;
        bool safe = true;
        QString unsafeReason;
    };

    struct ListResult {
        bool ok = false;
        bool truncated = false;
        bool encrypted = false;
        QString error;
        QList<Member> members;
    };

    struct ExtractResult {
        bool ok = false;
        int extracted = 0;
        int skipped = 0;
        int rejected = 0;
        QString error;
    };

    // Strict boundary check: rejects absolute paths, '..', backslashes, null bytes,
    // drive letters, links, and special device files.
    static bool isSafeMemberPath(const QString &rawPath, QString *reasonOut = nullptr);

    // Lists archive members via `bsdtar -tvf` without extracting anything.
    // Bounded by `maxEntries` and 5-second wall clock.
    static ListResult listMembers(const QString &archivePath, int maxEntries = 2000,
                                  const std::function<bool()> &stop = {},
                                  const QString &passphrase = {});

    // Returns direct children (folders + files) under `folder` ("" = archive root),
    // optionally filtered by case-insensitive substring `query`.
    static QVariantList childrenAt(const QList<Member> &members, const QString &folder,
                                   const QString &query = {});

    // Extracts only validated safe `memberPaths` strictly inside `destinationDir`.
    // Rejects traversal/links/specials and refuses overwriting existing files.
    static ExtractResult extractSelected(const QString &archivePath, const QList<Member> &members,
                                         const QStringList &memberPaths, const QString &destinationDir,
                                         qint64 maxTotalBytes = 512LL * 1024 * 1024,
                                         const QString &passphrase = {});

    // Extracts one validated safe regular member (bounded to `maxBytes`) into
    // `tempDir` for read-only Quick Look preview. Returns empty string on failure.
    static QString extractMemberToTemp(const QString &archivePath, const QList<Member> &members,
                                       const QString &memberPath, const QString &tempDir,
                                       qint64 maxBytes = 10LL * 1024 * 1024);
};
