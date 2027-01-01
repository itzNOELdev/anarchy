import QtQuick

// What everybody who isn't an administrator may do.
SettingsPage {
    pane: ""
    lists: ["permissions"]

    PermissionsGroup {
        separated: false
        footer: qsTr("For everybody who isn't an administrator, unless their own page says otherwise.")
    }
}
