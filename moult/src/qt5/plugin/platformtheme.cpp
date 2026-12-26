/*
 * Copyright (c) 2020-2025, Ilya Kotov <forkotov02@ya.ru>
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions are
 * met:
 *
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 *
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in
 *    the documentation and/or other materials provided with the
 *    distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
 * "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
 * LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
 * A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
 * HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
 * SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
 * LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
 * DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
 * THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
 * (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
 * OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 */

#include <utility>

#include <qapplication.h>
#include <qbrush.h>
#include <qcoreapplication.h>
#include <qcoreevent.h>
#include <qdir.h>
#include <qfile.h>
#include <qfileinfo.h>
#include <qfont.h>
#include <qguiapplication.h>
#include <qicon.h>
#include <qloggingcategory.h>
#include <qmimedatabase.h>
#include <qmimetype.h>
#include <qnamespace.h>
#include <qobject.h>
#include <qobjectdefs.h>
#include <qpalette.h>
#include <qrgb.h>
#include <qstandardpaths.h>
#include <qstring.h>
#include <qstringlist.h>
#include <qstyle.h>
#include <qstylefactory.h>
#include <qvariant.h>
#include <qwidget.h>
#include <qwindow.h>
#ifdef QT_QUICKCONTROLS2_LIB
#include <qquickitem.h>
#include <qquickstyle.h>
#include <qquickwindow.h>
#endif

#include <kiconengine.h>
#include <kiconloader.h>
#include <private/qgenericunixthemes_p.h>
#include <private/qiconloader_p.h>
#include <qcontainerfwd.h>
#include <qglobal.h>
#include <qpa/qplatformtheme.h>
#include <qpa/qplatformthemefactory_p.h>
#include <qpa/qwindowsysteminterface.h>

#include "common.hpp"
#include "config/configmanager.hpp"
#include "dbus/configwatcher.hpp"
#include "platformtheme.hpp"

// QT_QPA_PLATFORMTHEME=qtengine

PlatformTheme::PlatformTheme()
    : mFixedFont(*this->QGenericUnixTheme::font(QPlatformTheme::FixedFont))
    , mFont(*this->QGenericUnixTheme::font(QPlatformTheme::SystemFont)) {
	if (QGuiApplication::desktopSettingsAware()) {
		this->applySettings();

		QMetaObject::invokeMethod(this, &PlatformTheme::applySettings, Qt::QueuedConnection);

		const auto& cfg = configManager();

		// must be applied before Q_COREAPP_STARTUP_FUNCTION execution
		const QString colorScheme = cfg.colorScheme;
		qApp->setProperty("KDE_COLOR_SCHEME_PATH", colorScheme);

#if defined QT_WIDGETS_LIB && defined QT_QUICKCONTROLS2_LIB
		if (!cfg.quickStyle.isEmpty()) {
			QQuickStyle::setStyle(cfg.quickStyle.toLatin1());

			qCDebug(logPlatformTheme) << "Loading QtQuick style:" << cfg.quickStyle;
		}
#endif
	}

	this->loadDialogTheme();

	QCoreApplication::instance()->installEventFilter(this);

	QMetaObject::invokeMethod(
	    this,
	    [this]() {
		    auto& watcher = ConfigWatcher::instance();
		    connect(&watcher, &ConfigWatcher::configChanged, this, &PlatformTheme::onConfigChanged);
	    },
	    Qt::QueuedConnection
	);
}

const QPalette* PlatformTheme::palette(QPlatformTheme::Palette type) const {
	if (type == QPlatformTheme::SystemPalette && this->mPalette) return &*this->mPalette;
	return this->QGenericUnixTheme::palette(type);
}

const QFont* PlatformTheme::font(QPlatformTheme::Font type) const {
	if (type == QPlatformTheme::FixedFont) return &this->mFixedFont;
	return &this->mFont;
}

QStringList PlatformTheme::iconPaths() {
	QStringList paths = {QDir::homePath() + QString::fromLatin1("/.icons")};

	for (const QString& p: QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation)) {
		paths << (p + QString::fromLatin1("/icons"));
	}

	// remove invalid
	QStringList valid;
	valid.reserve(paths.size());
	for (const QString& p: std::as_const(paths)) {
		if (valid.contains(p)) continue;
		if (QDir(p).exists()) valid << p;
	}

	return valid;
}

// Icon sets come as a light and a "-dark" half, and only one shows up on the
// colors in use, so the half the config names is swapped for the other to match.
QString PlatformTheme::matchingIconTheme(const QString& name, const QPalette& palette) {
	static const QString suffix = QStringLiteral("-dark");

	QString base = name;
	if (base.endsWith(suffix, Qt::CaseInsensitive)) base.chop(suffix.size());

	const bool dark = qGray(palette.window().color().rgb()) < 192;
	const QStringList candidates =
	    dark ? QStringList {base + suffix, base + QStringLiteral("-Dark")} : QStringList {base};

	for (const QString& candidate: candidates) {
		for (const QString& path: iconPaths()) {
			if (QFile::exists(path + QLatin1Char('/') + candidate + QStringLiteral("/index.theme"))) return candidate;
		}
	}

	return name;
}

