import QtQuick

// The DNS choice, with a field under it for Custom's servers. Wi-Fi and
// Ethernet both show it.
Column {
    id: root
    // Open while the servers are typed: the choice counts once they are applied.
    property bool editing: false
    readonly property bool busy: backend.busy.indexOf("dns.custom") >= 0
    readonly property bool custom: editing || backend.values["network.dns"] === "Custom"
    width: parent ? parent.width : 0

    function apply() {
        if (!busy && servers.text.trim() !== "")
            backend.act("dns.custom", [servers.text.trim()], ["dnsServers"], "wifi")
    }

    ChoiceRow {
        setting: "network.dns"
        label: qsTr("DNS servers")
        shown: root.editing ? "Custom" : value
        options: {
            const list = [{ value: "DHCP", text: qsTr("From the network") }]
            if ((backend.lists.system || {}).region === "cn" || backend.values["network.dns"] === "AliDNS")
                list.push({ value: "AliDNS", text: "AliDNS" })
            list.push({ value: "Cloudflare", text: "Cloudflare" }, { value: "Google", text: "Google" },
                      { value: "Custom", text: qsTr("Custom") })
            return list
        }
        choose: value => {
            root.editing = value === "Custom"
            if (root.editing)
                Qt.callLater(function() { servers.forceActiveFocus() })
            else
                backend.set("network.dns", value)
        }
    }
    SettingRow {
        id: serversRow
        visible: root.custom
        label: qsTr("Custom servers")
        sublabel: qsTr("Separated by spaces")
        busy: root.busy
        DenField {
            id: servers
            width: Math.max(ui.s(110), Math.min(ui.s(220), serversRow.controlRoom - applyButton.width - ui.s(8)))
            text: backend.lists.dnsServers || ""
            placeholderText: "1.1.1.1 9.9.9.9"
            onAccepted: root.apply()
            Keys.onEscapePressed: {
                root.editing = false
                text = Qt.binding(() => backend.lists.dnsServers || "")
            }
            Accessible.name: qsTr("Custom DNS servers")
        }
        DenButton {
            id: applyButton
            text: qsTr("Apply")
            enabled: !root.busy && servers.text.trim() !== "" && (root.editing || servers.text.trim() !== backend.lists.dnsServers)
            onClicked: root.apply()
        }
    }
    Connections {
        target: backend
        function onActionFinished(action, error) {
            if (action === "dns.custom" && error.length === 0)
                root.editing = false
        }
    }
}
