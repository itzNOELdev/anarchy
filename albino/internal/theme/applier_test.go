package theme

import (
	"os"
	"path/filepath"
	"runtime"
	"testing"
)

func TestIsAnarchyInstalledRequiresPublicCLI(t *testing.T) {
	if runtime.GOOS != "linux" {
		t.Skip("Anarchy is only supported on Linux")
	}

	binDir := t.TempDir()
	t.Setenv("PATH", binDir)
	writeExecutable(t, filepath.Join(binDir, "anarchy-theme-set"))

	if IsAnarchyInstalled() {
		t.Fatal("IsAnarchyInstalled() = true with only an internal command")
	}

	writeExecutable(t, filepath.Join(binDir, "anarchy"))
	if !IsAnarchyInstalled() {
		t.Fatal("IsAnarchyInstalled() = false with public CLI")
	}
}

func writeExecutable(t *testing.T, path string) {
	t.Helper()
	if err := os.WriteFile(path, []byte("#!/bin/sh\n"), 0o755); err != nil {
		t.Fatal(err)
	}
}
