#pragma once

#include <QHash>
#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// Persisted sidebar customization, rich bookmarks, per-folder view overrides,
// and safe local per-item icon/color overrides (Phase 11).
// Stored atomically at GenericConfigLocation/stash/sidebar.json.
class SidebarConfig : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList customSections READ customSections NOTIFY changed)
    Q_PROPERTY(QStringList hiddenDefaults READ hiddenDefaults NOTIFY changed)
    Q_PROPERTY(QVariantMap itemStyles READ itemStyles NOTIFY changed)
    Q_PROPERTY(int revision READ revision NOTIFY changed)

public:
    struct Bookmark {
        QString id;
        QString kind; // "folder", "file", "search", "tag", "network"
        QString target;
        QString label;
    };
    struct Section {
        QString id;
        QString title;
        bool collapsed = false;
        bool hidden = false;
        QList<Bookmark> items;
    };
    struct FolderPref {
        QString viewMode; // "" = inherit
        qreal zoom = 0.0; // 0 = inherit
        QString density;  // "" = inherit
    };

    explicit SidebarConfig(QObject *parent = nullptr);

    QVariantList customSections() const;
    QStringList hiddenDefaults() const { return m_hiddenDefaults; }
    QVariantMap itemStyles() const;
    int revision() const { return m_revision; }

    // Default section visibility: "home", "pinned", "views", "devices", "smartFolders", "tags".
    Q_INVOKABLE bool isDefaultVisible(const QString &sectionId) const;
    Q_INVOKABLE void setDefaultVisible(const QString &sectionId, bool visible);
    Q_INVOKABLE void restoreAllDefaults();

    // Custom sections (removing a section never touches real files).
    Q_INVOKABLE QString createSection(const QString &title);
    Q_INVOKABLE bool renameSection(const QString &sectionId, const QString &title);
    Q_INVOKABLE bool setSectionCollapsed(const QString &sectionId, bool collapsed);
    Q_INVOKABLE bool setSectionHidden(const QString &sectionId, bool hidden);
    Q_INVOKABLE bool moveSection(const QString &sectionId, int delta);
    Q_INVOKABLE bool removeSection(const QString &sectionId, bool moveBookmarksToPinned = false,
                                   QStringList *movedPathsOut = nullptr);
    Q_INVOKABLE QStringList removeSectionAndReturnPaths(const QString &sectionId, bool moveBookmarksToPinned);

    // Rich bookmarks inside custom sections.
    Q_INVOKABLE QString addBookmark(const QString &sectionId, const QString &kind,
                                    const QString &target, const QString &label = {});
    Q_INVOKABLE bool renameBookmark(const QString &sectionId, const QString &bookmarkId, const QString &label);
    Q_INVOKABLE bool removeBookmark(const QString &sectionId, const QString &bookmarkId);
    Q_INVOKABLE bool moveBookmark(const QString &fromSectionId, const QString &bookmarkId, const QString &toSectionId);

    // Display label override for any place/path in the sidebar.
    Q_INVOKABLE void setLabelOverride(const QString &target, const QString &label);
    Q_INVOKABLE QString labelOverride(const QString &target) const;

    // Safe local per-item icon/folder color overrides (never remote URLs!).
    Q_INVOKABLE bool setItemStyle(const QString &path, const QString &colorToken, const QString &icon = {});
    Q_INVOKABLE QVariantMap itemStyle(const QString &path) const;
    Q_INVOKABLE void clearItemStyle(const QString &path);
    static bool isSafeIconRef(const QString &icon);
    static bool isSafeColorToken(const QString &color);

    // Per-folder view overrides (explicit folder > active default > global default).
    Q_INVOKABLE void setFolderView(const QString &path, const QString &viewMode, qreal zoom = 0.0,
                                   const QString &density = {});
    Q_INVOKABLE QVariantMap folderView(const QString &path) const;
    Q_INVOKABLE QVariantMap resolveFolderView(const QString &path, const QString &globalViewMode,
                                              qreal globalZoom, const QString &globalDensity) const;
    Q_INVOKABLE void clearFolderView(const QString &path);
    Q_INVOKABLE void resetAllFolderViews();

    static void setConfigFile(const QString &file);
    static QString configFilePath();
    bool save() const;
    bool load();

signals:
    void changed();

private:
    int indexOfSection(const QString &id) const;
    void bump();

    QList<Section> m_sections;
    QStringList m_hiddenDefaults;
    QHash<QString, QString> m_labels;
    QHash<QString, QVariantMap> m_itemStyles;
    QHash<QString, FolderPref> m_folderViews;
    int m_revision = 0;
    static inline QString s_file;
};
