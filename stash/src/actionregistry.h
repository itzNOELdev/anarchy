#pragma once

#include <QHash>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// Single authoritative registry for Stash actions, keymap profiles, conflict
// diagnostics, ranked command palette search, and context-menu arrangement
// (Phase 9). Menus, keyboard shortcuts, the command palette and plugins all
// resolve availability, destination scope and confirmation through here.
class ActionRegistry : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString profile READ profile NOTIFY keymapChanged)
    Q_PROPERTY(QVariantList profiles READ profiles CONSTANT)
    Q_PROPERTY(int conflictCount READ conflictCount NOTIFY keymapChanged)
    Q_PROPERTY(int keymapRevision READ keymapRevision NOTIFY keymapChanged)
    Q_PROPERTY(int menuRevision READ menuRevision NOTIFY menuChanged)
    Q_PROPERTY(QVariantList actions READ allActions NOTIFY changed)

public:
    struct Action {
        QString id;
        QString name;
        QString category;
        QStringList synonyms;
        QString icon;
        QString scope; // "window", "pane", "files", "selection", "split", "shelf"
        QStringList defaultShortcuts;
        QString confirmation; // "none", "destructive"
        bool essential = false; // Cannot be hidden in context menus (9.5).
        bool inContextMenu = false;
        QString menuGroup;
    };

    explicit ActionRegistry(QObject *parent = nullptr);

    QString profile() const { return m_profile; }
    QVariantList profiles() const;
    int conflictCount() const { return conflicts().size(); }
    int keymapRevision() const { return m_keymapRevision; }
    int menuRevision() const { return m_menuRevision; }
    QVariantList allActions() const;
    // Live flat list of { id, sequence } pairs for dynamic Shortcut binding in QML.
    Q_INVOKABLE QVariantList activeBindings() const;

    // Context-aware lookup & ranked command palette search (9.1, 9.3).
    // `context` carries flags: choosing, split, inTrash, inView, hasSelection,
    // hasMultiSelection, hasFolder, canPaste, hasOtherDest, hasClosedTabs,
    // tabCount, shelfCount, shelfPinnedCount, hasCurrent, currentIsDir, canBack, canForward.
    Q_INVOKABLE QVariantMap evaluate(const QString &actionId, const QVariantMap &context) const;
    Q_INVOKABLE QVariantList search(const QString &query, const QVariantMap &context = {}) const;
    Q_INVOKABLE bool trigger(const QString &actionId, const QVariantMap &context = {});

    // Keymap profiles, multi-bindings, unbinding, diff preview and conflict diagnostics (9.4).
    Q_INVOKABLE QStringList shortcutsFor(const QString &actionId) const;
    Q_INVOKABLE QString primaryShortcut(const QString &actionId) const;
    Q_INVOKABLE QStringList profileShortcuts(const QString &profileId, const QString &actionId) const;
    Q_INVOKABLE QVariantList previewProfile(const QString &profileId) const;
    Q_INVOKABLE bool applyProfile(const QString &profileId);
    Q_INVOKABLE bool setShortcuts(const QString &actionId, const QStringList &sequences);
    Q_INVOKABLE bool addShortcut(const QString &actionId, const QString &sequence);
    Q_INVOKABLE bool removeShortcut(const QString &actionId, const QString &sequence);
    Q_INVOKABLE bool clearShortcuts(const QString &actionId);
    Q_INVOKABLE bool resetActionShortcuts(const QString &actionId);
    Q_INVOKABLE void resetKeymap();
    Q_INVOKABLE QVariantList conflicts() const;
    Q_INVOKABLE static QString normalizeSequence(const QString &seq);
    Q_INVOKABLE static bool isSingleLetterShortcut(const QString &seq);

    // Context menu arrangement (9.5): reorder, hide optional items, reset.
    Q_INVOKABLE QVariantList menuLayout() const;
    Q_INVOKABLE bool isMenuItemVisible(const QString &actionId) const;
    Q_INVOKABLE bool setMenuItemVisible(const QString &actionId, bool visible);
    Q_INVOKABLE bool moveMenuItem(const QString &actionId, int delta);
    Q_INVOKABLE void resetMenuLayout();
    Q_INVOKABLE void resetAll();

    // Persistence (versioned atomic JSON, overridable for isolated tests).
    static void setKeymapFile(const QString &file);
    static void setMenuFile(const QString &file);
    static QString keymapFilePath();
    static QString menuFilePath();
    bool saveKeymap() const;
    bool loadKeymap();
    bool saveMenu() const;
    bool loadMenu();

    // Matches `query` against a registered action; returns rank > 0 on match.
    static int matchScore(const Action &action, const QString &query);

signals:
    void invoked(const QString &actionId, const QVariantMap &context);
    void keymapChanged();
    void menuChanged();
    void changed();

private:
    void registerDefaults();
    const Action *findAction(const QString &id) const;
    static bool scopesOverlap(const QString &a, const QString &b);
    QString availabilityReason(const Action &action, const QVariantMap &context) const;
    QHash<QString, QStringList> profileOverrides(const QString &profileId) const;
    QVariantMap toMap(const Action &action, const QVariantMap &context) const;

    QList<Action> m_actions;
    QString m_profile = QStringLiteral("anarchy");
    QHash<QString, QStringList> m_overrides; // actionId -> explicit shortcuts (empty list = unbound)
    QStringList m_menuOrder;
    QHash<QString, bool> m_menuHidden;
    int m_keymapRevision = 0;
    int m_menuRevision = 0;

    static inline QString s_keymapFile;
    static inline QString s_menuFile;
};
