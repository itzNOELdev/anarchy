package reynard

import (
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
)

// slugInvalid matches anything that isn't a lowercase letter, digit, hyphen,
// or underscore. Anything matching is replaced with a single hyphen.
var slugInvalid = regexp.MustCompile(`[^a-z0-9_-]+`)

// slugCollapse collapses multiple consecutive hyphens into one.
var slugCollapse = regexp.MustCompile(`-+`)

// SlugifyThemeName normalises a user-typed theme name into a value that's
// safe to use as a directory/symlink name and that reynard's menu can
// select without quoting issues. Spaces and punctuation become hyphens;
// the result is lowercase. Returns "" if the input has no usable
// characters, so callers can reject empty slugs.
func SlugifyThemeName(name string) string {
	s := strings.ToLower(strings.TrimSpace(name))
	s = slugInvalid.ReplaceAllString(s, "-")
	s = slugCollapse.ReplaceAllString(s, "-")
	return strings.Trim(s, "-_")
}

// Theme represents a discovered Reynard theme, or one half of a theme that has
// both a dark and a light one.
type Theme struct {
	Name              string            `json:"name"`
	Half              string            `json:"half"` // "dark" or "light", empty for a theme with one half
	Path              string            `json:"path"`
	Sources           []string          `json:"sources"`
	Colors            []string          `json:"colors"`
	ExtendedColors    map[string]string `json:"extendedColors"`
	NativeColors      map[string]string `json:"nativeColors"`
	Background        string            `json:"background"`
	Foreground        string            `json:"foreground"`
	Mode              string            `json:"mode"`
	Preview           string            `json:"preview"`
	Wallpapers        []string          `json:"wallpapers"`
	IsSymlink         bool              `json:"isSymlink"`
	IsOverlay         bool              `json:"isOverlay"`
	IsUserTheme       bool              `json:"isUserTheme"`
	CanApply          bool              `json:"canApply"`
	IsCurrentTheme    bool              `json:"isCurrentTheme"`
	IsAlbinoGenerated bool              `json:"isAlbinoGenerated"`
}

// ALBINO_EXTRA_THEME_DIRS is a colon-separated list of additional
// directories to scan for system themes, prepended to the reynard
// defaults. Empty entries are ignored.
const extraThemeDirsEnv = "ALBINO_EXTRA_THEME_DIRS"

// themeSearchDirs returns theme roots in overlay precedence order. Albino
// extension roots come first, followed by Reynard user themes, stock themes,
// and the shared `~/.config/themes` root.
func themeSearchDirs() []string {
	home, err := os.UserHomeDir()
	if err != nil {
		return nil
	}
	var dirs []string
	for _, d := range filepath.SplitList(os.Getenv(extraThemeDirsEnv)) {
		if d != "" {
			dirs = append(dirs, d)
		}
	}
	dirs = append(dirs,
		UserThemesDir(),
		stockThemesDir(),
		filepath.Join(home, ".config", "themes"),
	)

	seen := make(map[string]bool, len(dirs))
	unique := make([]string, 0, len(dirs))
	for _, dir := range dirs {
		dir = filepath.Clean(dir)
		if dir == "." || seen[dir] {
			continue
		}
		seen[dir] = true
		unique = append(unique, dir)
	}
	return unique
}

func stockThemesDir() string {
	root := os.Getenv("REYNARD_PATH")
	if root == "" {
		root = "/usr/share/reynard"
	}
	return filepath.Join(root, "themes")
}

func isImageFile(name string) bool {
	switch strings.ToLower(filepath.Ext(name)) {
	case ".jpg", ".jpeg", ".png", ".webp":
		return true
	}
	return false
}

// listBackgrounds returns absolute paths of image files in dir, sorted
// by name (os.ReadDir's default).
func listBackgrounds(dir string) []string {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return nil
	}
	var paths []string
	for _, e := range entries {
		if isImageFile(e.Name()) {
			paths = append(paths, filepath.Join(dir, e.Name()))
		}
	}
	return paths
}

func mergedBackgrounds(name string, sources []string) []string {
	byName := make(map[string]string)
	for i := len(sources) - 1; i >= 0; i-- {
		for _, image := range listBackgrounds(filepath.Join(sources[i], "backgrounds")) {
			byName[filepath.Base(image)] = image
		}
	}
	home, _ := os.UserHomeDir()
	for _, image := range listBackgrounds(filepath.Join(home, ".config", "reynard", "backgrounds", name)) {
		byName[filepath.Base(image)] = image
	}

	names := make([]string, 0, len(byName))
	for filename := range byName {
		names = append(names, filename)
	}
	sort.Strings(names)
	paths := make([]string, 0, len(names))
	for _, filename := range names {
		paths = append(paths, byName[filename])
	}
	return paths
}

