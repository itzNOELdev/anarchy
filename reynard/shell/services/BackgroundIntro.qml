pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Commons/SplashScale.js" as SplashScale

// Keep startup and theme covers alive across background service handoffs.
Item {
  id: root

  property var host: null
  property bool cover: true
  readonly property bool sessionConsumed: String(sessionMarker.text() || "").trim() === (Quickshell.env("REYNARD_SESSION_ID") || Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"))
  readonly property bool startupNoIntro: Quickshell.env("REYNARD_STARTUP_NO_INTRO") === "1"
  property bool startupSettled: sessionConsumed || startupNoIntro
  property bool startupPending: !sessionConsumed
  property bool startupMediaReady: false
  readonly property bool desktopReady: !host || (!host.pluginReloading && (!host.pluginRegistry || !host.pluginRegistry.scanning) && (!("bar" in host) || !!host.bar))
  property bool checked: false
  property string themeToken: ""
  property string transitionToken: ""
  readonly property string startupBackgroundPath: Quickshell.env("REYNARD_STARTUP_BACKGROUND")
  readonly property string startupSetupPicture: Quickshell.env("REYNARD_STARTUP_COVER_IMAGE") || ""
  property string themeBackground: sessionConsumed && !Util.isVideoPath(startupBackgroundPath) ? startupBackgroundPath : ""
  property var themeNativeSize: null
  property string themeColors: ""
  property string themeShell: ""
  property real themeOpacity: 1
  // A finished switch whose wallpaper is still hidden or decoding keeps its
  // cover until the wallpaper is on screen, so the fade never reveals a gap.
  property bool themeFinishing: false
  // A switch to a still without an intro of its own opens the cover with the
  // same slanted cut as an ordinary background transition, not the intro fade.
  property bool themeCut: false
  property real themeCutProgress: 0
  // A new palette restyles the whole shell in the frame it lands, and an
  // animation started in that frame begins already advanced by its length,
  // about 40% of the fade. The reveal starts two frames later instead.
  property int revealDelayFrames: 0
  readonly property bool revealing: revealDelayFrames > 0 || themeFade.running || themeCutReveal.running || startupRevealing
  // The outgoing frame reached, or failed to reach, the screen.
  signal coverPresented()
  readonly property var backgroundService: host && host.services ? host.firstPartyServiceFor("reynard.background") : null
  readonly property bool backgroundActive: !!backgroundService && !backgroundService.suspended
  readonly property bool backgroundReady: backgroundActive && backgroundService.ready !== false
  readonly property bool startupBackgroundReady: backgroundReady || (backgroundActive && backgroundService.startupReady === true)

  // The apps of the last session open behind the startup cover. How far they are, and
  // whether to open them at all is asked, is Hyprland's to say (reopen.lua), which
  // wrote it before it started this shell.
  property var session: null
  readonly property bool sessionWaiting: startupPending && !!session && session.login === true && (session.state === "opening" || session.state === "ask")
  onSessionWaitingChanged: revealStartup()
  // It takes a moment to be worth a word about.
  property bool sessionShown: false
  property bool sessionSlow: false
  readonly property int sessionReady: session && session.apps ? session.apps.filter(function(app) { return app.state !== "waiting" }).length : 0
  onSessionReadyChanged: {
    sessionSlow = false
    if (sessionSlowTimer.running) sessionSlowTimer.restart()
  }

  Timer {
    interval: 400
    running: root.sessionWaiting && !root.sessionShown && root.session.apps.length > 0
    onTriggered: root.sessionShown = true
  }

  Timer {
    id: sessionSlowTimer
    interval: 5000
    running: root.sessionShown && root.sessionWaiting && !root.sessionSlow
    onTriggered: root.sessionSlow = true
  }

  FileView {
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/reynard-session.json"
    blockLoading: true
    watchChanges: root.startupPending
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        root.session = JSON.parse(text())
      } catch (e) {
        root.session = null
      }
    }
  }

  function finishStartup() {
    if (!cover || !startupSettled) return
    var registry = host ? host.pluginRegistry : null
    var backgroundId = registry ? registry.resolveEnabledId("reynard.background") : ""
    var disabled = registry && registry.installedPlugins[backgroundId] && !registry.isEnabled(backgroundId)
    if (!startupBackgroundReady && !disabled) return
    cover = false
    if (!themeToken) themeBackground = ""
    startupMediaReady = true
    revealStartup()
  }

  function revealStartup() {
    if (!startupPending || startupRevealing || sessionWaiting || !startupMediaReady || !desktopReady || startupReadyFrames < 2) return
    if (startupCoverLoader.active && (!startupCover || !startupCover.readyToReveal)) return
    startupRevealing = true
    console.log("reynard-shell startup-reveal-start")
    if (startupCover) {
      startupCover.revealRequested()
    } else {
      endStartup()
    }
  }

  function endStartup() {
    if (!startupPending && !startupRevealing) return
    startupRevealing = false
    startupPending = false
    if (startupNoIntro) {
      const sid = Quickshell.env("REYNARD_SESSION_ID") || Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
      if (sid && !sessionConsumed) sessionMarker.setText(sid + "\n")
    }
    releaseStartupIntro()
    console.log("reynard-shell startup-reveal-done")
  }

  property bool startupIntroReleased: false
  property bool startupVideoShown: false

  function releaseStartupIntro() {
    if (startupIntroReleased || !startupVideoShown) return
    startupIntroReleased = true
    peltIntroPlaySocket.connected = true
  }

  // Release a held login intro (pelt intro --hold) the instant the startup
  // cover finishes clearing so the video starts cleanly without overlapping
  // the fading REYNARD wordmark.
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

  onDesktopReadyChanged: {
    if (desktopReady && startupPending) console.log("reynard-shell startup-desktop-ready")
    revealStartup()
  }
  onStartupMediaReadyChanged: {
    if (startupMediaReady && startupPending) console.log("reynard-shell startup-media-ready")
  }

  // The in-process startup cover draws the boot splash's look (theme splash
  // background and accent logo, or first-boot setup picture) on
  // WlrLayer.Overlay ("reynard-background") while startupPending is true,
  // taking over seamlessly from Hyprland's misc:startup_hold_layer without
  // spawning a second Quickshell process. Mounting it immediately releases
  // startup_hold_layer so Hyprland delivers full-rate frame callbacks to the
  // desktop layers rendering underneath. Once revealed, the Loader deactivates
  // and frees the cover completely.
  property bool startupRevealing: false
  // Frames drawn since the desktop became ready, so the reveal shows it whole.
  property int startupReadyFrames: 0

  FrameAnimation {
    running: root.startupPending && root.desktopReady && root.startupReadyFrames < 2
    onTriggered: {
      root.startupReadyFrames += 1
      if (root.startupReadyFrames === 2) root.revealStartup()
    }
  }

  // What the intro needs of the cover, which is gone once it has lifted.
  component StartupCover: Item {
    property bool readyToReveal: false
    signal revealRequested()
  }

  readonly property StartupCover startupCover: startupCoverLoader.item as StartupCover

  Loader {
    id: startupCoverLoader
    active: root.startupPending
    sourceComponent: StartupCover {
      id: startupCoverRoot

      property real logoOpacity: 1
      property real coverOpacity: 1
      property bool coverGraceElapsed: false

      readyToReveal: {
        if (coverGraceElapsed || startupCovers.instances.length === 0) return true
        for (const panel of startupCovers.instances) {
          if (!panel.presented) return false
        }
        return true
      }

      onReadyToRevealChanged: {
        if (readyToReveal) {
          console.log("reynard-shell startup-cover-ready grace=" + coverGraceElapsed)
          root.revealStartup()
        }
      }

      onRevealRequested: {
        if (Style.reduceMotion) {
          root.endStartup()
          return
        }
        startupCoverReveal.start()
      }

      readonly property var firmwareSplash: SplashScale.parseFirmwareSplash(splashScaleFile.text())

      // The scales rouse read from the ESP file the initramfs start script
      // copied to /run/reynard-splash/scale (one "<mode> <scale>" line per
      // monitor), keyed by mode, in rouse's order before the firmware hint
      // and the DPI rule below.
      readonly property var splashScales: SplashScale.parseSplashScales(splashScaleMapFile.text())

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

      // If Hyprland monitor metadata is unavailable (e.g. offscreen tests),
      // do not hold up reveal past a brief grace window.
      Timer {
        interval: 250
        running: !startupCoverRoot.readyToReveal
        onTriggered: startupCoverRoot.coverGraceElapsed = true
      }

      // Two-stage dissolve through the splash background: the REYNARD
      // wordmark clears completely first so it never ghosts over the incoming
      // desktop/intro, then the background veil lifts as the held intro starts.
      SequentialAnimation {
        id: startupCoverReveal

        NumberAnimation {
          target: startupCoverRoot
          property: "logoOpacity"
          to: 0
          duration: root.startupSetupPicture ? 0 : Style.duration(160)
          easing.type: Easing.OutCubic
        }

        PauseAnimation {
          duration: root.startupSetupPicture ? 0 : Style.duration(40)
        }

        ScriptAction {
          script: root.releaseStartupIntro()
        }

        NumberAnimation {
          target: startupCoverRoot
          property: "coverOpacity"
          to: 0
          duration: Style.duration(280)
          easing.type: Easing.OutCubic
        }

        ScriptAction {
          script: root.endStartup()
        }
      }

      Variants {
        id: startupCovers
        model: Quickshell.screens

        PanelWindow {
          id: startupCoverPanel

          required property var modelData
          readonly property real splashUnit: startupCoverRoot.splashUnitFor(Hyprland.monitorFor(modelData))
          property int presentedFrames: 0
          readonly property bool presented: visible && presentedFrames >= 1

          screen: modelData
          visible: splashUnit > 0
          color: "transparent"
          anchors { top: true; bottom: true; left: true; right: true }
          exclusionMode: ExclusionMode.Ignore
          WlrLayershell.layer: WlrLayer.Overlay
          WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
          WlrLayershell.namespace: "reynard-background"

          onPresentedChanged: if (presented) root.revealStartup()

          FrameAnimation {
            running: startupCoverPanel.visible && startupCoverPanel.presentedFrames < 1
            onTriggered: startupCoverPanel.presentedFrames += 1
          }

          MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            cursorShape: root.sessionShown ? Qt.ArrowCursor : Qt.BlankCursor
          }

          Component.onCompleted: {
            Commons.Color.colorsFile.waitForJob()
            if ("cursorShape" in WlrLayershell) WlrLayershell["cursorShape"] = Qt.BlankCursor
          }

          Connections {
            target: root
            function onSessionShownChanged() {
              if ("cursorShape" in startupCoverPanel.WlrLayershell) startupCoverPanel.WlrLayershell["cursorShape"] = Qt.ArrowCursor
            }
          }

          Rectangle {
            anchors.fill: parent
            color: Commons.Color.splashBackground
            opacity: startupCoverRoot.coverOpacity

            Image {
              anchors.fill: parent
              visible: !!root.startupSetupPicture
              source: root.startupSetupPicture ? Util.fileUrl(root.startupSetupPicture) : ""
              fillMode: Image.PreserveAspectFit
              smooth: false
              cache: false
            }

            Loader {
              id: startupCoverLogo
              active: !root.startupSetupPicture
              anchors.centerIn: parent
              opacity: startupCoverRoot.logoOpacity
              layer.enabled: true
              width: Math.min(880, Math.max(0, parent.width / startupCoverPanel.splashUnit - 80)) * startupCoverPanel.splashUnit
              height: width * 156 / 880
              source: Util.fileUrl(Quickshell.env("REYNARD_PATH") + "/default/splash/ui/Logo.qml")
              // The boot screen's own logo, outside the shell.
              readonly property var logoItem: item
              onLoaded: {
                logoItem.color = Qt.binding(() => Commons.Color.splashAccent)
              }
            }

            Loader {
              anchors.fill: parent
              active: root.sessionShown
              opacity: startupCoverRoot.logoOpacity
              sourceComponent: SessionStatus {
                intro: root
                appLibrary: root.host ? root.host.appLibrary : null
                logoBottom: root.startupSetupPicture ? height * 0.6 : startupCoverLogo.y + startupCoverLogo.height
                Component.onCompleted: shown = true
              }
            }
          }
        }
      }
    }
  }

  onStartupBackgroundReadyChanged: finishStartup()
  onBackgroundReadyChanged: {
    if (themeFinishing && backgroundReady) revealTheme()
  }
  Connections {
    target: root.host && root.host.pluginRegistry ? root.host.pluginRegistry : null
    function onPluginsChanged() { root.finishStartup() }
  }

  function prepareTheme(fromPath, token, colors, shell) {
    framePoll.stop()
    frameStatus.consecutiveFailures = 0
    themeFade.stop()
    themeCutReveal.stop()
    revealDelayFrames = 0
    themeCut = false
    themeCutProgress = 0
    themeToken = token
    transitionToken = token
    if (themeBackground !== fromPath) {
      themeNativeSize = backgroundService && backgroundService.nativeSizes ? backgroundService.nativeSizes[backgroundService.displayedBackground] : null
    }
    themeBackground = fromPath
    themeColors = colors
    themeShell = shell
    themeOpacity = 1
    themeFinishing = false
    themeFallback.restart()
  }

  function revealTheme() {
    if (!themeToken && !cover) return
    themeFinishing = false
    framePoll.stop()
    frameStatus.consecutiveFailures = 0
    themeFallback.stop()
    // A background change keeps the theme, so it hands over no palette.
    if (themeToken && (themeColors || themeShell)) {
      Commons.Color.loadColors(Util.decodeBase64(themeColors))
      Commons.Color.loadShell(Util.decodeBase64(themeShell))
      Style.scheduleRefresh()
    }
    cover = false
    themeToken = ""
    themeColors = ""
    themeShell = ""
    if (startupPending) {
      // The login reveal starts on moving video, without showing its final still.
      themeBackground = ""
      startupMediaReady = true
      revealStartup()
    } else {
      revealDelayFrames = 2
    }
  }

  // Pelt hands the desktop back to the shell when an intro ends or is cut
  // short, and the new still may still be decoding then.
  function finishTheme(token, cut) {
    if (token !== themeToken) return
    themeCut = !!cut
    if (backgroundReady || !backgroundService) revealTheme()
    else themeFinishing = true
  }

  function themeStatus(token) {
    return token === transitionToken && (themeToken || revealing) ? "pending" : "ready"
  }

  function themeCoverStatus(token) {
    if (token !== themeToken) return "superseded"
    if (!themeBackground) return "ready"
    for (const panel of covers.instances) {
      if (panel.coverFailed) return "error"
      if (!panel.coverReady) return "loading"
    }
    return covers.instances.length > 0 ? "ready" : "loading"
  }

  function cancelTheme() {
    themeFinishing = false
    framePoll.stop()
    frameStatus.consecutiveFailures = 0
    themeFallback.stop()
    themeFade.stop()
    themeCutReveal.stop()
    revealDelayFrames = 0
    themeCut = false
    themeCutProgress = 0
    themeToken = ""
    transitionToken = ""
    themeBackground = ""
    themeColors = ""
    themeShell = ""
  }

  // A missing wallpaper or failed plugin must not leave applications hidden. Apps that
  // are still opening are waited for beyond it.
  property bool startupLate: false
  Timer {
    interval: 10000
    running: root.startupPending
    onTriggered: root.startupLate = true
  }
  Timer {
    interval: 1
    running: root.startupLate && root.startupPending && !root.sessionWaiting && !root.startupRevealing
    onTriggered: {
      root.cover = false
      if (!root.themeToken) root.themeBackground = ""
      root.startupMediaReady = true
      root.endStartup()
    }
  }

  NumberAnimation {
    id: themeFade
    target: root
    property: "themeOpacity"
    to: 0
    duration: Style.duration(420)
    easing.type: Easing.OutCubic
    onFinished: root.themeBackground = ""
  }

  // Matches the background service's own transition.
  NumberAnimation {
    id: themeCutReveal
    target: root
    property: "themeCutProgress"
    from: 0
    to: 1
    duration: Style.duration(840)
    easing.type: Easing.OutCubic
    onFinished: {
      root.themeBackground = ""
      root.themeCut = false
      root.themeCutProgress = 0
    }
  }

  FrameAnimation {
    running: root.revealDelayFrames > 0
    onTriggered: {
      root.revealDelayFrames -= 1
      if (root.revealDelayFrames > 0) return
      if (root.themeCut) themeCutReveal.restart()
      else themeFade.restart()
    }
  }

  Timer {
    id: themeFallback
    interval: 10000
    onTriggered: root.revealTheme()
  }

  // A renderer left over from another intro can first fade from its still.
  // Keep that preparation hidden until the actual video is fully revealed.
  // Stop once nothing is covered: a still wallpaper never reports video.
  Timer {
    id: framePoll
    interval: 50
    repeat: true
    onTriggered: {
      if (!root.cover && !root.themeToken) stop()
      else if (!frameStatus.running) frameStatus.running = true
    }
  }

  Process {
    id: frameStatus
    command: ["pelt", "render-status"]
    property string token: ""
    property int consecutiveFailures: 0
    onStarted: token = root.themeToken
    stdout: StdioCollector { id: frameStatusOut }
    onExited: function(exitCode) {
      if (token !== root.themeToken || (!token && !root.cover)) return
      if (exitCode !== 0) {
        if (root.startupPending && !root.themeToken) {
          // While reynard-theme-bg-boot-intro is still starting or probing Pelt,
          // keep waiting for the first video frame; introProc.onExited restores
          // the still wallpaper if no intro plays.
          if (introProc.running) return
          framePoll.stop()
          root.finishStartup()
          return
        }
        consecutiveFailures += 1
        if (consecutiveFailures >= 5) {
          framePoll.stop()
          root.revealTheme()
        }
        return
      }
      consecutiveFailures = 0
      try {
        const status = JSON.parse(frameStatusOut.text)
        if (status.kind === "video" && status.ready && !status.has_transition
            && ((root.startupPending && !root.themeToken) || status.time_pos > 0)) {
          if (root.startupPending && !root.themeToken) root.startupVideoShown = true
          root.revealTheme()
        }
      } catch (e) {}
    }
  }

  // A shell restart shares this compositor session; a new login does not.
  FileView {
    id: sessionMarker
    path: Quickshell.env("HOME") + "/.local/state/reynard/background-intro.session-id"
    blockLoading: true
    watchChanges: false
    printErrors: false
  }

  Process {
    id: startupBackground
    command: ["readlink", "-f", Quickshell.env("HOME") + "/.local/state/reynard/current/background"]
    stdout: StdioCollector { id: startupBackgroundOut }
    onExited: function(exitCode) {
      var path = String(startupBackgroundOut.text || "").trim()
      if (exitCode === 0 && root.cover && !root.startupPending && !root.themeToken && !Util.isVideoPath(path))
        root.themeBackground = path
    }
  }

  Component.onCompleted: {
    checked = true
    if (!startupBackgroundPath && !startupPending) startupBackground.running = true
    if (!startupNoIntro) introProc.running = true
  }

  onBackgroundActiveChanged: {
    if (!backgroundActive && checked) {
      if (cover || themeToken) {
        frameStatus.consecutiveFailures = 0
        framePoll.start()
        if (!frameStatus.running) frameStatus.running = true
      }
    }
  }

  Variants {
    id: covers
    model: Quickshell.screens

    PanelWindow {
      id: panel
      required property var modelData
      property int coverFrames: 0
      readonly property bool coverReady: outgoingFrame.status === Image.Ready && coverFrames >= 2
      readonly property bool coverFailed: outgoingFrame.status === Image.Error
      onCoverReadyChanged: root.coverPresented()
      onCoverFailedChanged: root.coverPresented()
      screen: modelData
      visible: (!root.startupPending && root.cover) || root.themeBackground !== ""
      // Keep the window transparent throughout the fade. Paint the startup
      // color inside it so changing the window format cannot flash black.
      color: "transparent"
      mask: Region {}
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "reynard-background"

      Rectangle {
        anchors.fill: parent
        visible: root.cover
        color: Commons.Color.background
      }

      // The outgoing wallpaper as it stood: with the bar's mist over it where
      // the bar had one. This window sits above the bar's own mist, so a mist
      // left to that one would drop out for as long as the cover is up.
      Item {
        id: outgoing
        anchors.fill: parent
        opacity: root.themeOpacity
        // Fading, the still and its mist go as one picture: faded each on
        // its own, the mist over them would thin halfway through and thicken
        // again.
        layer.enabled: (root.themeCut && root.themeCutProgress > 0) || (coverMist.visible && root.themeOpacity < 1)
        layer.smooth: true
        layer.effect: root.themeCut ? cutEffect : null

        Component {
          id: cutEffect
          MultiEffect {
            maskEnabled: true
            maskInverted: true
            maskSource: cutMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 0.02
          }
        }

        Image {
          id: outgoingFrame
          anchors.fill: parent
          source: root.themeBackground ? Util.fileUrl(root.themeBackground) : ""
          sourceSize: {
            var w = Math.ceil((parent.width || panel.modelData.width) * panel.modelData.devicePixelRatio)
            var h = Math.ceil((parent.height || panel.modelData.height) * panel.modelData.devicePixelRatio)
            var native = root.themeNativeSize
            return native && (native.width < w || native.height < h) ? Qt.size(native.width, native.height) : Qt.size(w, h)
          }
          fillMode: Image.PreserveAspectCrop
          // Start decoding while the remaining theme configs render.
          asynchronous: true
          // One-shot cover snapshots are unlinked once settled; keep them out of QQuickPixmapCache.
          cache: false
          onStatusChanged: panel.coverFrames = 0
        }

        EdgeMist {
          id: coverMist
          readonly property var bar: root.host && root.host.bar && typeof root.host.bar.mistDepthFor === "function" ? root.host.bar : null
          readonly property int depth: bar ? bar.mistDepthFor(panel.screen) : 0
          // Not over the startup cover, which the bar's own mist maps above.
          visible: !!bar && !root.cover && bar.requestedTransparent && !bar.barHidden && bar.mistLevel > 0 && outgoingFrame.status === Image.Ready
          opacity: bar ? bar.mistLevel : 0
          tint: bar ? bar.background : "black"
          edge: bar ? bar.position : "top"
          x: edge === "right" ? parent.width - width : 0
          y: edge === "bottom" ? parent.height - height : 0
          width: vertical ? depth : parent.width
          height: vertical ? parent.height : depth
        }
      }

      // The background service's reveal band, opening a hole in the cover.
      Item {
        id: cutMask
        anchors.fill: parent
        visible: false
        layer.enabled: root.themeCut

        readonly property real slant: -0.18
        readonly property real centerTop: width / 2 - slant * height / 2
        readonly property real centerBottom: width / 2 + slant * height / 2
        readonly property real reach: width / 2 + Math.abs(slant) * height / 2 + 4
        readonly property real spread: reach * root.themeCutProgress

        Shape {
          anchors.fill: parent
          antialiasing: true
          preferredRendererType: Shape.CurveRenderer
          ShapePath {
            fillColor: "white"
            strokeColor: "transparent"
            startX: cutMask.centerTop - cutMask.spread; startY: 0
            PathLine { x: cutMask.centerTop + cutMask.spread; y: 0 }
            PathLine { x: cutMask.centerBottom + cutMask.spread; y: cutMask.height }
            PathLine { x: cutMask.centerBottom - cutMask.spread; y: cutMask.height }
            PathLine { x: cutMask.centerTop - cutMask.spread; y: 0 }
          }
        }
      }

      // Give the ready image a frame to reach the compositor before Pelt
      // releases the shell's wallpaper underneath this cover.
      FrameAnimation {
        running: outgoingFrame.status === Image.Ready && panel.coverFrames < 2
        onTriggered: panel.coverFrames += 1
      }
    }
  }

  Process {
    id: introProc
    command: ["reynard-theme-bg-boot-intro"]
    stdout: SplitParser {
      onRead: function(line) {
        if (String(line || "").trim() === "shown" && root.startupPending && !root.themeToken && !root.startupVideoShown) {
          root.startupVideoShown = true
          root.revealTheme()
        }
      }
    }
    onExited: function(exitCode) {
      root.startupSettled = true
      root.finishStartup()
    }
  }
}
