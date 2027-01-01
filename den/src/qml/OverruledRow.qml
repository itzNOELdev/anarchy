import QtQuick

// Shown when a Hyprland file of the user's own decides something chosen on this
// page: theirs load later and win, so the choice here does nothing until the line
// there goes. The page lists "overruled".
ButtonRow {
    readonly property var decided: (backend.lists.overruled || []).filter(o => o.pane === page.pane)
    visible: decided.length > 0
    label: qsTr("Set in your own Hyprland files")
    sublabel: decided.map(o => qsTranslate("Setting", o.label)).join(", ")
    text: qsTr("Open")
    onClicked: backend.act("edit", [decided[0].file])
}