func firstThemeFile(sources []string, names ...string) string {
	for _, source := range sources {
		for _, name := range names {
			path := filepath.Join(source, name)
			if info, err := os.Stat(path); err == nil && !info.IsDir() {
				return path
			}
		}
	}
	return ""
}

// themeHalves returns which of dark.toml and light.toml a theme's folders hold.
// A folder with neither isn't a theme.
func themeHalves(sources []string) []string {
	var halves []string
	for _, half := range []string{"dark", "light"} {
		if firstThemeFile(sources, half+".toml") != "" {
			halves = append(halves, half)
		}
	}
	return halves
}

// LoadAllThemes discovers themes from user and system directories. A theme with
// both halves is listed once for each.
func LoadAllThemes() ([]Theme, error) {
	dirs := themeSearchDirs()
	if dirs == nil {
		return nil, os.ErrNotExist
	}
	currentName := GetCurrentThemeName()
	currentMode := ""
	if data, err := os.ReadFile(CurrentThemeColorsPath()); err == nil {
		currentMode = resolveMode(ParseColorsKV(string(data)))
	}

	sourcesByName := make(map[string][]string)
	for _, dir := range dirs {
		entries, err := os.ReadDir(dir)
		if err != nil {
			continue
		}
		for _, entry := range entries {
			name := entry.Name()
			themePath := filepath.Join(dir, name)
			info, err := os.Stat(themePath)
			if err != nil || !info.IsDir() {
				continue
			}
			sourcesByName[name] = append(sourcesByName[name], themePath)
		}
	}

	names := make([]string, 0, len(sourcesByName))
	for name := range sourcesByName {
		names = append(names, name)
	}
	sort.Strings(names)
	themes := make([]Theme, 0, len(names))
	userRoot := filepath.Clean(UserThemesDir())
	stockRoot := filepath.Clean(stockThemesDir())
	for _, name := range names {
		folders := sourcesByName[name]
		primary := folders[0]
		canApply := true
		for _, folder := range folders {
			parent := filepath.Clean(filepath.Dir(folder))
			if parent != userRoot && parent != stockRoot {
				canApply = false
				break
			}
		}
		isSymlink := false
		if info, err := os.Lstat(primary); err == nil {
			isSymlink = info.Mode()&os.ModeSymlink != 0
		}

		halves := themeHalves(folders)
		for _, half := range halves {
			// A half's own folder comes before what both halves share.
			sources := folders
			if len(halves) == 2 {
				sources = nil
				for _, folder := range folders {
					sources = append(sources, filepath.Join(folder, half))
				}
				sources = append(sources, folders...)
			}
			theme := Theme{
				Name:              name,
				Path:              primary,
				Sources:           folders,
				Mode:              half,
				Wallpapers:        mergedBackgrounds(name, sources),
				Preview:           firstThemeFile(sources, "preview.png", "preview.jpg", "preview.jpeg", "preview.webp", "preview.gif", "preview.bmp"),
				IsSymlink:         isSymlink,
				IsOverlay:         len(folders) > 1,
				IsUserTheme:       filepath.Clean(filepath.Dir(primary)) == userRoot,
				CanApply:          canApply,
				IsCurrentTheme:    name == currentName,
				IsAlbinoGenerated: IsManagedThemeDir(primary),
			}
			if len(halves) == 2 {
				theme.Half = half
				theme.IsCurrentTheme = theme.IsCurrentTheme && half == currentMode
			}
			if data, err := os.ReadFile(firstThemeFile(folders, half+".toml")); err == nil {
				colors, bg, fg, _, extended := ParseColorsTomlFull(string(data))
				theme.Colors = colors[:]
				theme.ExtendedColors = extended
				theme.NativeColors = ParseNativeColors(string(data))
				theme.Background = bg
				theme.Foreground = fg
			}
			themes = append(themes, theme)
		}
	}

	return themes, nil
}

// TokyoNightDefaults loads the tokyo-night palette and its first
// wallpaper (the "0-" file, by reynard's naming convention) from a
// local reynard install. Returns ok=false when the theme is not present.
func TokyoNightDefaults() (palette [16]string, wallpaper string, ok bool) {
	themes, err := LoadAllThemes()
	if err != nil {
		return palette, "", false
	}
	for _, theme := range themes {
		if theme.Name != "tokyo-night" || len(theme.Colors) < 16 {
			continue
		}
		copy(palette[:], theme.Colors[:16])
		if len(theme.Wallpapers) > 0 {
			wallpaper = theme.Wallpapers[0]
		}
		return palette, wallpaper, true
	}
	return
}
