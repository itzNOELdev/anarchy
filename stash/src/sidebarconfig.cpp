#include "sidebarconfig.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>

static QString newId() {
    return QUuid::createUuid().toString(QUuid::WithoutBraces);
}

SidebarConfig::SidebarConfig(QObject *parent) : QObject(parent) {}

void SidebarConfig::setConfigFile(const QString &file) {
    s_file = file;
}

QString SidebarConfig::configFilePath() {
    if (!s_file.isEmpty())
        return s_file;
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return base + QStringLiteral("/stash/sidebar.json");
}

void SidebarConfig::bump() {
    ++m_revision;
    save();
    emit changed();
}

int SidebarConfig::indexOfSection(const QString &id) const {
    for (int i = 0; i < m_sections.size(); ++i)
        if (m_sections.at(i).id == id)
            return i;
    return -1;
}

QVariantList SidebarConfig::customSections() const {
    QVariantList out;
    for (const auto &s : m_sections) {
        QVariantList items;
        for (const auto &b : s.items) {
            items.append(QVariantMap{
                {QStringLiteral("id"), b.id},
                {QStringLiteral("kind"), b.kind},
                {QStringLiteral("target"), b.target},
                {QStringLiteral("label"), b.label},
            });
        }
        out.append(QVariantMap{
            {QStringLiteral("id"), s.id},
            {QStringLiteral("title"), s.title},
            {QStringLiteral("collapsed"), s.collapsed},
            {QStringLiteral("hidden"), s.hidden},
            {QStringLiteral("items"), items},
        });
    }
    return out;
}

QVariantMap SidebarConfig::itemStyles() const {
    QVariantMap out;
    for (auto it = m_itemStyles.cbegin(); it != m_itemStyles.cend(); ++it)
        out.insert(it.key(), it.value());
    return out;
}

bool SidebarConfig::isDefaultVisible(const QString &sectionId) const {
    return !m_hiddenDefaults.contains(sectionId);
}

void SidebarConfig::setDefaultVisible(const QString &sectionId, bool visible) {
    if (sectionId.isEmpty())
        return;
    const bool currentlyVisible = !m_hiddenDefaults.contains(sectionId);
    if (currentlyVisible == visible)
        return;
    if (visible)
        m_hiddenDefaults.removeAll(sectionId);
    else
        m_hiddenDefaults.append(sectionId);
    bump();
}

void SidebarConfig::restoreAllDefaults() {
    if (m_hiddenDefaults.isEmpty())
        return;
    m_hiddenDefaults.clear();
    bump();
}

QString SidebarConfig::createSection(const QString &title) {
    const QString trimmed = title.trimmed();
    if (trimmed.isEmpty())
        return {};
    Section s;
    s.id = newId();
    s.title = trimmed;
    m_sections.append(s);
    bump();
    return s.id;
}

bool SidebarConfig::renameSection(const QString &sectionId, const QString &title) {
    const int idx = indexOfSection(sectionId);
    const QString trimmed = title.trimmed();
    if (idx < 0 || trimmed.isEmpty())
        return false;
    m_sections[idx].title = trimmed;
    bump();
    return true;
}

bool SidebarConfig::setSectionCollapsed(const QString &sectionId, bool collapsed) {
    const int idx = indexOfSection(sectionId);
    if (idx < 0 || m_sections[idx].collapsed == collapsed)
        return false;
    m_sections[idx].collapsed = collapsed;
    bump();
    return true;
}

bool SidebarConfig::setSectionHidden(const QString &sectionId, bool hidden) {
    const int idx = indexOfSection(sectionId);
    if (idx < 0 || m_sections[idx].hidden == hidden)
        return false;
    m_sections[idx].hidden = hidden;
    bump();
    return true;
}

bool SidebarConfig::moveSection(const QString &sectionId, int delta) {
    const int idx = indexOfSection(sectionId);
    if (idx < 0 || delta == 0)
        return false;
    const int to = qBound(0, idx + delta, int(m_sections.size()) - 1);
    if (to == idx)
        return false;
    m_sections.move(idx, to);
    bump();
    return true;
}

bool SidebarConfig::removeSection(const QString &sectionId, bool moveBookmarksToPinned,
                                  QStringList *movedPathsOut) {
    const int idx = indexOfSection(sectionId);
    if (idx < 0)
        return false;
    if (moveBookmarksToPinned && movedPathsOut) {
        for (const auto &b : m_sections.at(idx).items)
            if (b.kind == QLatin1String("folder") && b.target.startsWith('/'))
                movedPathsOut->append(b.target);
    }
    m_sections.removeAt(idx);
    bump();
    return true;
}

