package update

import (
	"bytes"
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestManagedUpgradeGuards(t *testing.T) {
	previousCommand := packageUpdateCommand
	packageUpdateCommand = "anarchy-update"
	t.Cleanup(func() { packageUpdateCommand = previousCommand })
	t.Setenv("PATH", t.TempDir())
	for _, available := range []bool{false, true} {
		var stdout, stderr bytes.Buffer
		err := Upgrade(context.Background(), Release{CurrentVersion: "4.30.0", UpdateAvailable: available}, &stdout, &stderr)
		if err == nil || !strings.Contains(err.Error(), "run: anarchy-update") {
			t.Errorf("Upgrade(available=%t) error = %v", available, err)
		}
		if stdout.Len() != 0 || stderr.Len() != 0 {
			t.Errorf("Upgrade(available=%t) wrote output", available)
		}
	}
	if err := OpenUpgradeTerminal("/missing/albino"); err == nil || !strings.Contains(err.Error(), "run: anarchy-update") {
		t.Errorf("OpenUpgradeTerminal error = %v", err)
	}
}

func TestRegisterURLHandler(t *testing.T) {
	dir := t.TempDir()
	argsPath := filepath.Join(dir, "args")
	commandPath := filepath.Join(dir, "xdg-mime")
	script := "#!/bin/sh\nprintf '%s\\n' \"$@\" > \"" + argsPath + "\"\n"
	if err := os.WriteFile(commandPath, []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)
	t.Setenv("XDG_DATA_HOME", filepath.Join(dir, "data"))

	var stdout, stderr bytes.Buffer
	if err := registerURLHandler(context.Background(), &stdout, &stderr); err != nil {
		t.Fatal(err)
	}

	args, err := os.ReadFile(argsPath)
	if err != nil {
		t.Fatal(err)
	}
	if got, want := string(args), "default\norg.anarchy.albino.url-handler.desktop\nx-scheme-handler/albino\n"; got != want {
		t.Errorf("xdg-mime arguments = %q; want %q", got, want)
	}
	if got, want := stdout.String(), "Registered albino:// as the default protocol handler.\n"; got != want {
		t.Errorf("stdout = %q; want %q", got, want)
	}
}
