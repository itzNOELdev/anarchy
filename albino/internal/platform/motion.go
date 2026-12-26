package platform

import (
	"bufio"
	"context"
	"encoding/json"
	"net"
	"os"
	"path/filepath"
	"strings"
	"time"
)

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

// WatchAnimations calls changed each time the setting changes, until ctx ends.
// Hyprland says on its event socket when it has read its config again.
func WatchAnimations(ctx context.Context, changed func(off bool)) {
	signature := os.Getenv("HYPRLAND_INSTANCE_SIGNATURE")
	if signature == "" {
		return
	}
	socket := filepath.Join(os.Getenv("XDG_RUNTIME_DIR"), "hypr", signature, ".socket2.sock")
	last := AnimationsOff()
	check := func() {
		if off := AnimationsOff(); off != last {
			last = off
			changed(off)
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
