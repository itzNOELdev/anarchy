#pragma once

#include <functional>

#include <QObject>
#include <QSocketNotifier>
#include <QVariantMap>
#include <QVector>

#include "archivebrowser.h"
#include "foldermodel.h"

// The state behind `stash preview`: the file being looked at, its siblings
// to step through, and which viewer shows it. It runs in its own process, as
// Sushi does for Nautilus, so a video or PDF that crashes a decoder takes the
// preview window down, never the file manager.
//
// Talks to the Stash window that started it over stdin and stdout, one path
// per line: Stash writes the item selected in its grid, the preview writes
// the item it steps to, and each side follows the other. ↑ and ↓ are written
// as "step -1" and "step 1": rows belong to the folder view, so Stash moves
// its selection, sends the new item back, then "stepped". Arrows pressed
// before that are let go: taken from the old item, they'd undo the move,
// and replayed later, from a file not yet looked at, they'd skip it.
class Previewer : public QObject {
    Q_OBJECT
    // Listing the folder only changes where the item sits among its
    // siblings, so it has a signal of its own: re-reading the item would set
    // a playing video's source again, which stops it.
    Q_PROPERTY(int count READ count NOTIFY listed)
    Q_PROPERTY(int index READ index NOTIFY listed)
    Q_PROPERTY(QVariantMap item READ item NOTIFY changed)
    Q_PROPERTY(QString viewer READ viewer NOTIFY changed)
    Q_PROPERTY(QString textSubKind READ textSubKind NOTIFY changed)
    Q_PROPERTY(QString url READ url NOTIFY changed)
    Q_PROPERTY(QString text READ text NOTIFY changed)
    Q_PROPERTY(QVariantMap metadata READ metadata NOTIFY changed)
    Q_PROPERTY(QVariantList folderBreakdown READ folderBreakdown NOTIFY changed)
    Q_PROPERTY(QVariantMap meshData READ meshData NOTIFY changed)
    Q_PROPERTY(QVariantList waveform READ waveform NOTIFY changed)
    Q_PROPERTY(QVariantList videoThumbnails READ videoThumbnails NOTIFY changed)
    Q_PROPERTY(QString rawPreviewUrl READ rawPreviewUrl NOTIFY changed)
    Q_PROPERTY(QString diskImageSummary READ diskImageSummary NOTIFY changed)
    Q_PROPERTY(QString encodingUsed READ encodingUsed NOTIFY changed)
    Q_PROPERTY(bool detached READ detached NOTIFY detachedChanged)
    Q_PROPERTY(bool gpsRevealed READ gpsRevealed WRITE setGpsRevealed NOTIFY changed)
    // Safe read-only archive browser state (Phase 12.4–12.5).
    Q_PROPERTY(QString archiveFolder READ archiveFolder NOTIFY archiveChanged)
    Q_PROPERTY(QString archiveFilter READ archiveFilter WRITE setArchiveFilter NOTIFY archiveChanged)
    Q_PROPERTY(QVariantList archiveEntries READ archiveEntries NOTIFY archiveChanged)
    Q_PROPERTY(bool archiveTruncated READ archiveTruncated NOTIFY archiveChanged)
    Q_PROPERTY(bool archiveEncrypted READ archiveEncrypted NOTIFY archiveChanged)
    Q_PROPERTY(QString archiveError READ archiveError NOTIFY archiveChanged)
    Q_PROPERTY(QString archiveStatus READ archiveStatus NOTIFY archiveChanged)
    // A text's opening part, or the type of a file its name gave none, is
    // still being read: until it's in, whether it's a long text (whether ↑
    // and ↓ scroll it or step past it) isn't known.
    Q_PROPERTY(bool readingText READ readingText NOTIFY changed)
    Q_PROPERTY(QString type READ type NOTIFY changed)
    Q_PROPERTY(QString home READ home CONSTANT)

public:
    explicit Previewer(QObject *parent = nullptr);
    // How a file is opened, for a test to put its own in the place of the default app: it gives what went wrong, or nothing.
    using Opener = std::function<QString(const QString &)>;
    explicit Previewer(Opener opener, QObject *parent = nullptr);
    ~Previewer() override;

    // Shows the file right away, then lists its folder in the background so
    // the arrow keys can step to its neighbours.
    void start(const QString &path, bool showHidden, const QString &sort, bool foldersFirst = false);
    // Reads paths from stdin and reports steps on stdout; the tests leave
    // stdin and stdout alone and talk through receive() and reported().
    void connectToStash(bool overStdio = true);
    // One line from Stash: a path to show, or "stepped" once it has moved a
    // row for ↑ or ↓.
    void receive(const QString &line);
    // Shows another file; one in the same folder keeps the list.
    void show(const QString &path);
    // Lists the folder again, keeping the file shown.
    void relist();

    int count() const { return m_entries.size(); }
    int index() const { return m_index; }
    QVariantMap item() const;
    QString viewer() const { return m_viewer; }
    QString textSubKind() const;
    QString url() const;
    QString text() const { return m_text; }
    QVariantMap metadata() const { return m_metadata; }
    QVariantList folderBreakdown() const { return m_folderBreakdown; }
    QVariantMap meshData() const { return m_meshData; }
    QVariantList waveform() const { return m_waveform; }
    QVariantList videoThumbnails() const { return m_videoThumbnails; }
    QString rawPreviewUrl() const;
    QString diskImageSummary() const { return m_diskImageSummary; }
    QString encodingUsed() const { return m_encodingUsed; }
    bool detached() const { return m_detached; }
    bool gpsRevealed() const { return m_gpsRevealed; }
    void setGpsRevealed(bool reveal);
    Q_INVOKABLE void detach();
    Q_INVOKABLE void openAtPosition(qint64 seconds);
    QString archiveFolder() const { return m_archiveFolder; }
    QString archiveFilter() const { return m_archiveFilter; }
    void setArchiveFilter(const QString &filter);
    QVariantList archiveEntries() const;
    bool archiveTruncated() const { return m_archiveTruncated; }
    bool archiveEncrypted() const { return m_archiveEncrypted; }
    QString archiveError() const { return m_archiveError; }
    QString archiveStatus() const { return m_archiveStatus; }

