import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

ScrollView {
    id: page
    property var checks: []
    property string result: ""
    readonly property string home: Quickshell.env("HOME")
    readonly property var actions: ({
        "Hyprland": ["Reload config", ["hyprctl", "reload", "config-only"]],
        "Matugen": ["Reapply theme", ["python3", home + "/.config/43pr/bin/theme.py", "apply"]],
        "Status bar": ["Refresh bar", ["qs", "ipc", "call", "bar", "reload"]],
        "MPD": ["Start MPD", ["systemctl", "--user", "start", "mpd.service"]]
    })

    function refresh() {
        if (!scan.running && !apply.running) scan.running = true;
    }

    Process {
        id: scan
        command: ["python3", Quickshell.shellPath("settings-health.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.checks = JSON.parse(text); }
                catch (_) { page.result = "Could not read the health check results."; }
            }
        }
    }

    Process {
        id: apply
        stderr: StdioCollector { id: errors }
        onExited: (exitCode, exitStatus) => {
            page.result = exitCode === 0 ? "Action completed." : (errors.text.trim() || "Action failed.");
            Qt.callLater(page.refresh);
        }
    }

    Component.onCompleted: refresh()
    clip: true
    contentWidth: availableWidth
    Column {
        width: page.availableWidth - 8
        spacing: 10
        BarPage.SectionTitle { text: "Settings health" }
        BarPage.SmallButton {
            width: 170
            label: scan.running ? "Checking…" : "Refresh checks"
            buttonEnabled: !scan.running && !apply.running
            onClicked: page.refresh()
        }
        Label {
            width: parent.width
            text: page.result
            visible: text !== ""
            wrapMode: Text.Wrap
            font.family: Theme.fontFamily; font.weight: Theme.fontWeight
            color: Theme.text
        }
        Repeater {
            model: page.checks
            delegate: BarPage.Card {
                id: card
                required property var modelData
                readonly property var action: page.actions[modelData.name]
                RowLayout {
                    width: parent.width
                    Label {
                        Layout.fillWidth: true
                        text: card.modelData.name + "  ·  " + (card.modelData.healthy ? "Ready" : "Check")
                        font.family: Theme.fontFamily; font.weight: Theme.fontWeight
                        color: card.modelData.healthy ? Theme.accent : Theme.text
                    }
                    BarPage.SmallButton {
                        Layout.preferredWidth: 150
                        visible: !!card.action
                        buttonEnabled: !scan.running && !apply.running
                        label: card.action?.[0] ?? ""
                        onClicked: {
                            page.result = "";
                            apply.command = card.action[1];
                            apply.running = true;
                        }
                    }
                }
                Label {
                    width: parent.width
                    text: card.modelData.detail
                    wrapMode: Text.Wrap
                    font.family: Theme.fontFamily; font.weight: Theme.fontWeight
                    color: Theme.text
                }
            }
        }
    }
}
