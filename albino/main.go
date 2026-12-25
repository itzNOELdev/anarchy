package main

import (
	"embed"
	"errors"
	"fmt"
	"image"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"albino/cli"
	albinoevents "albino/internal/events"
	"albino/internal/platform"
	"albino/internal/theme"
	"albino/ipc"

	"github.com/wailsapp/wails/v3/pkg/application"
	"github.com/wailsapp/wails/v3/pkg/events"
)

//go:embed all:frontend/dist
var assets embed.FS

// ipcCommands are the bare subcommands that route to a running instance.
var ipcCommands = map[string]bool{
	"status": true, "extract": true, "set-color": true, "set-palette": true,
	"adjust": true, "set-mode": true, "apply": true, "toggle-light-mode": true,
	"load-blueprint": true, "apply-blueprint": true,
	"list-blueprints": true, "set-wallpaper": true, "get-variables": true,
}

// isCLIArgs reports whether args (without the program name) start a CLI
// command. A GUI flag such as --tab is not a CLI command.
func isCLIArgs(args []string) bool {
	if len(args) == 0 {
		return false
	}
	first := args[0]
	if strings.HasPrefix(first, "--") {
		return first != "--tab"
	}
	return ipcCommands[first]
}

// checkImage returns the reason why Albino cannot open path as an image.
func checkImage(path string) error {
	info, err := os.Stat(path)
	var pathErr *fs.PathError
	switch {
	case errors.Is(err, fs.ErrNotExist):
		return errors.New("no such file")
	case errors.As(err, &pathErr):
		return pathErr.Err
	case err != nil:
		return err
	case info.IsDir():
		return errors.New("it is a folder, not an image")
	case !theme.IsImageFile(path):
		return errors.New("unsupported file type, use .jpg, .jpeg, .png, .gif, .bmp or .webp")
	case !info.Mode().IsRegular():
		return errors.New("not a regular file")
	}
	// Open the file after the type checks, because an open of a FIFO blocks.
	f, err := os.Open(path)
	if errors.As(err, &pathErr) {
		return pathErr.Err
	}
	if err != nil {
		return err
	}
	defer f.Close()
	// Read only the header, so a large image stays fast. The content sets the
	// format, so a wrong extension is not an error.
	if _, _, err := image.DecodeConfig(f); err != nil {
		return errors.New("the file is damaged or is not an image")
	}
	return nil
}

// absolutePath resolves path against the current folder. The running window
// can have a different current folder.
func absolutePath(path string) (string, error) {
	// filepath.Abs removes ".." as text. That names a wrong file when a folder
	// before ".." is a symlink, so resolve the folder on disk first.
	if !strings.Contains(path, "..") {
		return filepath.Abs(path)
	}
	if !filepath.IsAbs(path) {
		wd, err := syscall.Getwd()
		if err != nil {
			return "", err
		}
		path = wd + "/" + path
	}
	dir, name := filepath.Split(path)
	dir, err := filepath.EvalSymlinks(dir)
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, name), nil
}

// launchImage returns the absolute path of the image that the GUI arguments
// name, or "" when they name no image.
func launchImage(args []string) (string, error) {
	var names []string
	for i := 0; i < len(args); i++ {
		if args[i] == "--tab" {
			i++ // the tab name
		} else if !strings.HasPrefix(args[i], "-") {
			names = append(names, args[i])
		}
	}
	if len(names) == 0 {
		return "", nil
	}
	if len(names) > 1 {
		return "", fmt.Errorf("cannot open %s: Albino opens 1 image at a time", strings.Join(names, ", "))
	}
	err := checkImage(names[0])
	var path string
	if err == nil {
		path, err = absolutePath(names[0])
	}
	if err != nil {
		return "", fmt.Errorf("cannot open %s: %w", names[0], err)
	}
	return path, nil
}

// handOff gives a second start to the running window and returns the exit code.
func handOff(args []string, image string, stderr io.Writer) int {
	const running = "Albino is already running. Use IPC commands to control it."
	req := ipc.Request{Cmd: "focus"}
	if image != "" {
		req = ipc.Request{Cmd: "open-image", Path: image}
	} else if len(args) > 0 {
		fmt.Fprintln(stderr, running)
		return 1
	}
	resp, err := ipc.Send(ipc.DefaultSocketPath(), req)
	switch {
	case err != nil:
		fmt.Fprintf(stderr, "Error: %v\n", err)
	case !resp.OK && image != "":
		fmt.Fprintf(stderr, "Error: cannot open %s: %s\n", image, resp.Error)
	case !resp.OK:
		fmt.Fprintln(stderr, running)
	default:
		return 0
	}
	return 1
}

// windowWait is the longest time that a second start waits for the socket of a
// window that loads.
var windowWait = 10 * time.Second

