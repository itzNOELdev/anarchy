package theme

import (
	"fmt"
	"path/filepath"
	"regexp"

	"albino/internal/reynard"
)

var reynardThemeNamePattern = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$`)

// ValidReynardThemeName reports whether name is safe as a theme directory and
// command argument.
func ValidReynardThemeName(name string) bool {
	return reynardThemeNamePattern.MatchString(name)
}

// SaveAndApplyReynardTheme keeps bundle replacement and activation in one transaction.
func (w *Writer) SaveAndApplyReynardTheme(state *ThemeState, settings Settings, name string) (*ApplyResult, error) {
	if !ValidReynardThemeName(name) {
		return nil, fmt.Errorf("invalid Reynard theme name %q", name)
	}
	target := filepath.Join(reynard.UserThemesDir(), name)
	result, err := w.activateNativeTheme(state, settings, target, name)
	if result == nil {
		result = &ApplyResult{Success: false, IsReynard: true, ThemePath: target}
	}
	return result, err
}