QVariant PlatformTheme::themeHint(QPlatformTheme::ThemeHint hint) const {
	const auto& cfg = configManager();

	switch (hint) {
	case QPlatformTheme::CursorFlashTime: return cfg.cursorFlashTime;
	case QPlatformTheme::MouseDoubleClickInterval: return cfg.mouseDoubleClickInterval;
	case QPlatformTheme::ToolButtonStyle: return cfg.toolButtonStyle;
	case QPlatformTheme::SystemIconThemeName: return this->mIconThemeName;
	case QPlatformTheme::StyleNames: return {QString::fromLatin1("qtengine")};
	case QPlatformTheme::IconThemeSearchPaths: return iconPaths();
	case QPlatformTheme::DialogButtonBoxLayout: return cfg.dialogButtonBoxLayout;
	case QPlatformTheme::KeyboardScheme: return cfg.keyboardScheme;
	case QPlatformTheme::UiEffects: return cfg.uiEffects;
	case QPlatformTheme::WheelScrollLines: return cfg.wheelScrollLines;
	case QPlatformTheme::ShowShortcutsInContextMenus: return cfg.shortcutsForContextMenus;
	default: return this->QGenericUnixTheme::themeHint(hint);
	}
}

QIcon PlatformTheme::fileIcon(
    const QFileInfo& fileInfo,
    QPlatformTheme::IconOptions iconOptions
) const {
	if ((iconOptions & QPlatformTheme::DontUseCustomDirectoryIcons) && fileInfo.isDir())
		return QIcon::fromTheme(QLatin1String("inode-directory"));

	const QMimeDatabase db;
	const QMimeType type = db.mimeTypeForFile(fileInfo);
	return QIcon::fromTheme(type.iconName());
}

QIconEngine* PlatformTheme::createIconEngine(const QString& iconName) const {
	return new KIconEngine(iconName, KIconLoader::global());
}

bool PlatformTheme::usePlatformNativeDialog(DialogType type) const {
	if (this->mDialogTheme) return this->mDialogTheme->usePlatformNativeDialog(type);
	return this->QGenericUnixTheme::usePlatformNativeDialog(type);
}

QPlatformDialogHelper* PlatformTheme::createPlatformDialogHelper(DialogType type) const {
	if (this->mDialogTheme) return this->mDialogTheme->createPlatformDialogHelper(type);
	return this->QGenericUnixTheme::createPlatformDialogHelper(type);
}

void PlatformTheme::loadDialogTheme() {
	const QString name = configManager().dialogTheme;
	if (name == this->mDialogThemeName) return;

	this->mDialogThemeName = name;
	this->mDialogTheme.reset();

	if (name.isEmpty()) return;

	const bool isQtEngine = name.compare(QLatin1String("qtengine"), Qt::CaseInsensitive) == 0;
	const bool isPortalBackend =
	    QCoreApplication::applicationName().startsWith(QLatin1String("xdg-desktop-portal"));

	if (isQtEngine || isPortalBackend) return;

	this->mDialogTheme.reset(QPlatformThemeFactory::create(name));

	if (!this->mDialogTheme) {
		qCWarning(logPlatformTheme) << "Failed to load dialog theme" << name;
		return;
	}

	qCDebug(logPlatformTheme) << "Using dialogs from" << name;
}

#ifdef QT_QUICKCONTROLS2_LIB
// Qt Quick loads an icon when it gets its name, and not again for a new icon theme
static void reloadQuickIcons(QQuickItem* item) {
	if (item->inherits("QQuickIconImage")) {
		const QVariant name = item->property("name");
		if (!name.toString().isEmpty()) {
			item->setProperty("name", QString());
			item->setProperty("name", name);
		}
	}

	const QList<QQuickItem*> children = item->childItems();
	for (QQuickItem* child: children) reloadQuickIcons(child);
}
#endif

// In Qt 5 each ApplicationWindow keeps the palette it started with. The colors
// the app chose itself are the ones that differ from the previous palette, but
// for the button text, which Fusion sets from a light and a dark pair of its own.
static bool isFusionButtonText(QPalette::ColorRole role, const QBrush& brush) {
	if (role != QPalette::ButtonText) return false;
	const QRgb color = brush.color().rgb();
	return color == 0xffe7e7e7 || color == 0xff777777 || color == 0xff252525 || color == 0xffb6b6b6;
}

static void recolorQuickWindows(const QPalette& previous, const QPalette& next) {
	const QWindowList windows = QGuiApplication::allWindows();
	for (QWindow* window: windows) {
		const QVariant value = window->property("palette");
		if (value.userType() != QMetaType::QPalette) continue;

		auto palette = value.value<QPalette>();
		for (int g = 0; g < QPalette::NColorGroups; g++) {
			const auto group = static_cast<QPalette::ColorGroup>(g);
			for (int r = 0; r < QPalette::NColorRoles; r++) {
				const auto role = static_cast<QPalette::ColorRole>(r);
				const QBrush& brush = palette.brush(group, role);
				if (brush == previous.brush(group, role) || isFusionButtonText(role, brush))
					palette.setBrush(group, role, next.brush(group, role));
			}
		}
		window->setProperty("palette", palette);
	}
}