QStringList SidebarConfig::removeSectionAndReturnPaths(const QString &sectionId, bool moveBookmarksToPinned) {
    QStringList moved;
    removeSection(sectionId, moveBookmarksToPinned, &moved);
    return moved;
}

QString SidebarConfig::addBookmark(const QString &sectionId, const QString &kind,
                                   const QString &target, const QString &label) {
    const int idx = indexOfSection(sectionId);
    const QString t = target.trimmed();
    if (idx < 0 || t.isEmpty())
        return {};
    static const QStringList validKinds = {
        QStringLiteral("folder"), QStringLiteral("file"), QStringLiteral("search"),
        QStringLiteral("tag"), QStringLiteral("network")
    };
    const QString k = validKinds.contains(kind) ? kind : QStringLiteral("folder");
    // Refuse javascript:/data:/http:/https: remote targets.
    if (k != QLatin1String("network") && (t.contains(QStringLiteral("://"))))
        return {};
    Bookmark b;
    b.id = newId();
    b.kind = k;
    b.target = t;
    b.label = label.trimmed().isEmpty() ? QFileInfo(t).fileName() : label.trimmed();
    if (b.label.isEmpty())
        b.label = t;
    m_sections[idx].items.append(b);
    bump();
    return b.id;
}

bool SidebarConfig::renameBookmark(const QString &sectionId, const QString &bookmarkId, const QString &label) {
    const int idx = indexOfSection(sectionId);
    const QString trimmed = label.trimmed();
    if (idx < 0 || trimmed.isEmpty())
        return false;
    for (auto &b : m_sections[idx].items) {
        if (b.id == bookmarkId) {
            b.label = trimmed;
            bump();
            return true;
        }
    }
    return false;
}

bool SidebarConfig::removeBookmark(const QString &sectionId, const QString &bookmarkId) {
    const int idx = indexOfSection(sectionId);
    if (idx < 0)
        return false;
    auto &items = m_sections[idx].items;
    for (int i = 0; i < items.size(); ++i) {
        if (items.at(i).id == bookmarkId) {
            items.removeAt(i);
            bump();
            return true;
        }
    }
    return false;
}

bool SidebarConfig::moveBookmark(const QString &fromSectionId, const QString &bookmarkId,
                                 const QString &toSectionId) {
    const int fromIdx = indexOfSection(fromSectionId);
    const int toIdx = indexOfSection(toSectionId);
    if (fromIdx < 0 || toIdx < 0 || fromIdx == toIdx)
        return false;
    auto &fromItems = m_sections[fromIdx].items;
    for (int i = 0; i < fromItems.size(); ++i) {
        if (fromItems.at(i).id == bookmarkId) {
            m_sections[toIdx].items.append(fromItems.takeAt(i));
            bump();
            return true;
        }
    }
    return false;
}

void SidebarConfig::setLabelOverride(const QString &target, const QString &label) {
    if (target.isEmpty())
        return;
    const QString trimmed = label.trimmed();
    if (trimmed.isEmpty())
        m_labels.remove(target);
    else
        m_labels.insert(target, trimmed);
    bump();
}

QString SidebarConfig::labelOverride(const QString &target) const {
    return m_labels.value(target);
}

bool SidebarConfig::isSafeColorToken(const QString &color) {
    if (color.isEmpty())
        return true;
    static const QStringList tokens = {
        QStringLiteral("red"), QStringLiteral("orange"), QStringLiteral("yellow"),
        QStringLiteral("green"), QStringLiteral("cyan"), QStringLiteral("blue"),
        QStringLiteral("magenta"), QStringLiteral("accent")
    };
    if (tokens.contains(color.toLower()))
        return true;
    static const QRegularExpression hexRe(QStringLiteral("^#[0-9a-fA-F]{6}$"));
    return hexRe.match(color).hasMatch();
}

bool SidebarConfig::isSafeIconRef(const QString &icon) {
    if (icon.isEmpty())
        return true;
    // Reject remote URLs, data URIs, and traversal segments.
    const QString lower = icon.toLower();
    if (lower.contains(QStringLiteral("://")) || lower.startsWith(QStringLiteral("data:"))
        || icon.contains(QStringLiteral("..")))
        return false;
    if (icon.startsWith('/')) {
        const QFileInfo fi(icon);
        return fi.isFile() && (lower.endsWith(QStringLiteral(".svg"))
                               || lower.endsWith(QStringLiteral(".png"))
                               || lower.endsWith(QStringLiteral(".webp")));
    }
    static const QRegularExpression glyphRe(QStringLiteral("^[a-z0-9_-]{1,32}$"));
    return glyphRe.match(lower).hasMatch();
}

