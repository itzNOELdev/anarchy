pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "Commons/SplashScale.js" as SplashScale

// The startup cover: the boot splash's look (theme background, accent logo,
// progress bar) at the splash's size, from Hyprland's first frame until the
// desktop is ready. reynard-launch-shell starts this small instance ahead of
// a session's first shell, whose plugins and services take a second or more to
// load. The shell (BackgroundIntro.qml) says over the socket below when to
// reveal the desktop; this fills its bar and fades out then, and quits, which
// tells the shell the reveal is over. It fades out after 10 seconds whatever
// the shell does.
ShellRoot {
  id: root

  property real logoOpacity: 1
  property real coverOpacity: 1

  // The mode and scale ("W H SCALE") the boot splash used while drawing on a
  // firmware framebuffer (default/splash/session), or null on native KMS.
  readonly property var firmwareSplash: SplashScale.parseFirmwareSplash(splashScaleFile.text())

  // The scales rouse read from the ESP file the initramfs start script copied
  // to /run/reynard-splash/scale (one "<mode> <scale>" line per monitor), keyed
  // by mode. Empty where no file was published.
  readonly property var splashScales: SplashScale.parseSplashScales(splashScaleMapFile.text())

  // One of the splash's pixels in a window's, so the logo and bar are where
  // the splash drew them whatever scale Hyprland uses: 0 until Hyprland has
  // reported the monitor.
  function splashUnitFor(monitor) {
    return SplashScale.splashUnitFor(monitor, firmwareSplash, splashScales)
  }

  FileView {
    id: splashScaleFile
    path: "/run/reynard-splash-scale"
    blockLoading: true
    watchChanges: false
    printErrors: false
  }

  FileView {
    id: splashScaleMapFile
    path: "/run/reynard-splash/scale"
    blockLoading: true
    watchChanges: false
    printErrors: false
  }

  Socket {
    id: peltIntroPlaySocket
    path: (Quickshell.env("XDG_RUNTIME_DIR") || "") + "/pelt/peltd.sock"
    onConnectedChanged: {
      if (connected) {
        write("{\"cmd\":\"intro-play\"}\n")
        flush()
        connected = false
      }
    }
  }

  SequentialAnimation {
    id: reveal

    NumberAnimation {
      target: root
      property: "logoOpacity"
      to: 0
      duration: Style.duration(160)
      easing.type: Easing.OutCubic
    }

    PauseAnimation {
      duration: Style.duration(40)
    }

    ScriptAction {
      script: peltIntroPlaySocket.connected = true
    }

    NumberAnimation {
      target: root
      property: "coverOpacity"
      to: 0
      duration: Style.duration(280)
      easing.type: Easing.OutCubic
    }

    ScriptAction {
      script: Qt.quit()
    }
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: cover

      // The screen, as Variants gives it. The scale is worked out from this
      // rather than from `screen`, which changes when the window is made, and
      // so while `visible` turns true.
      required property var modelData
      readonly property real splashUnit: root.splashUnitFor(Hyprland.monitorFor(modelData))

      screen: modelData
      // It maps once its first frame can be the splash's size; Hyprland's
      // startup hold keeps the splash's last frame on screen until then.
      visible: splashUnit > 0
      color: "transparent"
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "reynard-background"

      // No pointer over the startup cover, as over the splash: the cover takes
      // the pointer, which also keeps clicks off the desktop it hides.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        cursorShape: Qt.BlankCursor
      }

      Component.onCompleted: {
        // The first frame must use the theme, not the palette defaults.
        Commons.Color.colorsFile.waitForJob()

        // The MouseArea's cursor applies only once Qt Quick sees the pointer, which
        // at startup comes after Qt has answered the pointer's enter with an arrow.
        // A window cursor set before the window shows is the answer itself; the
        // window is made only after this, once the cover is visible. Set where
        // Quickshell has it, so the cover still loads where it doesn't.
        if ("cursorShape" in WlrLayershell) WlrLayershell["cursorShape"] = Qt.BlankCursor
      }

      Rectangle {
        anchors.fill: parent
        color: Commons.Color.splashBackground
        opacity: root.coverOpacity

        Loader {
          id: logo
          anchors.centerIn: parent
          opacity: root.logoOpacity
          layer.enabled: true
          width: Math.min(880, Math.max(0, parent.width / cover.splashUnit - 80)) * cover.splashUnit
          height: width * 156 / 880
          source: Util.fileUrl(Quickshell.env("REYNARD_PATH") + "/default/splash/ui/Logo.qml")
          // The boot screen's own logo, outside the shell.
          readonly property var logoItem: item
          onLoaded: {
            logoItem.color = Qt.binding(() => Commons.Color.splashAccent)
          }
        }
      }
    }
  }

  SocketServer {
    active: true
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/startup-cover.sock"
    handler: Socket {
      parser: SplitParser {
        onRead: data => {
          if (data === "reveal") reveal.start()
        }
      }
    }
  }

  Timer {
    running: true
    interval: 10000
    onTriggered: reveal.start()
  }
}
