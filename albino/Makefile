.PHONY: build bindings frontend dev dev-binary dev-frontend test clean install install-anarchy-plugins

# Keep this version equal to the wails/v3 version in go.mod and to
# @wailsio/runtime in frontend/package.json.
WAILS_VERSION := v3.2.0
WAILS3 ?= go run github.com/wailsapp/wails/v3/cmd/wails3@$(WAILS_VERSION)

# Extra linker flags, for example -X albino/cli.Version=5.0.0
LDFLAGS ?=

build: bindings frontend
	go build -tags production -trimpath -ldflags "-s -w $(LDFLAGS)" -o build/bin/albino .

# Generates the TypeScript bindings of the App methods. Interfaces (-i) keep
# the results plain JSON, which Svelte's $state needs for deep reactivity.
bindings: frontend/dist
	CGO_ENABLED=1 $(WAILS3) generate bindings -ts -i

frontend: frontend/node_modules
	cd frontend && npm run build

frontend/node_modules: frontend/package-lock.json
	cd frontend && npm ci
	@touch $@

# main.go embeds this folder, so Go needs a file in it.
frontend/dist:
	mkdir -p $@
	touch $@/.gitkeep

install: build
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

install-anarchy-plugins:
	ALBINO_PLUGIN_SOURCE_DIR="$(CURDIR)/contrib/quickshell" contrib/quickshell/install.sh

dev: frontend/node_modules
	$(WAILS3) dev -config build/config.yml

# The steps that build/config.yml runs.
dev-binary: bindings
	go build -o build/bin/albino-dev .

dev-frontend:
	cd frontend && npm run dev -- --port $(WAILS_VITE_PORT) --strictPort

test:
	go test ./internal/... ./cli/...

clean:
	rm -rf build/bin
