package platform

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestTrimCacheDeletesTheOldestFirst(t *testing.T) {
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	now := time.Now()
	add := func(dir, name string, age time.Duration) string {
		path := filepath.Join(dir, name)
		if err := os.MkdirAll(dir, 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, make([]byte, 100), 0o600); err != nil {
			t.Fatal(err)
		}
		if err := os.Chtimes(path, now.Add(-age), now.Add(-age)); err != nil {
			t.Fatal(err)
		}
		return path
	}
	oldest := add(WebImportsDir(), "oldest.jpg", 3*time.Hour)
	older := add(ThumbnailDir(), "older.png", 2*time.Hour)
	newer := add(WallhavenThumbsDir(), "newer.jpg", time.Hour)
	newest := add(BlurDir(), "newest.jpg", 0)
	edited := add(filepath.Join(CacheDir(), "filtered"), "mine.png", 9*time.Hour)

	TrimCache(250)

	for path, want := range map[string]bool{oldest: false, older: false, newer: true, newest: true, edited: true} {
		if _, err := os.Stat(path); (err == nil) != want {
			t.Errorf("%s kept = %v, want %v", filepath.Base(path), err == nil, want)
		}
	}
}
