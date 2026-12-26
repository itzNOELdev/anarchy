package platform

import (
	"bufio"
	"context"
	"encoding/json"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Motion is how dialogs and menus open and close: in milliseconds, growing from
// Scale, and not at all when Off.
type Motion struct {
	Off   bool    `json:"off"`
	Open  float64 `json:"open"`
	Close float64 `json:"close"`
	Scale float64 `json:"scale"`
}

// ReadMotion reads the desktop's motion: whether its animations are off, and
// [motion] in Anarchy's motion.toml, then in the theme's shell.toml and the
// user's, as `anarchy motion` sets it. Nothing moves without Anarchy.
func ReadMotion() Motion {
	home, _ := os.UserHomeDir()
	motion := Motion{Off: AnimationsOff(), Scale: 1}
	root := os.Getenv("ANARCHY_PATH")
	if root == "" {
		root = "/usr/share/anarchy"
	}
	for _, path := range []string{
		filepath.Join(root, "default/anarchy/motion.toml"),
		filepath.Join(home, ".local/state/anarchy/current/theme/shell.toml"),
		filepath.Join(home, ".config/anarchy/shell.toml"),
	} {
		if data, err := os.ReadFile(path); err == nil {
			parseMotion(string(data), &motion)
		}
	}
	return motion
}

func parseMotion(toml string, motion *Motion) {
	section := ""
	for line := range strings.Lines(toml) {
		line, _, _ = strings.Cut(line, "#")
		line = strings.TrimSpace(line)
		if strings.HasPrefix(line, "[") {
			section = line
			continue
		}
		key, raw, _ := strings.Cut(line, "=")
		value, err := strconv.ParseFloat(strings.TrimSpace(raw), 64)
		if section != "[motion]" || err != nil || value != value {
			continue
		}
		switch strings.TrimSpace(key) {
		case "open":
			motion.Open = min(max(value, 0), 500)
		case "close":
			motion.Close = min(max(value, 0), 500)
		case "scale":
			motion.Scale = min(max(value, 0.9), 1)
		}
	}
}

// AnimationsOff reports whether Hyprland's animations are off, as `anarchy
// toggle animations` turns them off. False when Hyprland does not answer.
func AnimationsOff() bool {
	if os.Getenv("HYPRLAND_INSTANCE_SIGNATURE") == "" {
		return false
	}
	ctx, cancel := context.WithTimeout(context.Background(), displayQueryTimeout)
	defer cancel()
	out, err := runDisplayQuery(ctx, "hyprctl", "-j", "getoption", "animations:enabled")
	return err == nil && parseAnimationsOff(out)
}

func parseAnimationsOff(data []byte) bool {
	var option struct {
		Bool *bool `json:"bool"`
		Int  *int  `json:"int"`
	}
	if json.Unmarshal(data, &option) != nil {
		return false
	}
	return (option.Bool != nil && !*option.Bool) || (option.Int != nil && *option.Int == 0)
}

// motionRetry is the pause before Albino connects again to a lost event socket.
var motionRetry = 5 * time.Second

// WatchMotion calls changed each time the motion changes, until ctx ends.
// Hyprland says on its event socket when it has read its config again, which
// `anarchy motion` has it do too.
func WatchMotion(ctx context.Context, changed func(Motion)) {
	signature := os.Getenv("HYPRLAND_INSTANCE_SIGNATURE")
	if signature == "" {
		return
	}
	socket := filepath.Join(os.Getenv("XDG_RUNTIME_DIR"), "hypr", signature, ".socket2.sock")
	last := ReadMotion()
	check := func() {
		if motion := ReadMotion(); motion != last {
			last = motion
			changed(motion)
		}
	}
	for ctx.Err() == nil {
		if conn, err := net.Dial("unix", socket); err == nil {
			stop := context.AfterFunc(ctx, func() { conn.Close() })
			// The setting can change while there is no connection.
			check()
			lines := bufio.NewScanner(conn)
			for lines.Scan() {
				if strings.HasPrefix(lines.Text(), "configreloaded>>") {
					check()
				}
			}
			stop()
			conn.Close()
		}
		select {
		case <-ctx.Done():
		case <-time.After(motionRetry):
		}
	}
}
