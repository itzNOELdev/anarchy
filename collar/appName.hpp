#pragma once

#include <string>

#include "iconMatch.hpp"

// The Name of the desktop entry whose StartupWMClass, or else whose file name,
// matches a window class, or failing both, of the web app entry whose window is
// on the same host as a web app's. Empty when no entry claims the class.
std::string reynardAppName(const std::string& windowClass);

// The icon file of the desktop entry that claims a window class, or of an icon
// named after the class when no entry does, as the Reynard shell's dock and
// menu find it. An entry's X-Reynard-Titlebar-Icon is used ahead of its Icon
// when it names an icon that is installed. Unclaimed Reynard windows fall back
// to the Reynard icon.
// Empty when there is none.
std::string reynardAppIcon(const std::string& windowClass);

// The theme to draw a window class's icon in, for an app whose icon is to be
// matched to the icon set, and null to draw the icon as it is. That is every
// app while matching is off, and always an app no entry claims, one the set
// draws itself, and one the user left alone.
const IconMatch::STheme* reynardAppIconTheme(const std::string& windowClass);

// Drops the cached desktop entries and resolved icon paths so the next lookup
// picks up icon set or entry changes after a config reload.
void reynardAppCacheInvalidate();
