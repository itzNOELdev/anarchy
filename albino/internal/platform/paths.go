package platform

import (
	"os"
	"path/filepath"
	"runtime"
)

// ConfigDir returns ~/.config/albino.
func ConfigDir() string {
	dir, err := os.UserConfigDir()
	if err != nil {
		dir = filepath.Join(homeDir(), ".config")
	}
	return filepath.Join(dir, "albino")
}

// CacheDir returns ~/.cache/albino.
func CacheDir() string {
	dir, err := os.UserCacheDir()
	if err != nil {
		dir = filepath.Join(homeDir(), ".cache")
	}
	return filepath.Join(dir, "albino")
}

// DataDir returns the platform-specific data directory for Albino.
// Linux: ~/.local/share/albino (XDG)
// macOS: ~/Library/Application Support/albino (via os.UserConfigDir)
func DataDir() string {
	if xdg := os.Getenv("XDG_DATA_HOME"); xdg != "" {
		return filepath.Join(xdg, "albino")
	}
	if runtime.GOOS == "darwin" {
		// macOS: use ~/Library/Application Support
		dir, err := os.UserConfigDir()
		if err == nil {
			return filepath.Join(dir, "albino", "data")
		}
	}
	return filepath.Join(homeDir(), ".local", "share", "albino")
}

// ThemeDir returns ~/.config/albino/theme.
func ThemeDir() string {
	return filepath.Join(ConfigDir(), "theme")
}

// BlueprintDir returns ~/.config/albino/blueprints.
func BlueprintDir() string {
	return filepath.Join(ConfigDir(), "blueprints")
}

// SavedThemesDir returns ~/.config/albino/themes.
func SavedThemesDir() string {
	return filepath.Join(ConfigDir(), "themes")
}

// FavoritesFile returns ~/.config/albino/favorites.json.
func FavoritesFile() string {
	return filepath.Join(ConfigDir(), "favorites.json")
}

// CustomDir returns ~/.config/albino/custom.
func CustomDir() string {
	return filepath.Join(ConfigDir(), "custom")
}

// AnarchyThemesDir returns Anarchy's native ~/.config/anarchy/themes path.
func AnarchyThemesDir() string {
	return filepath.Join(homeDir(), ".config", "anarchy", "themes")
}

// AnarchyThemeDir returns ~/.config/anarchy/themes/albino.
func AnarchyThemeDir() string {
	return filepath.Join(AnarchyThemesDir(), "albino")
}

// WallpaperDir returns ~/Wallpapers, the default local scan directory.
func WallpaperDir() string {
	return filepath.Join(homeDir(), "Wallpapers")
}

// DownloadDir returns ~/.local/share/albino/wallpapers.
func DownloadDir() string {
	return filepath.Join(DataDir(), "wallpapers")
}

// ThumbnailDir returns ~/.cache/albino/thumbnails.
func ThumbnailDir() string {
	return filepath.Join(CacheDir(), "thumbnails")
}

// ColorCacheDir returns ~/.cache/albino/color-cache.
func ColorCacheDir() string {
	return filepath.Join(CacheDir(), "color-cache")
}

// BlurDir returns ~/.cache/albino/blur.
func BlurDir() string {
	return filepath.Join(CacheDir(), "blur")
}

// EnsureAllDirs creates all directories required by Albino. It does not create
// WallpaperDir because that is user-managed.
func EnsureAllDirs() error {
	dirs := []string{
		ConfigDir(),
		CacheDir(),
		DataDir(),
		ThemeDir(),
		BlueprintDir(),
		SavedThemesDir(),
		CustomDir(),
		DownloadDir(),
		ThumbnailDir(),
		ColorCacheDir(),
		BlurDir(),
	}
	for _, d := range dirs {
		if err := os.MkdirAll(d, 0755); err != nil {
			return err
		}
	}
	return nil
}

// homeDir returns the current user's home directory.
func homeDir() string {
	dir, err := os.UserHomeDir()
	if err != nil {
		if runtime.GOOS == "darwin" {
			return filepath.Join("/Users", os.Getenv("USER"))
		}
		return filepath.Join("/home", os.Getenv("USER"))
	}
	return dir
}
