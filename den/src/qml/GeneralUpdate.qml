import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

SettingsPage {
    id: page
    pane: "general"
    lists: ["about", "system", "permissions", "imageStatus"]

    readonly property var about: backend.lists.about || ({})
    readonly property var img: backend.lists.imageStatus || ({})
    // What this person may do about the system: allow, ask or deny.
    readonly property string may: ((backend.lists.permissions || {}).mine || {}).update || "allow"
    readonly property string editionMay: ((backend.lists.permissions || {}).mine || {}).edition || "allow"
    readonly property bool system: may === "allow"
    readonly property bool denied: may === "deny"
    readonly property var updates: backend.lists.updates || ({})
    readonly property bool checking: backend.busy.indexOf("list:updates") >= 0

    readonly property string reqChannel: img.channel || about.channel || "stable"
    readonly property string bootedChannel: img.bootedChannel || reqChannel
    readonly property string editionLabel: (img.edition && img.edition !== "unknown" ? img.edition.toUpperCase() : "SX")
    readonly property string mode: img.mode || "plain"
    readonly property var addList: (img.packages || {}).add || []
    readonly property var removeList: (img.packages || {}).remove || []
    readonly property bool hasPendingPackages: img.pendingPackages === true
    readonly property bool hasPendingCustom: img.pendingCustom === true
    readonly property bool restartPending: img.restartPending === true
    readonly property string lastError: img.lastError || ""
    readonly property string stateError: img.error || ""
    readonly property bool isCustom: mode === "custom"
    readonly property bool isDev: reqChannel === "dev"

    property bool showLatestWarning: false

    function channelTitle(ch) {
        if (ch === "latest") return qsTr("Latest")
        if (ch === "dev") return qsTr("Dev")
        return qsTr("Stable")
    }

    function pkgSummary(add, rem) {
        var parts = []
        for (var i = 0; i < add.length; i++) parts.push("+" + add[i])
        for (var j = 0; j < rem.length; j++) parts.push("-" + rem[j])
        return parts.join(", ")
    }

    readonly property string currentBootText: {
        var label = channelTitle(bootedChannel) + " · " + editionLabel
        if (img.sourceRevision && bootedChannel !== "stable")
            return label + " (" + img.sourceRevision.substring(0, 9) + (bootedChannel === "dev" ? qsTr(" · local") : "") + ")"
        if (img.osVersion)
            return label + " (" + img.osVersion + ")"
        if (isCustom)
            return label + qsTr(" (custom recipe)")
        return label
    }

    readonly property string nextBootText: {
        if (restartPending) {
            var ch = channelTitle(reqChannel) + " · " + editionLabel
            var sum = pkgSummary(addList, removeList)
            if (isCustom) return ch + qsTr(" (custom · staged)")
            return sum.length > 0 ? ch + " (" + sum + ")" : ch + qsTr(" (staged)")
        }
        if (img.pendingChannelSwitch)
            return qsTr("Pending switch: %1 · %2").arg(channelTitle(reqChannel)).arg(editionLabel)
        if (hasPendingPackages)
            return qsTr("Draft: %1").arg(pkgSummary(addList, removeList))
        if (hasPendingCustom)
            return qsTr("Draft: updated Containerfile")
        if (isDev)
            return qsTr("Manual rebuild only")
        if (isCustom)
            return qsTr("Tracks newest verified %1 base").arg(channelTitle(reqChannel))
        return qsTr("Same as this boot")
    }

    readonly property string bannerKind: {
        if (stateError.length > 0 || lastError.length > 0) return "err"
        if (denied) return "err"
        if (showLatestWarning) return "warn"
        if (restartPending) return "ok"
        if (hasPendingPackages || hasPendingCustom) return "warn"
        return ""
    }

    readonly property string bannerTitle: {
        if (stateError.length > 0) return qsTr("System image configuration needs attention")
        if (lastError.length > 0) return qsTr("Last build failed — current system kept")
        if (denied) return qsTr("System updates are restricted")
        if (showLatestWarning) return qsTr("Latest builds from main without release testing")
        if (restartPending) return qsTr("New system ready for next boot")
        if (hasPendingPackages) return qsTr("Unbuilt package changes saved")
        if (hasPendingCustom) return qsTr("Unbuilt Containerfile changes saved")
        return ""
    }

    readonly property string bannerBody: {
        if (stateError.length > 0) return stateError
        if (lastError.length > 0) return lastError
        if (denied) return qsTr("An administrator manages system updates, channels, and image packages on this computer.")
        if (showLatestWarning) return qsTr("CI may still be running or may have failed. Commits are fetched over HTTPS without cryptographic signatures. Building requires ~18 GiB free space.")
        if (restartPending) return qsTr("Staged image passed validation and lint. Your running desktop stays intact until you restart.")
        if (hasPendingPackages) return qsTr("Requested edits are stored in /etc/reynard/image/packages.json and will apply after you build and restart.")
        if (hasPendingCustom) return qsTr("Your edited Containerfile will apply after you build and restart.")
        return ""
    }

    // Refresh when the window regains focus after a floating terminal finishes (no polling).
    Connections {
        target: Qt.application
        function onStateChanged(state) {
            if (state === Qt.ApplicationActive)
                backend.load("imageStatus")
        }
    }

    // Inline status banner (approved 720px normal-width layout).
    Rectangle {
        visible: page.bannerKind.length > 0
        Layout.fillWidth: true
        implicitHeight: bannerCol.implicitHeight + ui.s(20)
        radius: theme.radius
        color: page.bannerKind === "err" ? ui.alpha("#d46a7a", theme.dark ? 0.16 : 0.12)
             : page.bannerKind === "ok"  ? ui.alpha("#58a888", theme.dark ? 0.16 : 0.12)
             : ui.alpha("#d9a23b", theme.dark ? 0.16 : 0.12)
        border.width: 1
        border.color: page.bannerKind === "err" ? ui.alpha("#d46a7a", 0.6)
                    : page.bannerKind === "ok"  ? ui.alpha("#58a888", 0.6)
                    : ui.alpha("#d9a23b", 0.6)

        ColumnLayout {
            id: bannerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: ui.s(12)
            spacing: ui.s(4)
            Text {
                text: page.bannerTitle
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                font.family: ui.font
                font.pixelSize: ui.body
                font.bold: true
                color: page.bannerKind === "err" ? (theme.dark ? "#f28b99" : "#8a1f32")
                     : page.bannerKind === "ok"  ? (theme.dark ? "#7fd4b0" : "#185d43")
                     : (theme.dark ? "#f0c674" : "#7a4f0a")
                textFormat: Text.PlainText
            }
            Text {
                text: page.bannerBody
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                font.family: ui.font
                font.pixelSize: ui.caption
                color: ui.fg
                textFormat: Text.PlainText
            }
        }
    }

    SettingsGroup {
        title: qsTr("System State")
        separated: false
        InfoRow {
            label: qsTr("This boot")
            value: page.currentBootText
            sublabel: page.restartPending ? qsTr("Running right now")
                    : page.isCustom ? qsTr("Built from /etc/reynard/image/Containerfile")
                    : page.bootedChannel === "stable" && !page.img.local ? qsTr("Verified signed image from ghcr.io/reynard-linux")
                    : page.bootedChannel === "dev" ? qsTr("Local snapshot built on release Fedora base")
                    : qsTr("Built locally on release Fedora base")
        }
        InfoRow {
            visible: !page.denied
            label: qsTr("Next boot")
            value: page.nextBootText
            sublabel: page.restartPending ? qsTr("Staged — activates on restart")
                    : (page.hasPendingPackages || page.hasPendingCustom) ? qsTr("Not built or staged yet")
                    : page.isDev ? qsTr("reynard update skips image work on Dev")
                    : ""
        }
    }

    SettingsGroup {
        title: qsTr("Updates")
        footer: page.system ? qsTr("Updates run in a terminal so you can follow along and answer any questions. Reynard updates the system, its apps, and itself together.")
                            : qsTr("An administrator updates the system. Here you update your own apps and tools, in a terminal where you can follow along.")

        SettingRow {
            visible: page.showLatestWarning
            label: qsTr("Confirm channel switch")
            DenButton {
                text: qsTr("Cancel")
                onClicked: page.showLatestWarning = false
            }
            DenButton {
                text: qsTr("Switch to Latest")
                highlighted: true
                onClicked: {
                    page.showLatestWarning = false
                    backend.act("launch", ["imageChannelLatest"])
                }
            }
        }

        ButtonRow {
            visible: page.restartPending && !page.showLatestWarning
            label: qsTr("Restart to finish updating")
            text: qsTr("Restart Now")
            highlighted: true
            onClicked: backend.act("launch", ["imageRestart"])
        }

        SettingRow {
            visible: page.lastError.length > 0 && !page.restartPending && !page.showLatestWarning
            label: qsTr("Retry after reviewing log")
            DenButton {
                text: qsTr("View Log")
                onClicked: backend.act("launch", ["imageLog"])
            }
            DenButton {
                text: qsTr("Retry Build")
                highlighted: true
                onClicked: backend.act("launch", ["imageBuild"])
            }
        }

        ButtonRow {
            visible: (page.hasPendingPackages || page.hasPendingCustom || page.isDev) && !page.restartPending && page.lastError.length === 0 && !page.denied && !page.showLatestWarning
            label: page.isDev ? qsTr("Image updates paused on Dev") : qsTr("Rebuild available: changes saved")
            sublabel: page.isDev ? qsTr("Your checkout is never pulled or modified automatically") : ""
            text: qsTr("Build Now")
            highlighted: true
            onClicked: backend.act("launch", ["imageBuild"])
        }

        ButtonRow {
            visible: page.system && !page.restartPending && !page.isDev
            label: page.checking ? qsTr("Checking…")
                 : !page.updates.checked ? qsTr("Check whether an update is waiting")
                 : page.updates.available ? qsTr("An update is available")
                 : qsTr("Reynard is up to date")
            sublabel: page.updates.checked && page.updates.available ? (page.updates.text || "") : ""
            text: qsTr("Check Now")
            busy: page.checking
            onClicked: backend.load("updates")
        }

        ButtonRow {
            label: page.system ? qsTr("Update the system") : qsTr("Update your own apps")
            sublabel: page.denied ? qsTr("Flatpak, mise tools, and user settings") : ""
            text: qsTr("Update Now")
            highlighted: page.updates.available === true && !page.restartPending && !page.hasPendingPackages && !page.hasPendingCustom
            onClicked: backend.act("launch", ["update"])
        }

        ButtonRow {
            visible: page.may === "ask"
            label: qsTr("System")
            sublabel: qsTr("Asks for an administrator's password")
            text: qsTr("Update System")
            onClicked: backend.act("launch", ["imageUpdate"])
        }

        ButtonRow {
            visible: page.denied
            label: qsTr("System image update")
            sublabel: qsTr("Not allowed for this account")
            text: qsTr("Update System")
            enabled: false
        }
    }

    SettingsGroup {
        title: qsTr("System Image")

        InfoRow {
            label: qsTr("Channel")
            value: page.denied ? qsTr("%1 (read-only)").arg(page.channelTitle(page.reqChannel))
                               : page.channelTitle(page.reqChannel)
        }
        InfoRow {
            visible: page.isDev && (page.img.devCheckout || "").length > 0
            label: qsTr("Checkout")
            value: page.img.devCheckout || ""
        }
        InfoRow {
            visible: (page.img.desktopLink || "").length > 0
            label: qsTr("Desktop link")
            value: page.img.desktopLink || ""
            sublabel: qsTr("Independent from the system image channel")
        }
        InfoRow {
            visible: page.isCustom
            label: qsTr("Mode")
            value: qsTr("Custom Containerfile")
        }
        InfoRow {
            visible: page.addList.length > 0 && !page.isCustom
            label: qsTr("Added packages")
            value: page.addList.join(", ")
        }
        InfoRow {
            visible: page.removeList.length > 0 && !page.isCustom
            label: qsTr("Removed packages")
            value: page.removeList.join(", ")
        }
        InfoRow {
            visible: page.isCustom && (page.addList.length > 0 || page.removeList.length > 0)
            label: qsTr("Frozen list")
            value: qsTr("%1 (unused)").arg(page.pkgSummary(page.addList, page.removeList))
        }
        InfoRow {
            visible: !page.isCustom && page.addList.length === 0 && page.removeList.length === 0
            label: qsTr("Package list")
            value: page.denied ? qsTr("Default (read-only)") : qsTr("Default")
        }

        ButtonRow {
            visible: !page.denied && !page.isCustom
            label: qsTr("Package list")
            sublabel: qsTr("Edit additions and removals in a terminal")
            text: qsTr("Edit List")
            onClicked: backend.act("launch", ["imageEditList"])
        }

        ButtonRow {
            visible: !page.denied && !page.isCustom && page.system
            label: qsTr("Custom Containerfile")
            sublabel: qsTr("One-way conversion for changes the list cannot express")
            text: qsTr("Convert…")
            onClicked: backend.act("launch", ["imageCustom"])
        }

        SettingRow {
            visible: !page.denied && page.isCustom
            label: qsTr("Recipe")
            sublabel: qsTr("add/remove are disabled while custom mode is active")
            DenButton {
                text: qsTr("Turn Off")
                onClicked: backend.act("launch", ["imageCustomOff"])
            }
            DenButton {
                text: qsTr("Edit Recipe")
                onClicked: backend.act("launch", ["imageCustom"])
            }
        }

        ButtonRow {
            visible: !page.denied && page.reqChannel === "stable" && page.editionMay !== "deny" && !page.showLatestWarning
            label: qsTr("Switch to Latest")
            sublabel: qsTr("Follow main and rebuild changed apps locally")
            text: qsTr("Preview…")
            onClicked: page.showLatestWarning = true
        }

        ButtonRow {
            visible: !page.denied && page.reqChannel === "latest" && page.editionMay !== "deny"
            label: qsTr("Return to Stable")
            sublabel: qsTr("Switch back to tested signed releases")
            text: qsTr("Switch to Stable")
            onClicked: backend.act("launch", ["imageChannelStable"])
        }

        InfoRow {
            visible: page.lastError.length > 0 && (page.img.lastErrorTime || "").length > 0
            label: qsTr("Last failure")
            value: page.img.lastErrorTime || ""
        }
    }

    SettingsGroup {
        ButtonRow {
            visible: (backend.lists.system || {}).themeExtras === true
            label: qsTr("Themes you installed")
            sublabel: qsTr("Get the latest versions from where they came from")
            text: qsTr("Update Themes")
            onClicked: backend.act("launch", ["themeUpdate"])
        }
        ButtonRow {
            visible: (backend.lists.system || {}).iconExtras === true
            label: qsTr("Icon sets you installed")
            sublabel: qsTr("Get the latest versions from where they came from")
            text: qsTr("Update Icon Sets")
            onClicked: backend.act("launch", ["iconsUpdate"])
        }
        ButtonRow {
            label: qsTr("Mise tools")
            sublabel: qsTr("Update runtimes and developer tools managed by mise")
            text: qsTr("Update Tools")
            onClicked: backend.act("launch", ["miseUpdate"])
        }
        ButtonRow {
            label: qsTr("Clock")
            keywords: qsTr("time date sync")
            sublabel: qsTr("If the time is off, sync it with the internet again")
            text: qsTr("Fix the Time")
            onClicked: backend.act("restart.clock", [])
        }
        ButtonRow {
            label: qsTr("Firmware")
            sublabel: qsTr("Updates for your computer's hardware, from fwupd")
            text: qsTr("Update Firmware")
            onClicked: backend.act("launch", ["firmware"])
        }
    }
}
