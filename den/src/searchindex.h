#pragma once

#include <QString>
#include <QVariantList>
#include <QVariantMap>

// Everything someone can look for in Settings: the panes, the pages inside
// them, and every section and row on each, read from the QML that draws them so
// the list can't fall behind it. `root` is the folder holding Main.qml and
// qml/, `caps` what this computer has. Each entry is a map with label, detail
// (its sublabel), path (where it is, "Displays › Laptop Screen"), icon,
// iconFont, terms (other words for it), kind (pane, page, section or row), and
// target, which `den open` takes: "pane/page#label".
QVariantList searchEntries(const QString &root, const QVariantMap &caps);

// The entries that match `query`, best first. Every word has to match, at least
// one of them the entry itself rather than the page it is on.
QVariantList searchFor(const QVariantList &entries, const QString &query, int limit = 40);
