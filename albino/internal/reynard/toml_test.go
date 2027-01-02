package reynard

import (
	"testing"
)

const currentTheme = `# The colors of a theme
accent = "#7aa2f7"
selection = "#292e42"
selection_foreground = "#c0caf5"
muted = "#414868"
cursor = "#c0caf5"

active_border = "#7aa2f7"
active_border_end = "#ad8ee6"
inactive_border = "#292e42"

icon_main = "#7aa2f7"
icon_mark = "#bb9af7"

background = "#1a1b26"
dark_background = "#13141c"
foreground = "#a9b1d6"
bright_foreground = "#cfc9c2"

red = "#f7768e"
yellow = "#e0af68"
green = "#9ece6a"
cyan = "#449dab"
blue = "#7aa2f7"
magenta = "#ad8ee6"
bright_red = "#ff7a93"
bright_magenta = "#bb9af7"
`

func TestParseColorsToml(t *testing.T) {
	colors, bg, fg, _, extended := ParseColorsTomlFull(currentTheme)

	if bg != "#1a1b26" || fg != "#a9b1d6" {
		t.Errorf("bg, fg = %q, %q", bg, fg)
	}
	want := [16]string{
		"#1a1b26", "#f7768e", "#9ece6a", "#e0af68", "#7aa2f7", "#ad8ee6", "#449dab", "#a9b1d6",
		// A bright color the theme leaves out is the normal one.
		"#414868", "#ff7a93", "#9ece6a", "#e0af68", "#7aa2f7", "#bb9af7", "#449dab", "#cfc9c2",
	}
	if colors != want {
		t.Errorf("colors = %v\nwant     %v", colors, want)
	}
	for key, value := range map[string]string{
		"accent":               "#7aa2f7",
		"cursor":               "#c0caf5",
		"selection_foreground": "#c0caf5",
		"selection_background": "#292e42",
		"active_border_end":    "#ad8ee6",
		"inactive_border":      "#292e42",
		"icon_main":            "#7aa2f7",
		"icon_mark":            "#bb9af7",
		"dark_bg":              "#13141c",
		"red":                  "",
		"background":           "",
	} {
		if extended[key] != value {
			t.Errorf("extended[%q] = %q, want %q", key, extended[key], value)
		}
	}
	if native := ParseNativeColors(currentTheme); len(native) != 0 {
		t.Errorf("theme colors leaked into native colors: %v", native)
	}
}

func TestParseColorsTomlMode(t *testing.T) {
	cases := map[string]struct {
		content string
		want    string
	}{
		"explicit light":        {`mode = "light"` + "\nbackground = \"#fff\"\n", "light"},
		"explicit dark":         {`mode = "dark"` + "\nbackground = \"#000\"\n", "dark"},
		"unspecified":           {"background = \"#000\"\n", ""},
		"invalid mode ignored":  {`mode = "sepia"` + "\nbackground = \"#aaa\"\n", ""},
		"case-insensitive mode": {`mode = "LIGHT"` + "\n", "light"},
	}
	for name, tc := range cases {
		_, _, _, got := ParseColorsToml(tc.content)
		if got != tc.want {
			t.Errorf("%s: mode = %q, want %q", name, got, tc.want)
		}
	}
}

func TestValidateNativeColorsRejectsReservedKeys(t *testing.T) {
	for _, key := range []string{"mode", "background", "bright_red", "icon_main", "active_border", "selection_foreground"} {
		t.Run(key, func(t *testing.T) {
			if err := ValidateNativeColors(map[string]string{key: "#112233"}); err == nil {
				t.Fatalf("ValidateNativeColors() accepted reserved key %q", key)
			}
		})
	}
	if err := ValidateNativeColors(map[string]string{
		"hyprland_active_border": "45deg #112233 #445566",
		"custom_ratio":           "rgb(17,34,51)/50%",
	}); err != nil {
		t.Fatalf("ValidateNativeColors() rejected extension key: %v", err)
	}
}
