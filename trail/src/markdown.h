#pragma once

#include <QString>
#include <QVariantList>

// The Markdown the manual is written in, as a flat list of blocks for the
// window to lay out. Each block is a map with a "type":
//   heading  level, html, anchor
//   text     html
//   item     html, marker ("" for a bullet, "3." for a number), depth
//   quote    html
//   code     code
//   image    source, alt
//   table    header and rows of html cells, and each column's "longest" cell
//            and "word", in characters, to share the width out by
//   rule
// The html uses only <b>, <i>, <code>, <a href> and <img src>, which the
// window colors from the theme.
namespace Markdown {

QVariantList blocks(const QString &markdown);
QString inlineHtml(const QString &text);
// What a reader sees of that html.
QString plain(const QString &html);
// A heading's anchor, as GitHub makes it.
QString slug(const QString &heading);

} // namespace Markdown
