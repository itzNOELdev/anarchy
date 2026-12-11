package cli

import (
	"embed"
	"fmt"
	"os"
	"strings"
)

// Version is set at build time via ldflags.
var Version = "dev"

// Run dispatches CLI commands. Returns exit code.
func Run(args []string, templatesFS embed.FS) int {
	if len(args) == 0 {
		printUsage()
		return 1
	}

	cmd := args[0]
	switch cmd {
	// --- Existing commands ---
	case "--generate":
		return runGenerate(args[1:], templatesFS)
	case "--list-blueprints":
		return runListBlueprints(args[1:])
	case "--apply-blueprint":
		return runApplyBlueprint(args[1:], templatesFS)
	case "--import-blueprint":
		return runImportBlueprint(args[1:], templatesFS)
	case "--import-base16":
		return runImportBase16(args[1:], templatesFS)
	case "--import-colors-toml":
		return runImportColorsToml(args[1:], templatesFS)
	case "--handle-url":
		return runHandleURL(args[1:], templatesFS)

	// --- Color utilities ---
	case "--color-convert":
		return runColorConvert(args[1:])
	case "--contrast":
		return runContrast(args[1:])
	case "--adjust-color":
		return runAdjustColor(args[1:])
	case "--darken":
		return runDarken(args[1:])
	case "--lighten":
		return runLighten(args[1:])
	case "--color-info":
		return runColorInfo(args[1:])

	// --- Palette operations ---
	case "--extract-palette":
		return runExtractPalette(args[1:])
	case "--palette-from-color":
		return runPaletteFromColor(args[1:])
	case "--gradient":
		return runGradient(args[1:])
	case "--adjust-palette":
		return runAdjustPalette(args[1:])
	case "--palette-info":
		return runPaletteInfo(args[1:])

	// --- Blueprint extensions ---
	case "--show-blueprint":
		return runShowBlueprint(args[1:])
	case "--delete-blueprint":
		return runDeleteBlueprint(args[1:])
	case "--export-blueprint":
		return runExportBlueprint(args[1:])

	// --- Inspection ---
	case "--list-apps":
		return runListApps(args[1:], templatesFS)
	case "--list-modes":
		return runListModes(args[1:])
	case "--show-variables":
		return runShowVariables(args[1:], templatesFS)
	case "--current-theme":
		return runCurrentTheme(args[1:])
	case "--preview-template":
		return runPreviewTemplate(args[1:], templatesFS)

	// --- Wallpapers ---
	case "--search-wallhaven":
		return runSearchWallhaven(args[1:])
	case "--wallhaven-thumbs":
		return runWallhavenThumbs(args[1:])
	case "--wallhaven-download":
		return runDownloadWallhaven(args[1:])
	case "--wallhaven-info":
		return runWallhavenInfo(args[1:])
	case "--list-wallpapers":
		return runListWallpapers(args[1:])
	case "--random-wallpaper":
		return runRandomWallpaper(args[1:])

	// --- Favorites ---
	case "--list-favorites":
		return runListFavorites(args[1:])
	case "--toggle-favorite":
		return runToggleFavorite(args[1:])
	case "--is-favorite":
		return runIsFavorite(args[1:])

	// --- Meta ---
	case "upgrade":
		return runUpgrade(args[1:])
	case "--help", "-h":
		printUsage()
		return 0
	case "--version", "-v":
		fmt.Printf("albino %s\n", Version)
		return 0
	default:
		fmt.Fprintf(os.Stderr, "Unknown command: %s\n", cmd)
		printUsage()
		return 1
	}
}

