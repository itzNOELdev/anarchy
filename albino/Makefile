.PHONY: build dev test clean install install-anarchy-plugins

WEBKIT_TAGS := $(shell pkg-config --exists webkit2gtk-4.0 2>/dev/null || echo "-tags webkit2_41")

build:
	wails build $(WEBKIT_TAGS)

install: build
ifeq ($(shell uname -s),Darwin)
	cp build/bin/albino.app /Applications/Albino.app 2>/dev/null || \
		cp build/bin/albino /usr/local/bin/albino
else
	sudo cp build/bin/albino /usr/bin/albino
	mkdir -p $(HOME)/.local/share/applications
	cp org.anarchy.albino.desktop $(HOME)/.local/share/applications/
	cp org.anarchy.albino.url-handler.desktop $(HOME)/.local/share/applications/
	mkdir -p $(HOME)/.local/share/icons/hicolor/512x512/apps
	cp assets/albino-icon-512.png $(HOME)/.local/share/icons/hicolor/512x512/apps/albino.png
	-update-desktop-database $(HOME)/.local/share/applications 2>/dev/null
	-gtk-update-icon-cache -f $(HOME)/.local/share/icons/hicolor 2>/dev/null
	-xdg-mime default org.anarchy.albino.url-handler.desktop x-scheme-handler/albino 2>/dev/null
	@if command -v anarchy >/dev/null 2>&1; then $(MAKE) install-anarchy-plugins; fi
endif

install-anarchy-plugins:
	ALBINO_PLUGIN_SOURCE_DIR="$(CURDIR)/contrib/quickshell" contrib/quickshell/install.sh

dev:
	wails dev $(WEBKIT_TAGS)

test:
	go test ./internal/... ./cli/...
	go test -ldflags "-X albino/internal/update.packageUpdateCommand=anarchy-update" ./internal/update ./cli

clean:
	rm -rf build/bin
