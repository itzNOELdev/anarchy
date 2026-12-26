package platform

import (
	"context"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestParseAnimationsOff(t *testing.T) {
	for data, want := range map[string]bool{
		`{"option": "animations:enabled", "bool": true, "set": true }`:  false,
		`{"option": "animations:enabled", "bool": false, "set": true }`: true,
		`{"option": "animations:enabled", "int": 0, "set": true }`:      true,
		`no such option`: false,
	} {
		if got := parseAnimationsOff([]byte(data)); got != want {
			t.Errorf("parseAnimationsOff(%s) = %v", data, got)
		}
	}
}

func TestParseMotion(t *testing.T) {
	motion := Motion{Open: 100, Close: 80, Scale: 0.98}
	parseMotion("[bar]\nopen = 3\n[motion] # mine\nopen = 160 # slow\nclose = 9000\nscale = wide\n[font]\nclose = 4\n", &motion)
	if want := (Motion{Open: 160, Close: 500, Scale: 0.98}); motion != want {
		t.Errorf("parseMotion = %+v, want %+v", motion, want)
	}
}

func TestWatchMotionFollowsConfigReloads(t *testing.T) {
	dir := t.TempDir()
	answer := filepath.Join(dir, "answer")
	set := func(on bool) {
		if err := os.WriteFile(answer, fmt.Appendf(nil, `{"bool": %v}`, on), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	set(true)
	script := "#!/bin/sh\nread -r line < " + answer + " || :\necho \"$line\"\n"
	if err := os.WriteFile(filepath.Join(dir, "hyprctl"), []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("HOME", dir)
	t.Setenv("PATH", dir)
	t.Setenv("XDG_RUNTIME_DIR", dir)
	t.Setenv("HYPRLAND_INSTANCE_SIGNATURE", "sig")
	if err := os.MkdirAll(filepath.Join(dir, "hypr", "sig"), 0o755); err != nil {
		t.Fatal(err)
	}
	listener, err := net.Listen("unix", filepath.Join(dir, "hypr", "sig", ".socket2.sock"))
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	changes := make(chan bool, 4)
	done := make(chan struct{})
	go func() {
		WatchMotion(ctx, func(motion Motion) { changes <- motion.Off })
		close(done)
	}()
	conn, err := listener.Accept()
	if err != nil {
		t.Fatal(err)
	}
	for _, on := range []bool{false, true} {
		set(on)
		fmt.Fprint(conn, "workspace>>2\nconfigreloaded>>\n")
		select {
		case off := <-changes:
			if off == on {
				t.Fatalf("animations on = %v reported off = %v", on, off)
			}
		case <-time.After(5 * time.Second):
			t.Fatal("a config reload was not followed")
		}
	}
	cancel()
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("the watch did not stop")
	}
}