bool SidebarConfig::setItemStyle(const QString &path, const QString &colorToken, const QString &icon) {
    if (path.isEmpty() || !isSafeColorToken(colorToken) || !isSafeIconRef(icon))
        return false;
    if (colorToken.isEmpty() && icon.isEmpty()) {
        m_itemStyles.remove(path);
    } else {
        m_itemStyles.insert(path, QVariantMap{
            {QStringLiteral("color"), colorToken},
            {QStringLiteral("icon"), icon},
        });
    }
    bump();
    return true;
}

QVariantMap SidebarConfig::itemStyle(const QString &path) const {
    return m_itemStyles.value(path);
}

void SidebarConfig::clearItemStyle(const QString &path) {
    if (m_itemStyles.remove(path) > 0)
        bump();
}

void SidebarConfig::setFolderView(const QString &path, const QString &viewMode, qreal zoom,
                                  const QString &density) {
    if (path.isEmpty())
        return;
    const QString clean = QDir::cleanPath(path);
    FolderPref p;
    if (viewMode == QLatin1String("columns") || viewMode == QLatin1String("list") || viewMode == QLatin1String("grid"))
        p.viewMode = viewMode;
    if (zoom >= 0.5 && zoom <= 2.5)
        p.zoom = zoom;
    if (density == QLatin1String("compact") || density == QLatin1String("standard") || density == QLatin1String("comfortable"))
        p.density = density;
    if (p.viewMode.isEmpty() && p.zoom == 0.0 && p.density.isEmpty())
        m_folderViews.remove(clean);
    else
        m_folderViews.insert(clean, p);
    bump();
}

QVariantMap SidebarConfig::folderView(const QString &path) const {
    const auto it = m_folderViews.constFind(QDir::cleanPath(path));
    if (it == m_folderViews.cend())
        return {};
    return {
        {QStringLiteral("viewMode"), it->viewMode},
        {QStringLiteral("zoom"), it->zoom},
        {QStringLiteral("density"), it->density},
    };
}

QVariantMap SidebarConfig::resolveFolderView(const QString &path, const QString &globalViewMode,
                                             qreal globalZoom, const QString &globalDensity) const {
    const auto it = m_folderViews.constFind(QDir::cleanPath(path));
    const QString vm = (it != m_folderViews.cend() && !it->viewMode.isEmpty()) ? it->viewMode : globalViewMode;
    const qreal zm = (it != m_folderViews.cend() && it->zoom > 0.0) ? it->zoom : globalZoom;
    const QString dn = (it != m_folderViews.cend() && !it->density.isEmpty()) ? it->density : globalDensity;
    return {
        {QStringLiteral("viewMode"), vm},
        {QStringLiteral("zoom"), zm},
        {QStringLiteral("density"), dn},
        {QStringLiteral("hasOverride"), it != m_folderViews.cend()},
    };
}

void SidebarConfig::clearFolderView(const QString &path) {
    if (m_folderViews.remove(QDir::cleanPath(path)) > 0)
        bump();
}

void SidebarConfig::resetAllFolderViews() {
    if (m_folderViews.isEmpty())
        return;
    m_folderViews.clear();
    bump();
}

