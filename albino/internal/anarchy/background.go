package anarchy

import (
	"fmt"
	"os"
	"path/filepath"

	"albino/internal/platform"
)

// SetBackground changes the native background without activating another theme.
func SetBackground(path string) error {
	if !IsInstalled() {
		return fmt.Errorf("a background-only change requires Anarchy")
	}
	abs, err := filepath.Abs(path)
	if err != nil {
		return fmt.Errorf("resolve wallpaper: %w", err)
	}
	info, err := os.Stat(abs)
	if err != nil {
		return fmt.Errorf("inspect wallpaper: %w", err)
	}
	if !info.Mode().IsRegular() {
		return fmt.Errorf("wallpaper is not a regular file")
	}
	if _, err := platform.RunSync("anarchy", "theme", "bg", "set", abs); err != nil {
		return fmt.Errorf("set Anarchy background: %w", err)
	}
	return nil
}