// claimWindow makes this process the window process. The socket starts only
// after the window loads, so a file lock marks the window process from its
// start. The caller must keep the returned lock open until the process ends.
// When another process has the window, claimWindow gives this start to it. It
// then returns done and the exit code.
func claimWindow(args []string, image string, stderr io.Writer) (lock *os.File, code int, done bool) {
	path := ipc.DefaultSocketPath() + ".lock"
	deadline := time.Now().Add(windowWait)
	for {
		// Examine the socket first. A window of an earlier version holds no lock.
		if ipc.IsRunning() {
			return nil, handOff(args, image, stderr), true
		}
		lock, err := platform.TryLockFile(path)
		if err != nil {
			// A start without the lock is better than no start.
			fmt.Fprintf(stderr, "Warning: %v\n", err)
			return nil, 0, false
		}
		if lock != nil {
			return lock, 0, false
		}
		if time.Now().After(deadline) {
			fmt.Fprintf(stderr, "Error: another Albino process does not answer after %s: close it, then try again\n", windowWait)
			return nil, 1, true
		}
		time.Sleep(20 * time.Millisecond)
	}
}

func main() {
	args := os.Args[1:]

	if isCLIArgs(args) {
		if ipcCommands[args[0]] {
			os.Exit(cli.RunIPC(args))
		}
		os.Exit(cli.Run(args, EmbeddedTemplates))
	}

	image, err := launchImage(args)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Error: %v\n", err)
		os.Exit(1)
	}

	lock, code, done := claimWindow(args, image, os.Stderr)
	if done {
		os.Exit(code)
	}

	// Work around WebKitGTK + NVIDIA Wayland protocol error (Protocol error 71).
	// NVIDIA's DMA-BUF/drm_syncobj implementation can crash WebKitGTK's
	// compositor on Wayland. Disabling compositing mode prevents the crash.
	if platform.IsNvidiaWayland() {
		if os.Getenv("WEBKIT_DISABLE_COMPOSITING_MODE") == "" {
			os.Setenv("WEBKIT_DISABLE_COMPOSITING_MODE", "1")
		}
	}

	// Parse GUI-specific flags
	focusTab := ""
	for i := 1; i < len(os.Args); i++ {
		if os.Args[i] == "--tab" && i+1 < len(os.Args) {
			focusTab = os.Args[i+1]
			i++
		}
	}

	// GUI mode: launch Wails application
	app := NewApp()
	// The deferred call also keeps the lock file reachable. The garbage
	// collector closes a file that is not reachable.
	defer lock.Close()
	app.focusTab = focusTab
	app.openImage = image

	if err := runGUI(app); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(1)
	}
}

// runGUI opens the window and blocks until the application quits.
func runGUI(app *App) error {
	wails := application.New(application.Options{
		Name:     "Albino",
		Services: []application.Service{application.NewService(app)},
		Assets: application.AssetOptions{
			Handler: application.AssetFileServerFS(assets),
		},
		Linux: application.LinuxOptions{
			// WebKit names its data folder after this. Lowercase is the folder
			// that Albino 5.1 and earlier used.
			ProgramName: "albino",
			// GTK4 uses this ID as the window's Wayland app_id. Keep it equal
			// to StartupWMClass in the .desktop files.
			ApplicationID: "org.anarchy.albino",
		},
	})
	albinoevents.SetEmitter(func(name string, payload any) {
		wails.Event.Emit(name, payload)
	})

	window := wails.Window.NewWithOptions(application.WebviewWindowOptions{
		Title:  "Albino",
		URL:    startURL(),
		Width:  900,
		Height: 700,
		// The frontend shows the window when its first screen is ready.
		Hidden:           true,
		BackgroundColour: application.NewRGB(30, 30, 46),
		// Delivers absolute paths for files dropped on an element with the
		// data-file-drop-target attribute. index.html sets it on the body.
		EnableFileDrop: true,
		Linux: application.LinuxWindow{
			WebviewGpuPolicy: application.WebviewGpuPolicyNever,
		},
	})
	window.OnWindowEvent(events.Common.WindowRuntimeReady, func(*application.WindowEvent) {
		app.window.Store(window)
	})
	window.OnWindowEvent(events.Common.WindowFilesDropped, func(e *application.WindowEvent) {
		albinoevents.Emit("files-dropped", e.Context().DroppedFiles())
	})

	return wails.Run()
}

// startURL keeps the page on the origin that Albino 5.1 and earlier used. The
// saved looks, GitHub repos and apply history are in localStorage, which WebKit
// stores for each origin. Wails 3 uses wails://localhost by default. The dev
// server needs that default, because Wails adds its port.
func startURL() string {
	if os.Getenv("FRONTEND_DEVSERVER_URL") != "" {
		return ""
	}
	return "wails://wails/"
}
