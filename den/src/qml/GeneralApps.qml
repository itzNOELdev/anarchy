import QtQuick

SettingsPage {
    id: page
    configFiles: ["mimeapps", "terminals"]
    pane: "general"
    lists: ["fileTypes", "software", "defaultApps"]

    readonly property var typeNames: ({
        images: qsTr("Pictures"), videos: qsTr("Videos"), music: qsTr("Music"), pdf: qsTr("PDFs"),
        text: qsTr("Text files"), folders: qsTr("Folders"), archives: qsTr("Archives"), email: qsTr("Email links")
    })

    // Every menu lists only what's installed; Apps installs the rest. The
    // browser, terminal, editor, and coding agent come from defaultApps, and
    // dictation from the Apps pane.
    readonly property var commands: backend.lists.defaultApps || ({})
    function installedOf(kind, options) {
        const have = page.commands[kind] || []
        return options.filter(o => have.indexOf(o.value) >= 0)
    }
    function installedIn(category) {
        return (backend.lists.software || []).filter(i => i.installed && i.category === category)
                                             .map(i => ({ value: i.key.slice(category.length + 1), text: i.label }))
    }

    SettingsGroup {
        ChoiceRow {
            setting: "general.browser"
            label: qsTr("Web browser")
            options: page.installedOf("browser", [
                { value: "helium", text: "Helium" },
                { value: "chromium", text: "Chromium" }, { value: "chrome", text: "Google Chrome" },
                { value: "brave", text: "Brave" }, { value: "brave-origin", text: "Brave Origin" },
                { value: "edge", text: "Microsoft Edge" }, { value: "firefox", text: "Firefox" },
                { value: "zen", text: "Zen" }, { value: "ladybird", text: "Ladybird" }
            ])
        }
        ChoiceRow {
            setting: "general.terminal"
            label: qsTr("Terminal")
            options: page.installedOf("terminal", [
                { value: "foot", text: "Foot" },
                { value: "ghostty", text: "Ghostty" }, { value: "kitty", text: "Kitty" }
            ])
        }
        ChoiceRow {
            setting: "general.shell"
            label: qsTr("Shell")
            sublabel: qsTr("What new terminal windows start with")
            options: page.installedOf("shell", [
                { value: "zsh", text: "Zsh" }, { value: "bash", text: "Bash" },
                { value: "fish", text: "Fish" }, { value: "nushell", text: "Nushell" }
            ])
        }
        ChoiceRow {
            setting: "general.editor"
            label: qsTr("Text editor")
            options: page.installedOf("editor", [
                { value: "nvim", text: "Neovim" }, { value: "code", text: "VS Code" },
                { value: "codium", text: "VSCodium" }, { value: "cursor", text: "Grok Build" }, { value: "rscode", text: "RSCode" }, { value: "zed", text: "Zed" }, { value: "sublime", text: "Sublime Text" },
                { value: "helix", text: "Helix" }, { value: "vim", text: "Vim" }, { value: "emacs", text: "Emacs" }
            ])
        }
        ChoiceRow {
            setting: "general.files"
            label: qsTr("File manager")
            options: page.installedOf("files", [
                { value: "stash", text: "Stash" }, { value: "yazi", text: "Yazi" }
            ])
        }
    }

    SettingsGroup {
        title: qsTr("Tools")
        footer: qsTr("The coding agent opens with Anarchy's agent shortcut; dictation types what you say.")
        ChoiceRow {
            setting: "general.agent"
            label: qsTr("Coding agent")
            menuWidth: Math.round(220 * ui.scale)
            options: page.installedOf("agent", [
                { value: "local", text: qsTr("Local model") }, { value: "pi", text: "Pi" },
                { value: "omp", text: "Oh My Pi" }, { value: "opencode", text: "OpenCode" },
                { value: "ori", text: "Ori" }, { value: "claude", text: "Claude Code" },
                { value: "codex", text: "Codex" }, { value: "grok", text: "Grok Build CLI" },
                { value: "openclaw", text: "OpenClaw" }, { value: "agy", text: "Antigravity" },
                { value: "hermes", text: "Hermes" }, { value: "copilot", text: "GitHub Copilot" },
                { value: "crush", text: "Crush" }, { value: "cursor-agent", text: "Cursor CLI" },
                { value: "muse", text: "Muse Code" }, { value: "kimi", text: "Kimi Code" },
                { value: "qwen", text: "Qwen Code" }, { value: "dsh", text: "DeepSeek Harness" },
                { value: "mcode", text: "MiniMax Code" }, { value: "freebuff", text: "Freebuff" },
                { value: "kilo", text: "Kilo" }, { value: "devin", text: "Devin" }, { value: "amp", text: "Amp" }
            ])
        }
        ChoiceRow {
            setting: "general.dictation"
            label: qsTr("Dictation")
            options: page.installedIn("dictation")
        }
        ButtonRow {
            visible: backend.values["general.dictation"] === "voxtype"
            label: qsTr("Voxtype configuration")
            text: qsTr("Configure…")
            onClicked: backend.act("launch", ["voxtypeConfig"])
        }
        ButtonRow {
            visible: backend.values["general.dictation"] === "voxtype"
            label: qsTr("Voxtype AI model")
            text: qsTr("Set Up…")
            onClicked: backend.act("launch", ["voxtypeModel"])
        }
    }

    SettingsGroup {
        footer: qsTr("Each menu lists only what's installed.")
        NavRow {
            label: qsTr("Install more")
            glyph: "\u{F003B}"
            detail: qsTr("Apps")
            onOpen: win.go("software")
        }
    }

    SettingsGroup {
        title: qsTr("Open Files With")
        footer: qsTr("The app that opens each kind of file when you double-click it or open it from another app.")
        Repeater {
            model: backend.lists.fileTypes || []
            delegate: SettingRow {
                id: typeRow
                required property var modelData
                label: page.typeNames[modelData.type] || modelData.type
                busy: backend.busy.indexOf("mime.set") >= 0
                ChoiceBox {
                    readonly property var options: {
                        const list = typeRow.modelData.apps.map(a => ({ value: a.id, text: a.name }))
                        if (typeRow.modelData.current && !list.some(o => o.value === typeRow.modelData.current))
                            list.unshift({ value: typeRow.modelData.current, text: typeRow.modelData.current })
                        return list
                    }
                    maxWidth: Math.round(240 * ui.scale)
                    model: options
                    textRole: "text"
                    valueRole: "value"
                    currentIndex: options.findIndex(o => o.value === typeRow.modelData.current)
                    placeholder: qsTr("Nothing set")
                    onActivated: backend.act("mime.set", [typeRow.modelData.type, currentValue], ["fileTypes"])
                    Accessible.name: typeRow.label
                }
            }
        }
    }

    // Where Anarchy's screenshot and recording tools save.
    SettingsGroup {
        title: qsTr("Folders")
        footer: qsTr("Takes effect the next time you log in.")
        Repeater {
            model: [
                { setting: "general.screenshotDir", label: qsTr("Screenshots"), fallback: "~/Pictures" },
                { setting: "general.screenrecordDir", label: qsTr("Screen recordings"), fallback: "~/Videos" }
            ]
            delegate: SettingRow {
                id: folderRow
                required property var modelData
                readonly property string value: backend.values[modelData.setting] || ""
                label: modelData.label
                sublabel: value.length > 0 ? value : qsTr("%1, as Anarchy picks").arg(modelData.fallback)
                glyph: "\u{F024B}"
                busy: backend.busy.indexOf(modelData.setting) >= 0 || backend.busy.indexOf("folder.choose") >= 0
                DenButton {
                    text: qsTr("Choose…")
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: backend.act("folder.choose", [folderRow.modelData.setting], [], "general")
                }
                DenButton {
                    visible: folderRow.value.length > 0
                    glyph: "\u{F0156}"
                    bordered: false
                    tooltip: qsTr("Use Anarchy's")
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: backend.set(folderRow.modelData.setting, "")
                }
            }
        }
    }
}
