package platform

import (
	"log"
	"os"
	"path/filepath"
	"slices"
	"time"
)

// CacheLimit is the size in bytes that TrimCache leaves the cache at startup.
const CacheLimit = 256 << 20

// TrimCache deletes the oldest downloads and generated pictures until they fit
// limit together. All of them are made again when they are needed. The user's
// own pictures, in DownloadDir and the "filtered" folder, are not touched.
func TrimCache(limit int64) {
	type entry struct {
		path string
		size int64
		made time.Time
	}
	var entries []entry
	var total int64
	for _, dir := range []string{WebImportsDir(), WallhavenThumbsDir(), ThumbnailDir(), BlurDir()} {
		files, err := os.ReadDir(dir)
		if err != nil {
			continue
		}
		for _, file := range files {
			info, err := file.Info()
			if err != nil || !info.Mode().IsRegular() {
				continue
			}
			entries = append(entries, entry{filepath.Join(dir, file.Name()), info.Size(), info.ModTime()})
			total += info.Size()
		}
	}
	slices.SortFunc(entries, func(a, b entry) int { return a.made.Compare(b.made) })
	for _, e := range entries {
		if total <= limit {
			return
		}
		if err := os.Remove(e.path); err != nil && !os.IsNotExist(err) {
			log.Printf("trim cache: %v", err)
			continue
		}
		total -= e.size
	}
}
