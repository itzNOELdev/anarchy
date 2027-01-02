package reynard

import (
	"fmt"
	"regexp"
	"strings"
)

// slotKeys lists the key that fills each of the 16 terminal colors. A bright
// color the theme leaves out takes the normal one.
var slotKeys = [16][]string{
	0:  {"background"},
	1:  {"red"},
	2:  {"green"},
	3:  {"yellow"},
	4:  {"blue"},
	5:  {"magenta"},
	6:  {"cyan"},
	7:  {"foreground"},
	8:  {"muted"},
	9:  {"bright_red", "red"},
	10: {"bright_green", "green"},
	11: {"bright_yellow", "yellow"},
	12: {"bright_blue", "blue"},
	13: {"bright_magenta", "magenta"},
	14: {"bright_cyan", "cyan"},
	15: {"bright_foreground", "foreground"},
}

// editableColorKeys maps Reynard's color names to Albino's internal template
// names. These values stay editable and are preserved when a theme is saved.
var editableColorKeys = map[string]string{
	"accent":               "accent",
	"cursor":               "cursor",
	"selection":            "selection",
	"selection_foreground": "selection_foreground",
	"muted":                "muted",
	"active_border":        "active_border",
	"active_border_end":    "active_border_end",
	"inactive_border":      "inactive_border",
	"icon_main":            "icon_main",
	"icon_mark":            "icon_mark",
	"dark_background":      "dark_bg",
	"darker_background":    "darker_bg",
	"lighter_background":   "lighter_bg",
	"dark_foreground":      "dark_fg",
	"light_foreground":     "light_fg",
	"bright_foreground":    "bright_fg",
	"orange":               "orange",
	"brown":                "brown",
}

var nativePaletteKeys = map[string]bool{
	"mode": true, "background": true, "foreground": true,
	"red": true, "green": true, "yellow": true,
	"blue": true, "magenta": true, "cyan": true,
	"bright_red": true, "bright_green": true, "bright_yellow": true,
	"bright_blue": true, "bright_magenta": true, "bright_cyan": true,
}

var nativeColorKeyPattern = regexp.MustCompile(`^[A-Za-z0-9_-]+$`)
var nativeColorValuePattern = regexp.MustCompile(`^[A-Za-z0-9#(),.%+/_ -]+$`)

// ValidateNativeColors rejects malformed or Albino-owned native color keys.
func ValidateNativeColors(colors map[string]string) error {
	for key, value := range colors {
		if !nativeColorKeyPattern.MatchString(key) {
			return fmt.Errorf("native Reynard color key %q is invalid", key)
		}
		if nativePaletteKeys[key] {
			return fmt.Errorf("native Reynard color key %q is reserved", key)
		}
		if _, editable := editableColorKeys[key]; editable {
			return fmt.Errorf("native Reynard color key %q is reserved", key)
		}
		if value == "" || !nativeColorValuePattern.MatchString(value) {
			return fmt.Errorf("native Reynard color %q has an invalid value", key)
		}
	}
	return nil
}

// ParseColorsKV extracts key="value" pairs from a colors.toml, stripping
// inline comments and surrounding quotes. Empty values are dropped. It is the
// shared low-level scanner used by both ParseColorsTomlFull and the theme
// watcher so the two never disagree on how a colors.toml line is read.
func ParseColorsKV(content string) map[string]string {
	kv := make(map[string]string)
	for _, line := range strings.Split(content, "\n") {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		key, val, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		key = strings.TrimSpace(key)
		val = strings.TrimSpace(val)

		// Strip comments outside quoted values, then surrounding quotes.
		val = stripInlineComment(val)
		val = strings.Trim(val, `"'`)
		if val == "" {
			continue
		}
		kv[key] = val
	}
	return kv
}

func stripInlineComment(value string) string {
	var quote byte
	for i := 0; i < len(value); i++ {
		switch value[i] {
		case '\'', '"':
			if quote == 0 {
				quote = value[i]
			} else if quote == value[i] && (i == 0 || value[i-1] != '\\') {
				quote = 0
			}
		case '#':
			if quote == 0 && i > 0 && (value[i-1] == ' ' || value[i-1] == '\t') {
				return strings.TrimSpace(value[:i])
			}
		}
	}
	return value
}

// resolveMode reads the light/dark mode from a parsed colors.toml map. It
// returns "light"/"dark" only when the file declares it; "" means the file was
// silent.
func resolveMode(kv map[string]string) string {
	switch strings.ToLower(kv["mode"]) {
	case "light":
		return "light"
	case "dark":
		return "dark"
	}
	return ""
}

// ParseColorsToml parses a colors.toml palette into a 16-slot ANSI array plus
// the background/foreground anchors and the declared light/dark mode. It is a
// thin wrapper over ParseColorsTomlFull for callers that don't need the
// extended (accent/cursor/selection) colors.
func ParseColorsToml(content string) (colors [16]string, bg, fg, mode string) {
	colors, bg, fg, mode, _ = ParseColorsTomlFull(content)
	return
}

// ParseColorsTomlFull parses a colors.toml into the 16-slot ANSI palette, the
// background/foreground anchors, the declared light/dark mode, and the
// explicit extended colors (accent, cursor, selection_foreground,
// selection_background) when present.
//
// It reads Reynard's color names and no others.
//
// The `mode` return is "light" / "dark" when the file declares it; empty when
// silent, so callers can distinguish "publisher didn't say" from an explicit
// setting.
func ParseColorsTomlFull(content string) (colors [16]string, bg, fg, mode string, extended map[string]string) {
	kv := ParseColorsKV(content)

	// first returns the first non-empty value among the given keys.
	first := func(keys ...string) string {
		for _, k := range keys {
			if v := kv[k]; v != "" {
				return v
			}
		}
		return ""
	}

	mode = resolveMode(kv)

	bg = kv["background"]
	fg = kv["foreground"]

	for i, keys := range slotKeys {
		colors[i] = first(keys...)
	}

	extended = make(map[string]string, len(editableColorKeys)+1)
	for native, internal := range editableColorKeys {
		if v := kv[native]; v != "" {
			extended[internal] = v
		}
	}
	if extended["selection_background"] == "" {
		extended["selection_background"] = extended["selection"]
	}
	if extended["cursor"] == "" {
		extended["cursor"] = kv["bright_foreground"]
	}

	return
}

// ParseNativeColors returns valid theme-specific keys that Albino does not
// edit directly. Keeping them separate avoids feeding gradients and other
// non-hex values through the color-adjustment pipeline.
func ParseNativeColors(content string) map[string]string {
	kv := ParseColorsKV(content)
	native := make(map[string]string)
	for key, value := range kv {
		if nativePaletteKeys[key] {
			continue
		}
		if _, editable := editableColorKeys[key]; editable {
			continue
		}
		native[key] = value
	}
	return native
}