    // Archive browser actions (Phase 12.4–12.5).
    Q_INVOKABLE void enterArchiveFolder(const QString &path);
    Q_INVOKABLE void upArchiveFolder();
    Q_INVOKABLE bool extractArchiveSelection(const QStringList &memberPaths, const QString &destinationDir);
    Q_INVOKABLE QString previewArchiveMemberText(const QString &memberPath);
    Q_INVOKABLE void unlockArchive(const QString &passphrase);
    Q_INVOKABLE QString stageArchiveMemberForDrag(const QString &memberPath);
    bool readingText() const { return m_readingText; }
    QString type() const;
    QString home() const;

    // Whether `path` names an entry the preview window can open (including
    // dangling symlinks and symlink loops, which show their link status).
    static bool canPreview(const QString &path);
    // Reusable metadata inspector for Properties dialog (images/EXIF, ELF, audio/video).
    static QVariantMap inspectMediaMetadata(const QString &path, const QString &mimeName);

    Q_INVOKABLE void next();
    Q_INVOKABLE void previous();
    // ↑ or ↓: the item above or below in the Stash window's view, or the
    // previous or next file when the preview runs on its own.
    Q_INVOKABLE void stepRow(int direction);
    Q_INVOKABLE void open();
    // Consumes the matching Ctrl+C key release on the preview window when a
    // PdfSelection is focused, so Qt's release handler does not clobber the clipboard.
    Q_INVOKABLE void suppressCopyRelease(QObject *window);

    // Which view shows a type: image, animated, thumbnail, video, audio,
    // pdf, markdown, text, archive, folder or other.
    static QString viewerFor(const QString &mime, bool isDir, const QString &extension = {});
    // Whether `bsdtar -tf` lists an archive of this type; a lone .gz, .xz or .zst isn't one.
    static bool listsArchive(const QString &mime);
    // Whether previews show the file's opening text lines (plain text, code, CSV/TSV).
    static bool readsAsText(const QString &kind, const QString &mime);
    // The first `shown` names in an archive, as bsdtar lists them within
    // five seconds, or a sentence saying it couldn't. Stops early when `stop`
    // returns true (returning empty with `*ok = false`). Waits on bsdtar, so
    // it's called off the UI thread.
    static QString archiveNames(const QString &path, int shown = 500, bool *ok = nullptr,
                                const std::function<bool()> &stop = {});
    // The opening part of a text file, ending at a line when there's more,
    // or nothing when it looks binary. Laying out text takes the UI thread
    // about a third of a millisecond per KB, so the preview reads 128 KB.
    static QString readText(const QString &path, qint64 limit = 128 * 1024, QString *encodingOut = nullptr);
    // The top of a Markdown text up to the line where its tables pass
    // `cells` cells: laid out, each costs the UI thread about as much as a
    // whole line of prose, and a long table froze the preview for seconds.
    static QString markdownOpening(const QString &text, int cells = 600);

signals:
    void changed();
    void detachedChanged();
    void archiveChanged();
    void listed();
    // The item was handed to its app, and the preview has done its part.
    void opened();
    // A line for Stash: the path stepped to, or "step -1" / "step 1".
    void reported(const QString &line);

private:
    enum class Move { Previous, Next, Up, Down };
    void move(Move move);
    void stepped();
    void setIndex(int index, bool report);
    void report(const QString &line);

    Opener m_opener;
    QVector<FolderModel::Entry> m_entries;
    QHash<QString, int> m_pathIndex;
    int m_index = -1;
    QString m_viewer;
    QString m_text;
    QString m_encodingUsed;
    QVariantMap m_metadata;
    QVariantList m_folderBreakdown;
    QVariantMap m_meshData;
    QVariantList m_waveform;
    QVariantList m_videoThumbnails;
    QString m_rawTempPath;
    QString m_diskImageSummary;
    bool m_detached = false;
    bool m_gpsRevealed = false;
    QString m_archiveTempDir;
    QList<ArchiveBrowser::Member> m_archiveMembers;
    QString m_archiveFolder;
    QString m_archiveFilter;
    bool m_archiveTruncated = false;
    bool m_archiveEncrypted = false;
    QString m_archiveError;
    QString m_archiveStatus;
    // The type read from what the shown file holds when its name gave none, for this showing only: a file written since is read again.
    QString m_readType;
    // Where an invalid symlink points, shown in the preview window.
    QString m_linkTarget;
    bool m_readingText = false;
    bool m_showHidden = false;
    QString m_sort = "name";
    bool m_foldersFirst = false;
    quint64 m_generation = 0;
    // Stops an overtaken or orphaned folder listing early.
    std::shared_ptr<std::atomic<quint64>> m_listing = std::make_shared<std::atomic<quint64>>(0);
    // The newest item read in the background; older readings are dropped,
    // or skipped when they haven't started.
    std::shared_ptr<std::atomic<quint64>> m_reading = std::make_shared<std::atomic<quint64>>(0);
    bool m_reporting = false;
    bool m_overStdio = false;
    // Set from a "step" until Stash's "stepped"; the arrows pressed meanwhile
    // are let go.
    bool m_awaitingStep = false;
    quint64 m_step = 0;
    QSocketNotifier *m_stdin = nullptr;
    QByteArray m_pending;
};
