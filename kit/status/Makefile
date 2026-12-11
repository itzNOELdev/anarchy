# Builds omarchy-tiny-status: one C file and the Wayland protocols it speaks.
PREFIX ?= /usr
CFLAGS ?= -Os
PROTOCOLS_DIR := $(shell pkg-config --variable=pkgdatadir wayland-protocols)
# xdg-shell only because layer-shell's popup request names xdg_popup.
PROTOCOLS := protocols/wlr-layer-shell-unstable-v1.xml \
	$(PROTOCOLS_DIR)/stable/viewporter/viewporter.xml \
	$(PROTOCOLS_DIR)/staging/fractional-scale/fractional-scale-v1.xml \
	$(PROTOCOLS_DIR)/stable/xdg-shell/xdg-shell.xml
GENERATED := $(foreach p,$(PROTOCOLS),build/$(basename $(notdir $(p)))-client-protocol.h build/$(basename $(notdir $(p)))-protocol.c)

omarchy-tiny-status: omarchy-tiny-status.c $(GENERATED)
	$(CC) $(CFLAGS) $(CPPFLAGS) -Wall -Wno-format-truncation -Ibuild -o $@ $< build/*-protocol.c $(LDFLAGS) $(shell pkg-config --cflags --libs wayland-client pixman-1 freetype2) -lm

build/%-client-protocol.h:
	@mkdir -p build
	wayland-scanner client-header $(filter %/$*.xml,$(PROTOCOLS)) $@

build/%-protocol.c:
	@mkdir -p build
	wayland-scanner private-code $(filter %/$*.xml,$(PROTOCOLS)) $@

install: omarchy-tiny-status
	install -Dm755 omarchy-tiny-status $(DESTDIR)$(PREFIX)/bin/omarchy-tiny-status

clean:
	rm -rf build omarchy-tiny-status

.PHONY: install clean
