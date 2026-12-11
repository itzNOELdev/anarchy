package cli

import (
	"context"
	"fmt"
	"os"

	"albino/internal/update"
)

func runUpgrade(args []string) int {
	if err := update.ManagedUpgradeError(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	if len(args) > 0 {
		fmt.Fprintln(os.Stderr, "Usage: albino upgrade")
		return 1
	}
	if Version == "dev" {
		fmt.Fprintln(os.Stderr, "A development build cannot upgrade itself. Install a release build first.")
		return 1
	}

	release, err := update.Check(context.Background(), Version)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Error: %v\n", err)
		return 1
	}
	if !release.UpdateAvailable {
		fmt.Printf("Albino %s is already up to date.\n", release.CurrentVersion)
		return 0
	}

	fmt.Printf("Upgrading Albino %s to %s...\n", release.CurrentVersion, release.LatestVersion)
	if err := update.Upgrade(context.Background(), release, os.Stdout, os.Stderr); err != nil {
		fmt.Fprintf(os.Stderr, "Error: %v\n", err)
		return 1
	}
	fmt.Printf("Albino %s installed. Restart Albino to use the new version.\n", release.LatestVersion)
	return 0
}