bool SidebarConfig::save() const {
    const QString path = configFilePath();
    if (!QDir().mkpath(QFileInfo(path).absolutePath()))
        return false;
    QJsonObject root;
    root.insert(QStringLiteral("version"), 1);

    QJsonArray sectionsArr;
    for (const auto &s : m_sections) {
        QJsonArray itemsArr;
        for (const auto &b : s.items) {
            itemsArr.append(QJsonObject{
                {QStringLiteral("id"), b.id},
                {QStringLiteral("kind"), b.kind},
                {QStringLiteral("target"), b.target},
                {QStringLiteral("label"), b.label},
            });
        }
        sectionsArr.append(QJsonObject{
            {QStringLiteral("id"), s.id},
            {QStringLiteral("title"), s.title},
            {QStringLiteral("collapsed"), s.collapsed},
            {QStringLiteral("hidden"), s.hidden},
            {QStringLiteral("items"), itemsArr},
        });
    }
    root.insert(QStringLiteral("sections"), sectionsArr);
    root.insert(QStringLiteral("hiddenDefaults"), QJsonArray::fromStringList(m_hiddenDefaults));

    QJsonObject labelsObj;
    for (auto it = m_labels.cbegin(); it != m_labels.cend(); ++it)
        labelsObj.insert(it.key(), it.value());
    root.insert(QStringLiteral("labels"), labelsObj);

    QJsonObject stylesObj;
    for (auto it = m_itemStyles.cbegin(); it != m_itemStyles.cend(); ++it)
        stylesObj.insert(it.key(), QJsonObject::fromVariantMap(it.value()));
    root.insert(QStringLiteral("itemStyles"), stylesObj);

    QJsonObject viewsObj;
    for (auto it = m_folderViews.cbegin(); it != m_folderViews.cend(); ++it) {
        viewsObj.insert(it.key(), QJsonObject{
            {QStringLiteral("viewMode"), it->viewMode},
            {QStringLiteral("zoom"), it->zoom},
            {QStringLiteral("density"), it->density},
        });
    }
    root.insert(QStringLiteral("folderViews"), viewsObj);

    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly))
        return false;
    file.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
    return file.commit();
}

bool SidebarConfig::load() {
    m_sections.clear();
    m_hiddenDefaults.clear();
    m_labels.clear();
    m_itemStyles.clear();
    m_folderViews.clear();

    QFile file(configFilePath());
    if (!file.open(QIODevice::ReadOnly))
        return false;
    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return false;
    const QJsonObject root = doc.object();

    for (const QJsonValue &sv : root.value(QStringLiteral("sections")).toArray()) {
        const QJsonObject so = sv.toObject();
        Section s;
        s.id = so.value(QStringLiteral("id")).toString();
        s.title = so.value(QStringLiteral("title")).toString();
        if (s.id.isEmpty() || s.title.isEmpty())
            continue;
        s.collapsed = so.value(QStringLiteral("collapsed")).toBool();
        s.hidden = so.value(QStringLiteral("hidden")).toBool();
        for (const QJsonValue &bv : so.value(QStringLiteral("items")).toArray()) {
            const QJsonObject bo = bv.toObject();
            Bookmark b;
            b.id = bo.value(QStringLiteral("id")).toString();
            b.kind = bo.value(QStringLiteral("kind")).toString();
            b.target = bo.value(QStringLiteral("target")).toString();
            b.label = bo.value(QStringLiteral("label")).toString();
            if (!b.id.isEmpty() && !b.target.isEmpty())
                s.items.append(b);
        }
        m_sections.append(s);
    }
    for (const QJsonValue &v : root.value(QStringLiteral("hiddenDefaults")).toArray()) {
        const QString id = v.toString();
        if (!id.isEmpty())
            m_hiddenDefaults.append(id);
    }
    const QJsonObject labelsObj = root.value(QStringLiteral("labels")).toObject();
    for (auto it = labelsObj.begin(); it != labelsObj.end(); ++it)
        if (!it.value().toString().isEmpty())
            m_labels.insert(it.key(), it.value().toString());

    const QJsonObject stylesObj = root.value(QStringLiteral("itemStyles")).toObject();
    for (auto it = stylesObj.begin(); it != stylesObj.end(); ++it) {
        const QJsonObject o = it.value().toObject();
        const QString c = o.value(QStringLiteral("color")).toString();
        const QString ic = o.value(QStringLiteral("icon")).toString();
        if (isSafeColorToken(c) && isSafeIconRef(ic))
            m_itemStyles.insert(it.key(), QVariantMap{{QStringLiteral("color"), c}, {QStringLiteral("icon"), ic}});
    }

    const QJsonObject viewsObj = root.value(QStringLiteral("folderViews")).toObject();
    for (auto it = viewsObj.begin(); it != viewsObj.end(); ++it) {
        const QJsonObject o = it.value().toObject();
        FolderPref p;
        p.viewMode = o.value(QStringLiteral("viewMode")).toString();
        p.zoom = o.value(QStringLiteral("zoom")).toDouble();
        p.density = o.value(QStringLiteral("density")).toString();
        if (!p.viewMode.isEmpty() || p.zoom > 0.0 || !p.density.isEmpty())
            m_folderViews.insert(it.key(), p);
    }

    ++m_revision;
    emit changed();
    return true;
}