void PlatformTheme::applySettings() {
	if (!QGuiApplication::desktopSettingsAware()) {
		this->mUpdate = true;
		return;
	}

	const auto& cfg = configManager();

	this->mFont = QFont(cfg.font, cfg.fontSize, cfg.fontWeight);
	this->mFixedFont = QFont(cfg.fontFixed, cfg.fontFixedSize, cfg.fontFixedWeight);
	const std::optional<QPalette> previousPalette = this->mPalette;
	if (cfg.colorScheme.isEmpty()) this->mPalette.reset();
	else this->mPalette = Style::loadColorScheme(cfg.colorScheme);

	const QString previousIconTheme = this->mIconThemeName;
	this->mIconThemeName =
	    this->mPalette ? matchingIconTheme(cfg.iconTheme, *this->mPalette) : cfg.iconTheme;

	QCoreApplication::setAttribute(Qt::AA_DontShowIconsInMenus, !cfg.menusHaveIcons);

	if (!cfg.colorScheme.isEmpty()) {
		qApp->setProperty("KDE_COLOR_SCHEME_PATH", cfg.colorScheme);

		// qt won't notify for an unchanged path, so poke styles like darkly to reload anyway
		QDynamicPropertyChangeEvent event("KDE_COLOR_SCHEME_PATH");
		QCoreApplication::sendEvent(qApp, &event);
	} else if (this->mUpdate) {
		qApp->setProperty("KDE_COLOR_SCHEME_PATH", QVariant());
	}

	if (this->mUpdate) {
		const bool iconsChanged =
		    this->mIconThemeName != previousIconTheme && !QIconLoader::instance()->hasUserTheme();

		if (iconsChanged) {
			QIconLoader::instance()->updateSystemTheme();
			KIconLoader::global()->newIconLoader();
		}

		QWindowSystemInterface::handleThemeChange(nullptr);
		if (previousPalette && this->mPalette) recolorQuickWindows(*previousPalette, *this->mPalette);

#ifdef QT_QUICKCONTROLS2_LIB
		if (iconsChanged) {
			const QWindowList windows = QGuiApplication::allWindows();
			for (QWindow* window: windows) {
				if (auto* quickWindow = qobject_cast<QQuickWindow*>(window))
					reloadQuickIcons(quickWindow->contentItem());
			}
		}
#endif

		// The rest is for widgets
		if (qobject_cast<QApplication*>(QCoreApplication::instance())) {
			QApplication::setFont(this->mFont);

			for (QWidget* w: QApplication::allWidgets()) {
				QCoreApplication::postEvent(w, new QEvent(QEvent::ThemeChange));
				w->update();
			}

			if (cfg.style != this->mStyleName
			    && QApplication::style()->objectName() == QString::fromLatin1("qtengine"))
				QApplication::setStyle(QStyleFactory::create(QString::fromLatin1("qtengine")));
		}
	}

	this->mStyleName = cfg.style;
	this->mUpdate = true;
}

// There's such a thing as KColorSchemeManager that lets the user to change the
// color scheme application-wide and we should re-apply the color scheme if KCSM
// resets it to the default which leads KColorScheme to get the color scheme
// from kdeglobals which won't help us.
bool PlatformTheme::eventFilter(QObject* obj, QEvent* e) {
	if (obj == qApp && e->type() == QEvent::DynamicPropertyChange
	    && dynamic_cast<QDynamicPropertyChangeEvent*>(e)->propertyName() == "KDE_COLOR_SCHEME_PATH"
	    && qApp->property("KDE_COLOR_SCHEME_PATH").toString().isEmpty())
		this->applySettings();

	return this->QObject::eventFilter(obj, e);
}

namespace {
// An app that would crash on new colors is named in theme-live.skips, and keeps the
// ones it started with: "<toolkit> <app id> [program]"
bool keepsColors() {
	const QString anarchyPath = QString::fromLocal8Bit(qgetenv("ANARCHY_PATH"));
	const QString configHome = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
	const QString program = QFileInfo(QCoreApplication::applicationFilePath()).fileName();

	for (const QString& path:
	     {anarchyPath + QStringLiteral("/default/anarchy/theme-live.skips"),
	      configHome + QStringLiteral("/anarchy/theme-live.skips")})
	{
		QFile file(path);
		if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) continue;

		const QStringList lines = QString::fromUtf8(file.readAll()).split(QLatin1Char('\n'));
		for (const QString& line: lines) {
			const QStringList words = line.simplified().split(QLatin1Char(' '));
			if (words.size() < 2 || words.at(0) != QLatin1String("qt")) continue;
			if (words.at(1) == QGuiApplication::desktopFileName() || words.value(2) == program) return true;
		}
	}

	return false;
}
} // namespace

void PlatformTheme::onConfigChanged() {
	if (keepsColors()) {
		ConfigWatcher::instance().setupFileWatching();
		return;
	}

	configManager().reload();
	ConfigWatcher::instance().setupFileWatching();
	this->applySettings();
	this->loadDialogTheme();
}
