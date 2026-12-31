package theme

import (
	"fmt"
	"path/filepath"
	"regexp"
	"strings"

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

// InstallReynardTheme generates a new named Reynard theme and activates it.
// Existing themes are never overwritten by web imports.
func (w *Writer) InstallReynardTheme(state *ThemeState, settings Settings, name string) error {
	if !ValidReynardThemeName(name) {
		return fmt.Errorf("invalid Reynard theme name %q", name)
	}
	name = strings.ToLower(name)
	if !reynard.IsInstalled() {
		return fmt.Errorf("reynard is not installed")
	}
	if reynard.ThemeExists(name) {
		return fmt.Errorf("Reynard theme %q already exists", name)
	}

	targetDir := filepath.Join(reynard.UserThemesDir(), name)
	if _, err := w.activateNativeTheme(state, settings, targetDir, name); err != nil {
		return fmt.Errorf("install Reynard theme %q: %w", name, err)
	}
	return nil
}