func printUsage() {
	fmt.Println(`Albino - Desktop Theme Generator

Usage:
  albino                                    Launch GUI
  albino upgrade                            Upgrade to the latest release
  albino --help                             Show this help
  albino --version                          Show version

Theme generation:
  albino --generate <wallpaper> [options]   Extract colors and apply theme
    --light-mode                            Generate light variant
    --no-apply                              Render templates without activating
    --output <path>                         Output dir (defaults to ~/.config/albino/theme)
    --icon-theme automatic|<ID>              Use color-matched Yaru or an explicit installed theme ID
    --no-zed                                Skip Zed extension (default on)
    --no-vscode                             Skip VSCode integration (default on)
    --no-neovim                             Skip Neovim template (default on)
  albino --extract-palette <wallpaper>      Extract palette (read-only, no apply)

Blueprint management:
  albino --list-blueprints                  List saved themes
  albino --show-blueprint <name>            Show blueprint details
  albino --apply-blueprint <name>           Apply a saved theme
  albino --delete-blueprint <name>          Delete a blueprint
  albino --export-blueprint <name>          Export blueprint to JSON file

Import commands:
  albino --import-blueprint <url|path>      Import blueprint from URL or file
  albino --import-base16 <url|file.yaml>    Import Base16 color scheme (URL or file)
    --wallpaper <url|path>                  Set wallpaper from URL or local path
    --light-mode                            Force light mode
  albino --import-colors-toml <url|file>    Import colors.toml color scheme (URL or file)
    --wallpaper <url|path>                  Set wallpaper from URL or local path
    --light-mode                            Force light mode
  albino --handle-url <albino://...>        Handle a web link (confirms unless silent=true)
                                              albino://apply?external_theme=URL
                                              albino://apply?colors=URL
                                              albino://apply?wallpaper=URL
                                              albino://apply?mode=light|dark
                                              albino://apply?as_anarchy_theme=NAME

Color utilities:
  albino --color-info <hex>                 Show all color representations
  albino --color-convert <hex> [--to fmt]   Convert color (rgb|hsl|oklab|oklch)
  albino --contrast <color1> <color2>       WCAG contrast ratio + grading
  albino --adjust-color <hex> [adjustments] Apply adjustment pipeline
  albino --darken <hex> <percent>           Darken a color
  albino --lighten <hex> <percent>          Lighten a color

Palette operations:
  albino --palette-from-color <hex>         Generate 16-color palette from one color
  albino --gradient <start> <end>           Generate color gradient
  albino --adjust-palette <colors> [adj]    Adjust entire palette
  albino --palette-info <colors|blueprint>  Analyze palette

Inspection:
  albino --list-apps                        List supported applications
  albino --list-modes                       List extraction modes
  albino --show-variables <source>          Show template variables
  albino --current-theme                    Show currently applied theme
  albino --preview-template <app> <source>  Preview rendered template

Wallpapers:
  albino --search-wallhaven <query>         Search wallhaven.cc (metadata only)
  albino --wallhaven-thumbs <query>         Search + download small thumbnails to cache
  albino --wallhaven-download <id|url>      Download full wallpaper by id or page URL
  albino --wallhaven-info <id|url>          Show metadata for a single wallpaper
  albino --list-wallpapers [--with-previews] List local wallpapers (cached 800px previews when flag set)
  albino --random-wallpaper                 Pick random local wallpaper

  Wallhaven search flags (apply to --search-wallhaven and --wallhaven-thumbs):
    --page N                                Starting page number (default 1)
    --pages N                               (--wallhaven-thumbs only) Fetch N consecutive pages concurrently
    --categories 111                        Bitmask: General/Anime/People
    --purity 100                            Bitmask: SFW/Sketchy/NSFW
    --sorting date_added|relevance|random|views|favorites|toplist
    --order desc|asc
    --at-least 1920x1080                    Minimum resolution
    --resolution 5120x1440                  Exact resolution (comma separated)
    --colors HEX                            Filter by wallhaven palette color

Favorites:
  albino --list-favorites                   List all favorites
  albino --toggle-favorite <path>           Add/remove favorite
  albino --is-favorite <path>               Check if favorited

Remote control (requires running Albino GUI):
  albino status                             Show editor state
  albino extract <wallpaper>                Load wallpaper into editor
  albino set-color <index> <hex>            Change palette color
  albino adjust [--vibrance X] ...          Adjust palette sliders
  albino set-mode <mode>                    Change extraction mode
  albino apply                              Apply current theme
  albino toggle-light-mode                  Toggle light/dark mode
  albino load-blueprint <name>              Load blueprint into editor
  albino apply-blueprint <name>             Apply blueprint directly
  albino set-wallpaper <path>               Set wallpaper path

GUI options:
  albino --tab <name>                       Open GUI with specific tab

Global options:
  --json                                    Machine-readable JSON output
  --light-mode                              Use light mode
  --extract-mode <mode>                     Extraction mode (see --list-modes)`)
}

func parseFlag(args []string, flag string) (string, []string) {
	for i, arg := range args {
		if arg == flag && i+1 < len(args) {
			remaining := make([]string, 0, len(args)-2)
			remaining = append(remaining, args[:i]...)
			remaining = append(remaining, args[i+2:]...)
			return args[i+1], remaining
		}
	}
	return "", args
}

func hasFlag(args []string, flag string) (bool, []string) {
	for i, arg := range args {
		if arg == flag {
			remaining := make([]string, 0, len(args)-1)
			remaining = append(remaining, args[:i]...)
			remaining = append(remaining, args[i+1:]...)
			return true, remaining
		}
	}
	return false, args
}

// validModes are the allowed extraction modes.
var validModes = map[string]bool{
	"normal": true, "monochromatic": true, "analogous": true,
	"pastel": true, "material": true, "colorful": true,
	"muted": true, "bright": true,
	"complementary": true, "triadic": true,
	"split-complementary": true, "tetradic": true,
	"fire": true, "ocean": true, "forest": true,
	"earthtone": true, "neon": true, "sunset": true, "vaporwave": true,
	"midnight": true, "aurora": true,
	"high-contrast": true, "duotone": true,
}

func expandHome(path string) string {
	if strings.HasPrefix(path, "~/") {
		home, err := os.UserHomeDir()
		if err == nil {
			return home + path[1:]
		}
	}
	return path
}
