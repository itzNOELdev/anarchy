pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DictationModel.js" as DictationModel

// Dictation on screen: the voice while it records, then that it is being
// turned into text, then what went wrong if anything did. Voxtype would draw
// its own in a second Quickshell that runs all day, so its overlay is off
// (default/voxtype/config.toml) and this reads what its daemon writes.
Item {
  id: root

  // Keeps clear of the volume and brightness display, which shares its place.
  property bool raised: false

  readonly property string folder: (Quickshell.env("XDG_RUNTIME_DIR") || "") + "/voxtype"
  property string phase: "idle"
  property bool hushed: false
  property string result: ""
  property real startedAt: 0
  property real limitSeconds: 0
  property real lastResultAt: 0
  readonly property bool shown: !hushed && (phase !== "idle" || result !== "")

  // A bar's worth of the voice, 0 to 1.
  signal heard(real level)

  function read(file) {
    file.reload()
    return file.text()
  }

  function refresh() {
    var word = read(stateFile)
    root.missing = word === ""
    // The daemon empties the file before it writes it, so nothing in it means
    // it has stopped only if that lasts.
    if (root.missing) {
      goneTimer.restart()
      return
    }
    goneTimer.stop()

    var next = DictationModel.stateFrom(word)
    var now = Date.now()
    if (next === "recording") {
      const session = DictationModel.parse(read(sessionFile))
      if (root.phase !== "recording") {
        root.result = ""
        root.startedAt = now
        root.limitSeconds = 0
        // Written once, as the recording starts.
        root.hushed = read(hushedFile) !== ""
      }
      if (session) {
        root.startedAt = session.started_at_ms || root.startedAt
        root.limitSeconds = session.max_duration_secs || 0
      }
    }
    root.phase = next
    if (next === "idle") showResult(now)
  }

  function showResult(now) {
    var outcome = DictationModel.parse(read(outcomeFile))
    if (!outcome || outcome.at_ms === root.lastResultAt) return
    root.lastResultAt = outcome.at_ms
    root.result = DictationModel.resultFor(outcome, now)
    if (root.result) resultTimer.restart()
  }

  function iconFor(result) {
    switch (result) {
    case "noSpeech":
    case "noInput": return "󰍭"
    case "copied": return "󰅌"
    case "limit": return "󰄬"
    case "": return "󰍬"
    }
    return "󰀨"
  }

  function messageFor(result) {
    switch (result) {
    case "noSpeech": return Commons.I18n.t("dictation.noSpeech")
    case "noInput": return Commons.I18n.t("dictation.noInput")
    case "copied": return Commons.I18n.t("dictation.copied")
    case "notTyped": return Commons.I18n.t("dictation.notTyped")
    case "failed": return Commons.I18n.t("dictation.failed")
    case "limit": return Commons.I18n.t("dictation.limit")
    }
    return Commons.I18n.t("dictation.transcribing")
  }

  Component.onCompleted: refresh()

  Timer {
    id: goneTimer
    interval: 150
    onTriggered: root.phase = "idle"
  }

  Timer {
    id: resultTimer
    interval: 2600
    onTriggered: root.result = ""
  }

  // Fires for anything that changes in the folder, so one watch covers all four
  // files. Watch again first, then read, or a change in between is lost.
  FileView {
    id: watcher
    path: root.folder + "/state"
    watchChanges: true
    printErrors: false
    preload: false
    onFileChanged: {
      watcher.reload()
      root.refresh()
    }
  }

  // Systemd takes the folder away with the daemon and makes a new one for the
  // next, which the watch above doesn't see. Until the daemon is back, watch
  // for the folder itself.
  property bool missing: true
  FileView {
    path: root.missing ? root.folder : ""
    watchChanges: true
    printErrors: false
    preload: false
    onFileChanged: {
      reload()
      watcher.reload()
      root.refresh()
    }
  }

  component Reader: FileView {
    printErrors: false
    preload: false
    blockAllReads: true
  }
  Reader { id: stateFile; path: root.folder + "/state" }
  Reader { id: sessionFile; path: root.folder + "/recording.json" }
  Reader { id: outcomeFile; path: root.folder + "/outcome.json" }
  Reader { id: hushedFile; path: root.folder + "/osd_suppressed" }

  // Prints the loudness a hundred times a second, only while recording. Each
  // bar is the loudest of a few of them.
  Process {
    id: listener
    property real loudest: 0
    property real reference: 0
    property int frames: 0
    command: ["voxtype-audio-bridge"]
    running: root.shown && root.phase === "recording"
    onStarted: reference = loudest = frames = 0
    stdout: SplitParser {
      onRead: line => {
        var frame = DictationModel.parse(line)
        if (!frame || typeof frame.peak !== "number") return
        listener.loudest = Math.max(listener.loudest, frame.peak)
        if (++listener.frames < DictationModel.framesPerBar) return
        listener.reference = DictationModel.referenceFor(listener.reference, listener.loudest)
        root.heard(DictationModel.barFor(listener.loudest, listener.reference))
        listener.loudest = 0
        listener.frames = 0
      }
    }
  }

  // Made for each dictation and let go after it, so it costs nothing between.
  LazyLoader {
    active: root.shown

    PanelWindow {
      id: panel

      readonly property bool recording: root.phase === "recording"
      readonly property bool busy: root.phase === "transcribing"
      readonly property int pad: Style.space(16)
      readonly property int gap: Style.space(16)
      readonly property int messageGap: Math.round(gap * 2 / 3)
      property var timing: DictationModel.timing(root.startedAt, root.limitSeconds, Date.now())

      visible: true
      anchors.bottom: true
      margins.bottom: Style.space(67) + (root.raised ? card.height + gap : 0)
      // As wide as the longest message needs: resizing the window between
      // states would show the card in the wrong place for a frame.
      implicitWidth: Style.space(480)
      implicitHeight: card.height
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      mask: Region {}
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "reynard-osd"

      // Moves the wave and the runner, about 80 times a second. An animation
      // would have Qt draw every frame the monitor can show, which at 240 Hz
      // costs twice as much to move them less than a pixel at a time, and going
      // slower than this saves nothing more.
      Timer {
        property real last: 0
        interval: 12
        repeat: true
        running: panel.recording || (panel.busy && !Style.reduceMotion)
        onRunningChanged: last = 0
        onTriggered: {
          var now = Date.now()
          var seconds = last ? (now - last) / 1000 : 0
          last = now
          if (panel.recording) wave.advance(seconds)
          else runner.travelled += seconds
        }
      }

      Timer {
        interval: 250
        repeat: true
        running: panel.recording
        onTriggered: panel.timing = DictationModel.timing(root.startedAt, root.limitSeconds, Date.now())
      }

      TextMetrics {
        id: iconMetrics
        font.family: Style.font.family
        font.pixelSize: Style.font.displayLarge
        text: root.iconFor(root.result)
      }

      TextMetrics {
        id: messageMetrics
        font.family: Style.font.family
        font.bold: true
        font.pixelSize: Style.font.title
        text: root.messageFor(root.result)
      }

      BorderSurface {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        width: card.borderLeft + panel.pad + row.width + panel.pad + card.borderRight
        height: card.borderTop + panel.pad + Style.font.displayLarge + panel.pad + card.borderBottom
        color: Util.alpha(Commons.Color.background, 0.97)
        borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2)))
        radius: Style.cornerRadius
        // Hyprland fades the window in and out, as it does every overlay.
        scale: panel.backingWindowVisible ? 1 : Style.closedScale
        Behavior on scale {
          NumberAnimation {
            duration: Style.duration(Style.openDuration)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }

        Row {
          id: row
          x: card.borderLeft + panel.pad
          anchors.verticalCenter: parent.verticalCenter
          spacing: panel.recording ? panel.gap : panel.messageGap

          Item {
            width: Math.ceil(iconMetrics.tightBoundingRect.width)
            height: Style.font.displayLarge
            anchors.verticalCenter: parent.verticalCenter
            Text {
              textFormat: Text.PlainText
              x: Math.round(-iconMetrics.tightBoundingRect.x)
              anchors.verticalCenter: parent.verticalCenter
              text: iconMetrics.text
              font: iconMetrics.font
              color: panel.recording || root.result === "failed" || root.result === "notTyped" ? Commons.Color.urgent
                : panel.busy ? Commons.Color.accent : Commons.Color.popups.text
            }
          }

          DictationWave {
            id: wave
            visible: panel.recording
            anchors.verticalCenter: parent.verticalCenter
            Connections {
              target: root
              function onHeard(level) { wave.push(level) }
            }
          }

          Text {
            visible: panel.recording
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: panel.timing.ending
              ? Commons.I18n.t("dictation.left").arg(panel.timing.clock)
              : panel.timing.clock
            font: messageMetrics.font
            color: panel.timing.ending ? Commons.Color.urgent : Commons.Color.popups.text
          }

          Text {
            id: message
            visible: !panel.recording
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: messageMetrics.text
            font: messageMetrics.font
            color: Commons.Color.popups.text

            Rectangle {
              visible: panel.busy
              anchors.top: parent.bottom
              anchors.topMargin: Style.space(3)
              width: parent.width
              height: Style.space(2)
              color: Util.alpha(Commons.Color.popups.text, 0.2)
              Rectangle {
                id: runner
                width: Math.round(parent.width / 3)
                height: parent.height
                color: Commons.Color.accent
                // Seconds under way; there and back takes 1.4 of them.
                property real travelled: 0
                x: (message.width - width) * (1 - Math.cos(travelled * Math.PI / 0.7)) / 2
              }
            }
          }
        }
      }
    }
  }
}
