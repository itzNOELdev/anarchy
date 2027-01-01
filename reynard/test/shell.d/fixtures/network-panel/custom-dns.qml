import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "network" as Network

ShellRoot {
  id: test
  property bool failed: false
  property int step: 0
  function check(ok, message) {
    if (!ok) {
      failed = true
      console.info("RESULT fail " + message)
    }
  }

  Item {
    Network.Panel {
      id: panel
      bar: Ui.BarHost {
        foreground: Commons.Color.foreground
        barForeground: Commons.Color.foreground
        urgent: Commons.Color.urgent
        fontFamily: Style.font.family
        position: "top"
        barSize: 24
        vertical: false
        foregroundAnimationEnabled: false
        activePopout: null
        function requestPopout(owner) { activePopout = owner }
        function releasePopout(owner) { activePopout = null }
        function registerClickTarget(target) {}
        function unregisterClickTarget(target) {}
        function hideTooltip(target) {}
        function showTooltip(target, text) {}
      }
    }
  }

  // Each step waits for the one before it to show on the panel.
  readonly property var steps: [
    { act: function() { panel.testEnsureContent(); panel.open() }, done: function() { return panel.opened && panel.dnsServers === "9.9.9.9" } },
    { act: function() { panel.setDns("Custom") }, done: function() { return panel.customDnsOpen && panel.customDnsText === "9.9.9.9" } },
    { act: function() { panel.customDnsText = "nope"; panel.applyCustomDns() }, done: function() { return panel.customDnsError === "nope is not an IP address" } },
    { act: function() {
        test.check(panel.customDnsOpen && panel.customDnsText === "nope" && panel.dnsEffective === "Custom", "a refused server stays in the field")
        panel.customDnsError = ""
        panel.customDnsText = "8.8.8.8"
        panel.applyCustomDns()
      }, done: function() { return panel.pendingDnsProvider === "" } },
    { act: function() {
        test.check(panel.customDnsOpen && panel.customDnsError === "", "a closed password prompt changes nothing")
        panel.customDnsText = " 1.1.1.1 "
        panel.applyCustomDns()
      }, done: function() { return !panel.customDnsOpen && panel.dnsServers === "1.1.1.1" } },
    { act: function() { panel.setDns("Custom"); panel.setDns("Google") }, done: function() { return !panel.customDnsOpen && panel.dnsProvider === "Google" } }
  ]
  property bool acted: false

  Timer {
    interval: 20
    running: true
    repeat: true
    onTriggered: {
      if (test.step === test.steps.length) {
        running = false
        if (!test.failed) console.info("RESULT pass")
        Qt.quit()
      } else if (!test.acted) {
        test.acted = true
        test.steps[test.step].act()
      } else if (test.steps[test.step].done()) {
        test.acted = false
        test.step++
      }
    }
  }

  Timer {
    interval: 10000
    running: true
    onTriggered: {
      test.check(false, "timed out at custom DNS step " + test.step)
      Qt.quit()
    }
  }
}
