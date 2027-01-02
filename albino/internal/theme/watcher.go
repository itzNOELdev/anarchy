package theme

import (
	"context"
	"log"
	"os"
	"time"

	"albino/internal/events"
	"albino/internal/reynard"
)

// Duplicated from template.semanticOrder; importing template here would
// create a cycle via internal/theme -> internal/template -> internal/color.
// ThemeWatcher polls colors.toml and emits an event on change.
// It reads only the active Reynard theme.
type ThemeWatcher struct {
	paths    []string
	lastPath string
	lastMod  time.Time
	stop     chan struct{}
}

func NewThemeWatcher() *ThemeWatcher {
	return &ThemeWatcher{
		paths: candidatePaths(),
		stop:  make(chan struct{}),
	}
}

func candidatePaths() []string {
	return []string{reynard.CurrentThemeColorsPath()}
}

// resolveAndStat returns the first candidate path that exists along
// with its mtime. Empty values mean nothing was found.
func (w *ThemeWatcher) resolveAndStat() (string, time.Time) {
	for _, p := range w.paths {
		if info, err := os.Stat(p); err == nil {
			return p, info.ModTime()
		}
	}
	return "", time.Time{}
}

// CurrentColors returns the current parsed color map. Returns nil if no
// colors.toml is readable.
func (w *ThemeWatcher) CurrentColors() map[string]string {
	path, _ := w.resolveAndStat()
	if path == "" {
		return nil
	}
	return parseColorsTOML(path)
}

// Start begins polling the file for changes. Call from app.startup.
func (w *ThemeWatcher) Start(ctx context.Context) {
	if path, mtime := w.resolveAndStat(); path != "" {
		w.lastPath = path
		w.lastMod = mtime
		if colors := parseColorsTOML(path); colors != nil {
			events.Emit("theme-colors-changed", colors)
		}
	}

	go w.poll(ctx)
}

func (w *ThemeWatcher) poll(ctx context.Context) {
	ticker := time.NewTicker(2 * time.Second)
	defer ticker.Stop()

	for {
		select {
		case <-w.stop:
			return
		case <-ticker.C:
			path, mtime := w.resolveAndStat()
			if path == "" {
				continue
			}
			if path == w.lastPath && !mtime.After(w.lastMod) {
				continue
			}
			w.lastPath = path
			w.lastMod = mtime
			if colors := parseColorsTOML(path); colors != nil {
				events.Emit("theme-colors-changed", colors)
			}
		}
	}
}

func (w *ThemeWatcher) Stop() {
	close(w.stop)
}

// parseColorsTOML reads a colors.toml into a map from color name to value.
func parseColorsTOML(path string) map[string]string {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil
	}

	colors := reynard.ParseColorsKV(string(data))

	if len(colors) == 0 {
		return nil
	}

	log.Printf("[theme-watcher] Parsed %d colors from %s", len(colors), path)
	return colors
}
