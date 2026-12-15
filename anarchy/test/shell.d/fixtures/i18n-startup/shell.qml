import QtQuick
import Quickshell
import Quickshell.Io
import "Commons" as Commons

ShellRoot {
  id: root

  // Remember the first binding evaluation, even if a later file load repairs it.
  property var first: ({})
  function remember(key, value) {
    if (root.first[key] === undefined) root.first[key] = value
    return value
  }

  property string shellText: remember("shellText", Commons.I18n.t("test.hello").arg("Ada"))
  property string shellOne: remember("shellOne", Commons.I18n.tn("test.items", 1).arg(Commons.I18n.formatNumber(1)))
  property string shellPlural: remember("shellPlural", Commons.I18n.tn("test.items", 2).arg(Commons.I18n.formatNumber(2)))
  property string unknown: remember("unknown", Commons.I18n.t("test.unknown", "explicit fallback"))
  property string unknownPlural: remember("unknownPlural", Commons.I18n.tn("test.unknown", 2, "plural fallback"))

  function snapshot() {
    return { shellText: shellText, shellOne: shellOne, shellPlural: shellPlural, unknown: unknown, unknownPlural: unknownPlural }
  }

  function report() {
    result.setText(JSON.stringify({first: root.first, current: snapshot()}))
  }

  onShellTextChanged: Qt.callLater(report)
  onShellOneChanged: Qt.callLater(report)
  onShellPluralChanged: Qt.callLater(report)
  Component.onCompleted: report()

  FileView {
    id: result
    path: Quickshell.env("ANARCHY_TEST_RESULT")
    preload: false
    printErrors: false
    blockWrites: true
  }
}
