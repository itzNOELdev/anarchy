package theme

import (
	"fmt"
	"path/filepath"
	"regexp"
	"strings"

	"albino/internal/anarchy"
)

var anarchyThemeNamePattern = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$`)

// ValidAnarchyThemeName reports whether name is safe as a theme directory and
// command argument.
func ValidAnarchyThemeName(name string) bool {
	return anarchyThemeNamePattern.MatchString(name)
}

// SaveAndApplyAnarchyTheme keeps bundle replacement and activation in one transaction.
func (w *Writer) SaveAndApplyAnarchyTheme(state *ThemeState, settings Settings, name string) (*ApplyResult, error) {
	if !ValidAnarchyThemeName(name) {
		return nil, fmt.Errorf("invalid Anarchy theme name %q", name)
	}
	target := filepath.Join(anarchy.UserThemesDir(), name)
	result, err := w.activateNativeTheme(state, settings, target, name)
	if result == nil {
		result = &ApplyResult{Success: false, IsAnarchy: true, ThemePath: target}
	}
	return result, err
}

// InstallAnarchyTheme generates a new named Anarchy theme and activates it.
// Existing themes are never overwritten by web imports.
func (w *Writer) InstallAnarchyTheme(state *ThemeState, settings Settings, name string) error {
	if !ValidAnarchyThemeName(name) {
		return fmt.Errorf("invalid Anarchy theme name %q", name)
	}
	name = strings.ToLower(name)
	if !anarchy.IsInstalled() {
		return fmt.Errorf("anarchy is not installed")
	}
	if anarchy.ThemeExists(name) {
		return fmt.Errorf("Anarchy theme %q already exists", name)
	}

	targetDir := filepath.Join(anarchy.UserThemesDir(), name)
	if _, err := w.activateNativeTheme(state, settings, targetDir, name); err != nil {
		return fmt.Errorf("install Anarchy theme %q: %w", name, err)
	}
	return nil
}
