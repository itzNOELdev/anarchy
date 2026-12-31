package theme

import (
	"log"
	"path/filepath"

	"albino/internal/platform"
	"albino/internal/reynard"
	"albino/internal/wallpaper"
)

// IsImageFile returns true for still-image formats that can be decoded directly.
func IsImageFile(path string) bool {
	return wallpaper.IsImageFile(path)
}

// ClearTheme removes Albino's override stylesheet and restores the last native
// Reynard theme that was active before an Albino-managed theme.
func ClearTheme() error {
	// Delete Albino override CSS file in theme dir (cross-platform)
	overrideCss := filepath.Join(platform.ThemeDir(), "albino.override.css")
	if err := platform.DeleteFile(overrideCss); err != nil {
		log.Printf("Warning: could not delete theme override CSS: %v", err)
	}

	if !reynard.IsInstalled() {
		return nil
	}
	return reynard.RevertTheme()
}
