pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import "NightlightModel.js" as NightlightModel
import qs.Commons

Item {
  id: root

  // Injected by reynard-shell (the first-party service loader).
  property var shell: null

  // bin/reynard-nightlight does the work and keeps the warmth chosen; the shell
  // only shows it and passes on what someone asks for here.
  property int warmth: 4000
  readonly property int dayTemperature: 6500

  property bool stateLoaded: false
  property var temperature: null
  readonly property bool warm: stateLoaded && NightlightModel.isNightlight(temperature)

  property bool hasPendingTemperature: false
  property int pendingTemperature: 0

  function refresh() {
    if (!statusProbe.running) statusProbe.running = true
  }

  function setNightlight(value: bool): void {
    applyTemperature(value ? warmth : dayTemperature)
  }

  function toggle() {
    setNightlight(!warm)
  }

  function applyTemperature(temp: int): void {
    root.temperature = temp
    root.stateLoaded = true

    if (applyProcess.running) {
      root.pendingTemperature = temp
      root.hasPendingTemperature = true
      return
    }

    runApply(temp)
  }

  function runApply(temp: int): void {
    if (temp === dayTemperature) applyProcess.command = ["reynard-nightlight", "off"]
    else if (temp === warmth) applyProcess.command = ["reynard-nightlight", "on"]
    else applyProcess.command = ["reynard-nightlight", "on", String(temp)]
    applyProcess.running = true
  }

  Process {
    id: statusProbe
    command: ["reynard-nightlight", "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        const status = NightlightModel.parseStatus(text)
        root.temperature = status.temperature
        if (status.warmth !== null) root.warmth = status.warmth
        root.stateLoaded = true
      }
    }
  }

  Process {
    id: applyProcess
    onExited: function() {
      if (root.hasPendingTemperature) {
        root.hasPendingTemperature = false
        root.runApply(root.pendingTemperature)
        return
      }

      root.refresh()
    }
  }

  Component.onCompleted: refresh()

  ShellIpc {
    target: "nightlight"

    function status(): string {
      return JSON.stringify({ enabled: root.warm, temperature: root.temperature, warmth: root.warmth })
    }

    function refresh(): void {
      root.refresh()
    }

    function enable(): string {
      root.setNightlight(true)
      return "enabled"
    }

    function disable(): string {
      root.setNightlight(false)
      return "disabled"
    }

    function toggle(): string {
      var enabling = !root.warm
      root.setNightlight(enabling)
      return enabling ? "enabled" : "disabled"
    }
    // A warmth of the caller's choosing, such as a slider's.
    function setTemperature(temp: string): string {
      var applied = NightlightModel.requestedTemperature(temp)
      if (applied === null) return "invalid"
      root.applyTemperature(applied)
      return String(applied)
    }
  }
}
