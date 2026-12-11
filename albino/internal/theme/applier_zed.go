package theme

import (
	"log"
	"os"
	"path/filepath"

	"albino/internal/platform"
)

// zedOutputFilename is the name used for the installed Zed theme file.
const zedOutputFilename = "albino.json"

// zedSourceFilename is the name of the Zed template file in the theme directory.
const zedSourceFilename = "albino.zed.json"

// ApplyZedTheme copies the generated albino.zed.json from themeDir to
// ~/.config/zed/themes/albino.json.
func ApplyZedTheme(themeDir string) error {
	sourcePath := filepath.Join(themeDir, zedSourceFilename)

	if !platform.FileExists(sourcePath) {
		log.Printf("%s not found in theme directory, skipping Zed theme application", zedSourceFilename)
		return nil
	}

	home, err := os.UserHomeDir()
	if err != nil {
		return err
	}

	zedThemesDir := filepath.Join(home, ".config", "zed", "themes")
	if err := platform.EnsureDir(zedThemesDir); err != nil {
		return err
	}

	destPath := filepath.Join(zedThemesDir, zedOutputFilename)
	if err := platform.CopyFile(sourcePath, destPath); err != nil {
		return err
	}

	log.Printf("Copied Zed theme to: %s", destPath)
	return nil
}
